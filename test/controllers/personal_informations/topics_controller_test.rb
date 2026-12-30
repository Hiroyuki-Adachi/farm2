require "test_helper"

class PersonalInformations::TopicsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:users1)
  end

  test "TOPICS(一覧)" do
    get personal_information_topics_path(personal_information_token: @user.token)
    assert_response :success
    assert_match "検索ワード:", @response.body
    assert_match "word1", @response.body
    assert_match "word2", @response.body
  end

  test "TOPICS(既読)" do
    topic = user_topics(:user_topic1)
    assert_not topic.readed?

    patch personal_information_topic_path(personal_information_token: @user.token, id: topic.topic_id)
    assert_response :success

    topic.reload
    assert topic.readed?
  end

  # #1443
  test "ニュース機能が無効ならTOPICSの画面は開けず、メニューにも表示しない" do
    topics_path = personal_information_topics_path(personal_information_token: @user.token)
    get personal_information_path(token: @user.token)
    assert_select "#navbar_farm2 a[href='#{topics_path}']"

    @user.organization.update!(news_enabled: false)

    get personal_information_path(token: @user.token)
    assert_response :success
    assert_select "#navbar_farm2 a[href='#{topics_path}']", count: 0

    get topics_path
    assert_response :service_unavailable

    get personal_information_edit_topics_words_path(personal_information_token: @user.token)
    assert_response :service_unavailable
  end
end
