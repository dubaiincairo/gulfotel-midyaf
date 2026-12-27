# frozen_string_literal: true

# See config/initializers/midyaf_super_admin.rb.
class MidyafSuperAdminController < ApplicationController
  # Shown for a moment in place of the console's own sign-in form: hands over the app's sign-in, or asks for it.
  DOOR = <<~HTML
    <!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Super admin</title>
    <style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#0b1220}i{width:28px;height:28px;border:3px solid #ffffff33;border-top-color:#fff;border-radius:50%;animation:s .8s linear infinite}@keyframes s{to{transform:rotate(1turn)}}</style>
    </head><body><i></i><script>
    (function () {
      function to(u) { location.replace(u); }
      function login() { try { sessionStorage.setItem('sb_go_super', '1'); } catch (e) {} to('/app/login'); }
      var h = null, m = document.cookie.match(/(?:^|; )cw_d_session_info=([^;]*)/), last = 0;
      try { h = JSON.parse(decodeURIComponent(m[1])); last = +sessionStorage.getItem('sb_super_try') || 0; sessionStorage.setItem('sb_super_try', Date.now()); } catch (e) {}
      if (!h || !h['access-token']) return login();
      if (Date.now() - last < 5000) return to('/app');
      fetch('/midyaf/super_admin_session', { method: 'POST', credentials: 'same-origin', headers: { 'access-token': h['access-token'], 'token-type': h['token-type'] || 'Bearer', client: h.client, expiry: h.expiry, uid: h.uid } })
        .then(function (r) { if (r.status === 204) to('/super_admin'); else if (r.status === 401) login(); else to('/app'); }, function () { to('/app'); });
    })();
    </script></body></html>
  HTML

  skip_before_action :verify_authenticity_token, raise: false # the dashboard sends its own sign-in headers, no cookie is trusted
  before_action :refuse_api_keys
  before_action :authenticate_user!

  def create
    admin = SuperAdmin.find_by(id: current_user.id)
    client = request.headers['client'].to_s
    return head :forbidden unless admin && admin.tokens&.key?(client)

    sign_in(:super_admin, admin)
    session[MIDYAF_SA_CLIENT] = client
    head :no_content
  end

  private

  def refuse_api_keys
    head :forbidden if request.headers[:api_access_token].present? || request.headers[:HTTP_API_ACCESS_TOKEN].present?
  end
end
