require 'test_helper'

# Saving Developer Details.  The page loads the form with a GET to update_section and posts it
# back there with javascript (submitSection in info/index), so the form's own action has to be
# update_section too: Rails issues a CSRF token per form, valid only for the URL the form names.
# It named :index, so every save was 422 InvalidAuthenticityToken.
#
# The test environment turns forgery protection off, which is how the suite missed it; it is on
# here.
class DeveloperInfoTest < ActionDispatch::IntegrationTest

  setup do
    @forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    user = ::User.create!(name: 'Developer')
    @developer = Platform::Developer::Developer.find_or_create_by(user: user)
    get '/dummy/switch_user', params: {user_id: user.id}
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @forgery_protection
  end

  test 'the edit form saves with the token it renders' do
    get '/platform/developer/info/update_section', params: {section: 'basic_info', mode: 'edit'}
    assert_response :success

    form = Nokogiri::HTML(response.body).at_css('form#basic_info_form')
    assert_equal '/platform/developer/info/update_section', form['action']

    post '/platform/developer/info/update_section', params: {
      authenticity_token: form.at_css('input[name=authenticity_token]')['value'],
      section: 'basic_info',
      developer: {name: 'Saved Name', email: 'dev@example.com', url: 'https://example.com',
                  phone: '555', about: 'About me'},
    }

    assert_response :success
    assert_equal 'Saved Name', @developer.reload.name
    assert_equal 'About me', @developer.about
  end

end # class DeveloperInfoTest
