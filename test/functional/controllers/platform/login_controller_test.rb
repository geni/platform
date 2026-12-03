require_relative '../../../test_helper'

# The login and registration pages this engine ships for applications that have no account system
# of their own.
#
# Both had been rewritten in the Rails 3 style -- an output tag with a block -- which the Rails 2.3
# template compiler cannot parse at all.  So neither page rendered on 2.3: no login form, no
# registration form, a 500 on the way in.  That went unnoticed because nothing rendered them and
# because Geni itself supplies its own login, and it is the one pair of pages where a reader has
# no way to work around the failure.
class Platform::LoginControllerTest < ActionController::TestCase

  test 'the login page renders its form' do
    get :index

    assert_response :success
    assert platform_form_rendered?(@response.body), 'the login form did not render'
    assert_match 'name="email"', @response.body
    assert_match 'name="password"', @response.body
  end

  test 'the registration page renders its form' do
    get :register

    assert_response :success
    assert platform_form_rendered?(@response.body), 'the registration form did not render'
    assert_match 'name="email"', @response.body
    assert_match 'name="password"', @response.body
    assert_match 'name="name"', @response.body
  end

  # The Female radio button carried value="male", so anybody who picked it registered as male and
  # the button never showed as selected afterwards.  Asserting on the set of values rather than on
  # one of them, because the bug was a duplicate and a missing value at the same time.
  test 'the registration form offers a distinct value for each gender' do
    get :register

    values = @response.body.scan(/<input[^>]*name="gender"[^>]*value="([^"]*)"/).flatten.sort
    assert_equal %w[female male unknown], values
  end
end
