require_relative '../../../../test_helper'

class Platform::Admin::DevelopersControllerTest < ActionController::TestCase

  test 'the developer editor renders its form' do
    login_as platform_admin

    get :lb_edit, :dev_id => developer.id

    assert_response :success
    assert platform_form_rendered?(@response.body, 'tr8n_form'), 'the developer editor form did not render'
  end
end
