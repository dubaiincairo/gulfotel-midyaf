# frozen_string_literal: true

# Midyaf: find anything ever written, and all the media of a chat (owner, 24 Dec 2026: "a global search … so that i can get the exact
# message when i said …"; "in any conversation, a separate tab for the media … as in whatsapp"). Page: brand-assets/midyaf/sb-find.js.
#   GET /api/v1/accounts/:account_id/midyaf_find?q=&who=&since=&inbox=&page=   messages, people and chats
#   GET /api/v1/accounts/:account_id/midyaf_find/media?chat=&all=              pictures, videos, files, voice messages and links
# Everybody finds only what he may open: MidyafTeamVisibility and the inbox membership decide, like in the chat list.
# Our own code. Chatwoot's search stops at 90 days and does not know that أ and ا, or ة and ه, are the same to the person who searches.
module MidyafFind
  PER = 25
  # one spelling for both sides; the page folds text the same way to mark the words it found (sb-find.js, FOLD)
  FROM = "أإآٱىیةؤئکڤ٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹\n\r\t\u00A0"
  TO   = "اااايي\u0647\u0648يكف01234567890123456789    "
  DROP = "\u064B\u064C\u064D\u064E\u064F\u0650\u0651\u0652\u0653\u0654\u0655\u0670\u0640\u200B\u200C\u200D\u200E\u200F\u202A\u202B\u202C\u202D\u202E\u2066\u2067\u2068\u2069\uFEFF*"
  LINK = %r{https?://[^\s<>"'()\[\]]+}
  MEDIA = { 'image' => 'pic', 'video' => 'pic', 'ig_reel' => 'pic', 'ig_post' => 'pic', 'ig_story' => 'pic', 'story_mention' => 'pic', 'share' => 'pic', 'audio' => 'voice', 'file' => 'file' }.freeze

  module_function

  def fold(text)
    text.to_s.unicode_normalize(:nfc).downcase.tr(FROM, TO).delete(DROP).squeeze(' ').strip
  end

  # the same in the database; translate() drops the letters that have no partner
  def sql(column)
    c = ActiveRecord::Base.connection
    "translate(lower(#{column}), #{c.quote(FROM + DROP)}, #{c.quote(TO)})"
  end

  def like(word)
    "%#{ActiveRecord::Base.sanitize_sql_like(word)}%"
  end

  def chats(user, account)
    Conversations::PermissionFilterService.new(account.conversations, user, account).perform
  end

  # "in quotes" = these words exactly in this order; without quotes = all the words, the exact sentence first
  def split(q)
    exact = q.to_s.strip.match(/\A["“”«](.+?)["“”»]?\z/m)
    phrase = fold(exact ? exact[1] : q)
    [phrase, exact ? [phrase] : phrase.split(' ').uniq.first(8)]
  end
end

Rails.application.routes.prepend do
  get '/api/v1/accounts/:account_id/midyaf_find', to: 'api/v1/accounts/midyaf_find#show', defaults: { format: 'json' }
  get '/api/v1/accounts/:account_id/midyaf_find/media', to: 'api/v1/accounts/midyaf_find#media', defaults: { format: 'json' }
end
