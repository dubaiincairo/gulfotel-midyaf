# Midyaf: Chatwoot v4.19.0 app/views/api/v1/models/_agent.json.jbuilder with the name in the reader's language
# (config/initializers/midyaf_user_names.rb). Compare with the original on upgrades.
json.id resource.id
# could be nil for a deleted agent hence the safe operator before account id
json.account_id Current.account&.id
json.availability_status resource.availability_status
json.auto_offline resource.auto_offline
json.confirmed resource.confirmed?
json.email resource.email
json.provider resource.provider
json.available_name MidyafUserNames.shown(resource, resource.available_name, request)
json.custom_attributes resource.custom_attributes if resource.custom_attributes.present?
json.name MidyafUserNames.shown(resource, resource.name, request)
json.sb_names MidyafUserNames.all(resource) if resource.is_a?(User) && request && request.headers['api_access_token'].blank?
json.role resource.role
json.thumbnail resource.avatar_url
json.custom_role_id resource.current_account_user&.custom_role_id if ChatwootApp.enterprise?
