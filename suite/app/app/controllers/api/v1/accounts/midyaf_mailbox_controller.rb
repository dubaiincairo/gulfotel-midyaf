# frozen_string_literal: true

# Midyaf: a person's own mailbox, see config/initializers/midyaf_mailbox.rb. There is no way here to name another person's mailbox.
class Api::V1::Accounts::MidyafMailboxController < Api::V1::Accounts::BaseController
  M = MidyafMailbox
  # shown only as pictures in the page, never as documents
  PICTURES = { "\x89PNG".b => 'image/png', "\xFF\xD8\xFF".b => 'image/jpeg', 'GIF8'.b => 'image/gif', 'RIFF'.b => 'image/webp' }.freeze

  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action :own_session
  rescue_from(M::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def show
    render json: M.state(Current.account.id, Current.user.id)
  end

  def connect
    raise M::Failed, 'off' unless M.company(Current.account.id)

    render json: { url: "#{MidyafSignin.home}/midyaf/sign-in/start?#{{ mail: M.ticket(Current.account.id, Current.user.id), from: MidyafSignin.own(request.host) }.compact.to_query}" }
  end

  def finish
    M.finish(Current.account.id, Current.user, params[:sb_mail])
    show
  end

  def destroy
    M.forget(Current.account.id, Current.user.id)
    show
  end

  def folders
    render json: { folders: box.folders }
  end

  def unread
    render json: box.unread(params[:id])
  end

  def list
    render json: box.list(folder: wish['folder'], start: wish['start'], only: wish['only'], words: wish['words'], clean: wish['clean'].to_s == 'true')
  end

  def thread
    render json: { mails: box.thread(params[:id]) }
  end

  def read
    render json: box.read(params[:folder], params[:id], files: params[:files] == '1')
  end

  def file
    send_data box.file(params[:folder], params[:id], params[:file]), type: 'application/octet-stream', disposition: 'attachment', filename: 'file'
  end

  def inline
    data = box.inline(params[:folder], params[:id], params[:cid])
    kind = PICTURES.find { |start, _| data.b.start_with?(start) }&.last or raise M::Failed, 'gone'
    send_data data, type: kind, disposition: 'inline'
  end

  def signature
    render json: { html: box.signature }
  end

  def act
    box.act(wish['what'].to_s, wish['ids'], folder: wish['folder'], to: wish['to'])
    render json: { ok: true }
  end

  def upload
    file = params[:sb_mail_file]
    raise M::Failed, 'bad' unless file.respond_to?(:read)
    raise M::Failed, 'big' if file.size > M::FILE

    render json: box.upload(file.original_filename, file.read)
  end

  def carry
    render json: { files: box.carry(wish['folder'], wish['id'], wish['files']) }
  end

  def write
    box.send_mail(wish, draft: params[:draft] == true)
    render json: { ok: true }
  end

  private

  def box
    M.open(Current.account.id, Current.user.id)
  end

  def wish
    @wish ||= (params[:sb_mail].respond_to?(:to_unsafe_h) ? params[:sb_mail].to_unsafe_h : {})
  end

  # only the person, in their own signed-in browser: not an administrator who "enters as" them, and not an access key
  def own_session
    ticket = (Current.user.try(:tokens) || {})[request.headers['client'].to_s]
    return if ticket.present? && !authenticate_by_access_token? && !(ticket['impersonation'] || ticket[:impersonation])

    render json: { error: 'private' }, status: :forbidden
  end
end
