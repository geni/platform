require_relative '../../../../test_helper'

class Platform::Developer::ForumControllerTest < ActionController::TestCase

  test 'the developer forum renders its new topic form' do
    login_as developer

    get :index

    assert_response :success
    assert platform_form_rendered?(@response.body, 'forum_topic_form'), 'the new topic form did not render'
  end

  test 'a developer forum thread renders the reply form' do
    d = developer
    login_as d
    topic = Platform::ForumTopic.create!(:user_id => d.user.id, :topic => 'A developer question')

    get :topic, :topic_id => topic.id

    assert_response :success
    assert_match 'A developer question', @response.body
    assert platform_form_rendered?(@response.body, 'forum_topic_form'), 'the reply form did not render'
  end
end
