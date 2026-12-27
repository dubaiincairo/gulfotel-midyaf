# frozen_string_literal: true

# Midyaf: every NEW employee starts "Online" in Chatwoot, and each person switches themselves
# Online / Busy / Offline as their shift starts and ends.
#
# History:
#   - 18 Nov 2026 (owner): "make all employees online by default and don't enable them to change to offline".
#     This initializer then refused any change away from Online.
#   - 25 Nov 2026 (owner): "remove the obligatory online status ... it should be online by default but user can
#     change it to offline and online again, so that all online users are the real people in this shift".
#     The lock is removed; only the default for new accounts stays.
#
# How Chatwoot decides who is online (v4.19.0):
#   - account_users.availability  = the status the agent picked (online / busy / offline)
#   - account_users.auto_offline  = true  -> shown offline whenever their browser/app is closed
#                                   false -> always shown with their picked availability
#   Auto-assignment only gives chats to agents who are Online, so an Offline employee gets no new chats.
#
# What this initializer does now: a newly created account user (AgentBuilder defaults to offline) starts
# Online with auto_offline off. Nothing is enforced after that: the status menu, the mobile app toggle,
# "Mark offline automatically" and admins editing an agent all work as in stock Chatwoot.
#
# Mounted read-only into the rails and sidekiq containers as config/initializers (see docker-compose.yml).
# Written against Chatwoot v4.19.0: re-check AccountUser before upgrading (docs/RUNBOOK.md).
module MidyafAlwaysOnline
  def self.apply!
    return if AccountUser.instance_variable_get(:@midyaf_online_default)

    AccountUser.class_eval do
      before_validation :midyaf_default_online, on: :create

      private

      def midyaf_default_online
        self.availability = :online
        self.auto_offline = false
      end
    end

    AccountUser.instance_variable_set(:@midyaf_online_default, true)
  end
end

Rails.application.config.to_prepare { MidyafAlwaysOnline.apply! }
