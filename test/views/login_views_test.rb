require "test_helper"

# The login templates, checked as source rather than rendered.
#
# This branch has no Platform::LoginController -- app/views/platform/login holds index and
# register, and the controller that renders them lives in the host application.  So there is no
# route for a controller test to get at, and the alternative to reading the template is no
# coverage at all, which is how the bug below survived.
class LoginViewsTest < ActiveSupport::TestCase
  REGISTER = Platform::Engine.root.join("app", "views", "platform", "login", "register.html.erb")

  # The Female radio button carried value="male", the same as the button above it, so a visitor who
  # picked Female registered as male -- and because the form re-checks whichever button matches the
  # submitted value, Female never came back selected either.
  #
  # Asserting on the set of values rather than on one of them, because this was a duplicate value
  # and a missing value at the same time.
  test "the registration form offers a distinct value for each gender" do
    values = File.read(REGISTER).scan(/radio_button_tag\(:gender,\s*"([^"]*)"/).flatten.sort

    assert_equal %w[female male unknown], values
  end
end
