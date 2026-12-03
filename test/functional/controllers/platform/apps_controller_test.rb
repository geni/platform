require_relative '../../../test_helper'

# The application directory, rendered.
#
# These pages carry two of the forms a visitor uses -- the directory's search box and the review
# form -- and the discussion tab renders the forum's new-topic and reply forms.  All four were
# written with the Rails 2.3 block-helper syntax, which from Rails 3.1 renders the page without
# the form on it, so the assertions here are about the form element and not just the status code.
class Platform::AppsControllerTest < ActionController::TestCase

  test 'the directory renders with its search form' do
    login_as user

    get :index

    assert_response :success
    assert platform_form_rendered?(@response.body), 'the directory search form did not render'
  end

  test 'an application page renders' do
    login_as user

    get :view, :id => app.id

    assert_response :success
    assert_match app.name, @response.body
  end

  test 'the reviews tab renders the rating form' do
    login_as user

    get :view, :id => app.id, :sec => 'Reviews'

    assert_response :success
    assert platform_form_rendered?(@response.body, 'app_rating_form'), 'the rating form did not render'

    # The stars set this, and the form is what carries it: without the form the whole rating
    # control is decoration.
    assert_match 'name="rating_value"', @response.body
  end

  test 'the discussions tab renders the new topic form' do
    login_as user

    get :view, :id => app.id, :sec => 'Discussions'

    assert_response :success
    assert platform_form_rendered?(@response.body, 'forum_topic_form'), 'the new topic form did not render'
  end

  test 'a discussion thread renders the reply form' do
    login_as user
    topic = Platform::ForumTopic.create!(:subject => app, :user_id => user.id, :topic => 'A question')

    get :view, :id => app.id, :sec => 'Discussions', :topic_id => topic.id

    assert_response :success
    assert_match 'A question', @response.body
    assert platform_form_rendered?(@response.body, 'forum_topic_form'), 'the reply form did not render'
  end
end
