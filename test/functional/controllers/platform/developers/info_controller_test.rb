require_relative '../../../../test_helper'

# The developer's own details.  Unroutable until the route list learned about :info, which is also
# what made the dashboard's link to this page impossible to generate.
class Platform::Developer::InfoControllerTest < ActionController::TestCase

  test 'the developer information page renders its form' do
    login_as developer

    get :index

    assert_response :success
    assert platform_form_rendered?(@response.body, 'basic_info_form'), 'the developer form did not render'
  end
end
