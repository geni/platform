require_relative '../../../test_helper'

class Platform::HomeControllerTest < ActionController::TestCase

  test 'the landing page renders' do
    login_as user

    get :index

    assert_response :success
  end

  # This one had never rendered: it opened with tr8n_with_options_tag, a helper that exists in
  # neither this engine nor tr8n, in an output tag with a block that Rails 2.3 cannot parse.
  test 'the license page renders' do
    login_as user

    get :license

    assert_response :success
    assert_match 'GNU', @response.body
  end
end
