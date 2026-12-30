require "test_helper"

class Users::WordsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:users1)
    login_as(@user)
  end

  test "検索ワード(新規)" do
    get new_users_word_path
    assert_response :success
  end

  test "検索ワード(保守)(追加パターン)" do
    user_words = [{ word: "test", pc_flag: true, sp_flag: false, line_flag: false, mail_flag: true }]
    assert_difference('UserWord.count', 1) do
      post users_words_path, params: { user: { user_words_attributes: user_words } }
    end
    assert_redirected_to new_users_word_path

    created_user_word = UserWord.last
    assert_equal user_words[0][:word], created_user_word.word
    assert_equal user_words[0][:pc_flag], created_user_word.pc_flag
    assert_equal user_words[0][:sp_flag], created_user_word.sp_flag
    assert_equal user_words[0][:line_flag], created_user_word.line_flag
    assert_equal user_words[0][:mail_flag], created_user_word.mail_flag
    assert_equal @user.id, created_user_word.user_id
  end

  test "検索ワード(保守)(空欄パターン)" do
    word1 = user_words(:words1)
    word2 = user_words(:words2)
    new_word2 = "TEST"
    assert_difference('UserWord.count', -1) do
      post users_words_path, params: { user: { user_words_attributes: [
        { id: word1.id, word: "", pc_flag: true, sp_flag: false, line_flag: false },
        { id: word2.id, word: new_word2, pc_flag: true, sp_flag: false, line_flag: true }
      ] } }
    end
    assert_redirected_to new_users_word_path

    assert_nil UserWord.find_by(id: word1.id)
    word2.reload
    assert_equal new_word2, word2.word
    assert_equal true, word2.pc_flag
    assert_equal false, word2.sp_flag
    assert_equal true, word2.line_flag
    assert_equal @user.id, word2.user_id
  end

  test "検索ワード(保守)(重複パターン)" do
    word1 = user_words(:words1)
    word2 = user_words(:words2)
    new_word = "TEST"
    assert_raises(ActiveRecord::RecordNotUnique) do
      post users_words_path, params: { user: { user_words_attributes: [
        { id: word1.id, word: new_word },
        { id: word2.id, word: new_word }
      ] } }
    end
  end

  test "検索ワード(既読)" do
    topic = topics(:topic1)
    delete users_word_path(id: topic.id)
    assert_response :success

    user_topic = UserTopic.find_by(user_id: @user.id, topic_id: topic.id)
    assert_not_nil user_topic
    assert user_topic.read_flag
  end

  test "検索ワード(保守)はvisitorでも利用できる" do
    logout
    login_as(users(:user_visitor))

    get new_users_word_path
    assert_response :success

    assert_difference("UserWord.count", 1) do
      post users_words_path, params: { user: { user_words_attributes: [{ word: "visitor-word" }] } }
    end
    assert_redirected_to new_users_word_path

    created_user_word = UserWord.last
    assert_equal users(:user_visitor).id, created_user_word.user_id
    assert_equal "visitor-word", created_user_word.word
  end

  test "検索ワード(保守)で他ユーザのワードは更新できない" do
    other_user_word = user_words(:other_user_word)

    assert_no_difference("UserWord.count") do
      post users_words_path, params: { user: { user_words_attributes: [
        { id: other_user_word.id, word: "tampered-word" }
      ] } }
    end

    assert_response :service_unavailable
    assert_equal "other-word", other_user_word.reload.word
  end

  # #1443
  test "ニュース機能が無効なら検索ワードの画面は開けず、登録済みのワードは残る" do
    @user.organization.update!(news_enabled: false)

    assert_no_difference("UserWord.count") do
      get new_users_word_path
      assert_response :service_unavailable

      post users_words_path, params: { user: { user_words_attributes: [{ word: "test" }] } }
      assert_response :service_unavailable
    end
  end
end
