require_relative '../../../../test_helper'

class Platform::Admin::CategoriesControllerTest < ActionController::TestCase

  # No form on either of these; what they carry is script, four blocks of it across the two, all
  # of it opened the way a Rails 2.3 template opens a block helper.  A page that loses its script
  # that way renders a category tree whose every toggle and every drag is inert.
  test 'the category page renders its scripts' do
    login_as platform_admin

    get :index

    assert_response :success
    assert_match 'Platform', @response.body
    assert @response.body.scan('<script').length >= 3, 'the category page lost its scripts'
  end

  test 'the category tree renders its scripts' do
    login_as platform_admin

    get :tree

    assert_response :success
    assert @response.body.scan('<script').length >= 2, 'the category tree lost its scripts'
  end
end
