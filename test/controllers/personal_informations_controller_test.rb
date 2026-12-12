require 'test_helper'

class PersonalInformationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:users1)
  end

  test "個人情報" do
    get personal_information_path(token: @user.token)
    assert_response :success
  end

  # #1401 締めた期間(〜確定日 2015-02-28)は確定日の翌月末まで表示する
  test "確定日の翌月は締めた期間と締めていない期間を分けて表示する" do
    travel_to Date.new(2015, 3, 31) do
      get personal_information_path(token: @user.token)
    end

    assert_response :success
    tables = css_select("table#personal_table")
    assert_equal 2, tables.size
    assert_includes tables[0].to_html, work_link(:work_feb_last)
    assert_not_includes tables[0].to_html, work_link(:work_march_1st)
    assert_includes tables[1].to_html, work_link(:work_march_1st)
  end

  test "確定日の翌々月は締めた期間を表示しない" do
    travel_to Date.new(2015, 4, 1) do
      get personal_information_path(token: @user.token)
    end

    assert_response :success
    assert_select "table#personal_table", 1
    assert_not_includes response.body, work_link(:work_feb_last)
    assert_includes response.body, work_link(:work_march_1st)
  end

  test "個人情報のmanifest" do
    get manifest_personal_information_path(token: @user.token)

    assert_response :success
    assert_equal "application/manifest+json", response.media_type

    manifest = JSON.parse(response.body)
    assert_equal personal_information_path(token: @user.token), manifest["start_url"]
    assert_equal personal_information_path(token: @user.token), manifest["scope"]
    assert_equal "standalone", manifest["display"]
    assert_equal ["/images/icons/farm2-192.png", "/images/icons/farm2-512.png"], manifest["icons"].map { |icon| icon["src"] }
  end

  private

  def work_link(work)
    personal_information_work_path(personal_information_token: @user.token, id: works(work).id)
  end
end
