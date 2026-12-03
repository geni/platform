require_relative '../../../../test_helper'

# The admin lightboxes, which are the only admin templates this engine can render on its own --
# the index pages render /will_filter/filter/_container, which the will_filter gem does not ship.
class Platform::Admin::AppsControllerTest < ActionController::TestCase

  test 'the application editor renders its form' do
    login_as platform_admin

    get :lb_edit, :app_id => app.id

    assert_response :success
    assert platform_form_rendered?(@response.body, 'tr8n_form'), 'the application editor form did not render'
  end

  test 'the scope editor renders its form' do
    login_as platform_admin

    get :lb_scope

    assert_response :success
    assert platform_form_rendered?(@response.body, 'tr8n_form'), 'the scope editor form did not render'
  end
end
