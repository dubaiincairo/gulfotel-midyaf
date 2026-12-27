# Midyaf: Chatwoot initializer, installed by chatwoot-branding/install.sh as
# /app/config/initializers/midyaf_public_branding.rb (read when Chatwoot starts).
#
# Chatwoot writes its installation name into the "Powered by Chatwoot" line of the chat widget and the
# satisfaction-survey page, and the "Made with Chatwoot" footer of the help center. Our installation name is
# "Midyaf Portal" (the agents' login page reads "Login to Midyaf Portal"),
# but customers should see "Powered by Alwaha". So on those customer pages only, the brand name
# (BRAND_NAME setting, "Midyaf") is used in place of the installation name.
# Checked against Chatwoot v4.19.0. If a Chatwoot upgrade renames these controllers, nothing breaks:
# the pages simply show the installation name again.
module MidyafPublicBranding
  CONTROLLERS = %w[
    WidgetsController
    Survey::ResponsesController
    Public::Api::V1::Portals::BaseController
  ].freeze

  private

  def set_global_config
    super
    return unless @global_config.is_a?(Hash)

    # the name the company set for itself (Settings, «شكل النظام»), else the BRAND_NAME setting
    id = sb_hotel
    own = id ? MidyafLook.brand_of(id) : MidyafLook.brand(request.host)
    brand = (own[I18n.locale.to_s == 'ar' ? 'ar' : 'en'] || own['en'] || own['ar'] || @global_config['BRAND_NAME']).to_s.strip
    @global_config['LOGO_THUMBNAIL'] = own['icon'] if own['icon']
    @global_config['INSTALLATION_NAME'] = brand unless brand.empty?
  end

  # the hotel this widget, survey or help page belongs to
  def sb_hotel
    case self
    when WidgetsController then Channel::WebWidget.where(website_token: params[:website_token].to_s).pick(:account_id)
    when Survey::ResponsesController then Conversation.where(uuid: params[:id].to_s).pick(:account_id)
    else Portal.where(slug: params[:slug].to_s).pick(:account_id)
    end
  rescue ActiveRecord::StatementInvalid
    nil # not a survey number
  end
end

Rails.application.config.to_prepare do
  MidyafPublicBranding::CONTROLLERS.each do |name|
    controller = name.safe_constantize
    next unless controller
    next unless controller.private_method_defined?(:set_global_config) || controller.method_defined?(:set_global_config)
    next if controller <= MidyafPublicBranding

    controller.prepend(MidyafPublicBranding)
  end
end
