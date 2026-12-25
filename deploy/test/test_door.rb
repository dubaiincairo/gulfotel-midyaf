# frozen_string_literal: true

# Midyaf TEST COPY ONLY (mounted by deploy/test/compose.yml, never part of the image).
# The live Midyaf is entered from the Gulfotel portal. The test copy holds no portal key, so it has this small
# door instead: the passcode in .env (TEST_PASSCODE) opens the invented hotel as its manager or as an employee.
Rails.application.routes.prepend do
  get '/enter', to: 'test_door#show'
  post '/enter', to: 'test_door#open'
end
