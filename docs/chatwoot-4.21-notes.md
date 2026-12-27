# Updating Midyaf to a newer Chatwoot: what is known (27 December 2026)

Midyaf stays on **4.19.0** for the launch (owner, 27 December 2026); the update comes after it. Tried once, on a throw-away copy only, with the
invented hotel: 4.19.0-ce to 4.21.0-ce through the normal `suite/test/update.sh`. The tables were converted, the app started and answered, the bot
answered, in 28 seconds. **Not looked at yet:** the screens, a guest conversation, sign-in, the settings pages, e-mails.

## To do when it is approved

1. **Private colleague chats.** 4.21 has a new page, Settings > Data > Exports, where an administrator can export all conversations. It would include
   colleagues' private chats, which not even administrators may read here. Leave them out of `DataExports::Conversations::Selection#matching_conversations`
   (the preview uses it too) and test it.
2. **The log.** `MidyafLog::Export` watches the old contact export only; the new one is `Api::V1::Accounts::DataExportsController` (`create`, `download`).
3. **Files we replace.** Of our files that replace one of Chatwoot's, only two originals changed, one line each: `app/views/layouts/vueapp.html.erb` (the line
   `googleOAuthCallbackUrl` is gone) and `config/feature_help_urls.yml` (new line `copilot`).
4. **Methods we stand in front of.** `suite/tools/hooks.rb` lists them all, with a fingerprint of the original. Run it in both versions
   (`rails runner`) and compare. The 4.21 run printed nothing (reason not looked for), so this comparison is still open. Read by hand: the live updates
   (`ActionCableListener`) and the search were rewritten, and still go through `user_tokens`, `filter_conversations` and `message_base_query`, where the rule
   "staff see only their branch" sits. Test it with two people anyway.
5. **Arabic.** 1,059 new English screen texts, 987 of them without Arabic from the maker; 250 belong to the paid assistant.
6. **A real client copy.** From 4.20 Messenger needs `FB_APP_SECRET`, or its messages are refused. WhatsApp Cloud inboxes keep working and ask for the Meta
   app secret. Exports need private file storage. `GET contacts/:id/notes` has a new answer format, and `message_type` must be sent by name: check the
   bot and our pages for both.

The makers' notes name 30+ security fixes in 4.20.0, at least 8 in 4.20.2, 19 in 4.20.3 and 45+ in 4.21.0.
