# frozen_string_literal: true

# Midyaf: search over every message, and the media of a chat; see config/initializers/midyaf_find.rb.
class Api::V1::Accounts::MidyafFindController < Api::V1::Accounts::BaseController
  F = MidyafFind

  def show
    @phrase, @words = F.split(params[:q].to_s[0, 200])
    return render json: { messages: [], people: [], more: false } if @phrase.length < 2 && !@phrase.match?(/\A\d\z/)

    page = params[:page].to_i.clamp(1, 200)
    found = messages.offset((page - 1) * F::PER).limit(F::PER + 1).to_a
    render json: { messages: found.first(F::PER).map { |m| line(m) }, more: found.size > F::PER, people: page == 1 ? people : [] }
  end

  def media
    chat = visible.find_by!(display_id: params[:chat])
    scope = params[:all].present? && chat.contact_id ? visible.where(contact_id: chat.contact_id) : visible.where(id: chat.id)
    ids = scope.pluck(:id)
    said = Current.account.messages.where(conversation_id: ids).where.not(message_type: :activity)
    render json: { items: files(said) + links(said), others: visible.where(contact_id: chat.contact_id).where.not(id: chat.id).count }
  end

  private

  def visible
    F.chats(Current.user, Current.account)
  end

  def messages
    text, file = F.sql('messages.content'), Attachment.joins('LEFT JOIN active_storage_attachments a ON a.record_type = \'Attachment\' AND a.record_id = attachments.id')
                                                      .joins('LEFT JOIN active_storage_blobs b ON b.id = a.blob_id').where('attachments.message_id = messages.id')
    base = Current.account.messages.where(conversation_id: visible.select(:id)).where.not(message_type: :activity)
    base = base.includes(:sender, { conversation: %i[contact inbox] }, attachments: { file_attachment: :blob })
    in_file = @words.map { |w| ActiveRecord::Base.sanitize_sql(["#{F.sql("concat_ws(' ', b.filename, attachments.fallback_title, attachments.meta->>'transcribed_text')")} LIKE ?", F.like(w)]) }.join(' AND ')
    in_text = @words.map { |w| ActiveRecord::Base.sanitize_sql(["#{text} LIKE ?", F.like(w)]) }.join(' AND ')
    base = who(base.where("(#{in_text}) OR EXISTS (#{file.where(in_file).select('1').to_sql})"))
    base = base.where(inbox_id: params[:inbox].to_i) if params[:inbox].present?
    base = base.where(messages: { created_at: params[:days].to_i.days.ago.. }) if params[:days].to_i.positive?
    base = base.reorder(Arel.sql(ActiveRecord::Base.sanitize_sql(["CASE WHEN #{text} LIKE ? THEN 0 ELSE 1 END", F.like(@phrase)]))) if @words.size > 1
    @words.size > 1 ? base.order(created_at: :desc, id: :desc) : base.reorder(created_at: :desc, id: :desc)
  end

  def who(base)
    case params[:who]
    when 'me' then base.where(sender: Current.user)
    when 'guest' then base.where(message_type: :incoming)
    when 'staff' then base.where(message_type: :outgoing, sender_type: 'User', private: false)
    when 'note' then base.where(private: true)
    else base
    end
  end

  # guests and chats by name, phone, e-mail or chat number
  def people
    digits = @phrase.gsub(/[\s+()-]/, '')
    digits = digits.match?(/\A\d{4,}\z/) ? digits.sub(/\A0+/, '') : nil
    names = @words.map { |w| ActiveRecord::Base.sanitize_sql(["#{F.sql("concat_ws(' ', contacts.name, contacts.email, contacts.additional_attributes->>'company_name')")} LIKE ?", F.like(w)]) }.join(' AND ')
    names = "(#{names}) OR #{ActiveRecord::Base.sanitize_sql(['contacts.phone_number LIKE ?', "%#{digits}%"])}" if digits
    names = "(#{names}) OR conversations.display_id = #{@phrase.to_i}" if @phrase.match?(/\A\d{1,7}\z/)
    seen = visible.joins(:contact).where(names)
    latest = seen.group('conversations.contact_id').order(Arel.sql('MAX(conversations.last_activity_at) DESC')).limit(6).pluck(Arel.sql('conversations.contact_id, MAX(conversations.id), COUNT(*)'))
    chats = Conversation.where(id: latest.pluck(1)).includes(:inbox, contact: { avatar_attachment: :blob }).index_by(&:id)
    latest.filter_map do |_, id, count|
      c = chats[id] or next
      { chat: c.display_id, name: c.contact.name, phone: c.contact.phone_number, email: c.contact.email, face: c.contact.avatar_url, channel: c.inbox.channel_type, inbox: c.inbox.name, count: count, at: c.last_activity_at.to_i }
    end
  end

  def line(message)
    chat = message.conversation
    { id: message.id, chat: chat.display_id, name: chat.contact&.name, inbox: chat.inbox.name, channel: chat.inbox.channel_type, at: message.created_at.to_i, note: message.private,
      by: message.incoming? ? 'guest' : (message.sender_type == 'User' && message.sender_id == Current.user.id ? 'me' : 'staff'), sender: message.sender.try(:available_name) || message.sender.try(:name),
      text: around(message.content.to_s), files: message.attachments.filter_map { |a| { type: a.file_type, name: a.file.attached? ? a.file.filename.to_s : a.fallback_title, words: around(a.meta.to_h['transcribed_text'].to_s) } } }
  end

  # a long e-mail: only the part around the words
  def around(text)
    return text if text.length <= 400

    at = text.each_char.each_slice(200).with_index.find { |part, _| F.fold(part.join).include?(@words.first) }&.last.to_i * 200
    from = [at - 100, 0].max
    "#{'…' if from.positive?}#{text[from, 400]}…"
  end

  def files(said)
    Attachment.where(message_id: said.select(:id), file_type: F::MEDIA.keys).includes(file_attachment: :blob, message: %i[sender conversation]).order(created_at: :desc).limit(1000).filter_map do |a|
      data = a.push_event_data
      next if data.blank? || data[:data_url].blank?

      { kind: F::MEDIA[a.file_type], type: a.file_type, url: data[:data_url], thumb: data[:thumb_url].presence, name: a.file.attached? ? a.file.filename.to_s : nil, size: data[:file_size], words: data[:transcribed_text].presence }.merge(source(a.message))
    end
  end

  def links(said)
    said.where("messages.content LIKE '%http%'").includes(:sender, :conversation).order(created_at: :desc).limit(500).flat_map do |m|
      m.content.scan(F::LINK).map { |u| u.sub(/[.,;:!؟?*_]+\z/, '') }.uniq.reject { |u| u.include?('/survey/responses/') }.map { |u| { kind: 'link', url: u }.merge(source(m)) }
    end
  end

  def source(message)
    { id: message.id, chat: message.conversation.display_id, at: message.created_at.to_i, by: message.incoming? ? 'guest' : 'staff', sender: message.sender.try(:available_name) || message.sender.try(:name) }
  end
end
