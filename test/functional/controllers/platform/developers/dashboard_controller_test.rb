require_relative '../../../../test_helper'

class Platform::Developer::DashboardControllerTest < ActionController::TestCase

  # The first page a developer lands on, and it used to raise.  A link here named
  # "/platform/developer" as its controller with :info as the action -- no controller this engine
  # has -- so route generation threw and took the whole page with it.
  test 'the dashboard renders' do
    login_as developer

    get :index

    assert_response :success
    assert_match 'Dashboard', @response.body
  end

  test 'the dashboard preferences page renders its form' do
    login_as developer

    get :settings

    assert_response :success
    assert platform_form_rendered?(@response.body, 'apps_info_form'), 'the preferences form did not render'
  end
end
