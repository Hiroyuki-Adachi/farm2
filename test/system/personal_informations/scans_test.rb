require "application_system_test_case"

class PersonalInformations::ScansTest < ApplicationSystemTestCase
  setup do
    @user = users(:users1)
    # 画面表示時のカメラ起動は終わらせず、カメラエラーのポップアップを出さない
    page.driver.browser.evaluate_on_new_document(<<~JS)
      Object.defineProperty(navigator, "mediaDevices", {
        configurable: true,
        value: { getUserMedia: () => new Promise(() => {}) }
      });
    JS
    visit new_personal_information_scan_path(personal_information_token: @user.token)
    assert_selector "#video"
    # カメラ入力のみ差し替え、実際のonScan・fetch・画面更新を実行する。
    page.execute_script <<~JS
      import("qr-scanner").then(async ({ default: QrScanner }) => {
        QrScanner.prototype.start = function() {
          window.testScanner = this;
          return Promise.resolve();
        };
        const { init } = await import("pages/personal_informations/scans");
        init();
        document.getElementById("video").dataset.scanReady = "true";
      });
    JS
    assert_selector '#video[data-scan-ready="true"]'
  end

  test "圃場QRで圃場詳細に遷移する" do
    scan(lands(:lands1).uuid)
    assert_current_path personal_information_land_path(personal_information_token: @user.token, id: lands(:lands1).id)
  end

  test "不正UUIDでは該当なしを表示しスキャン画面を維持する" do
    scan("not-a-uuid")
    assert_selector "#popup_alert_message", text: "該当する圃場が見つかりません"
    assert_current_path new_personal_information_scan_path(personal_information_token: @user.token)
  end

  test "カメラ映像は正方形の枠に枠いっぱいで表示する" do
    layout = page.evaluate_script(<<~JS)
      (() => {
        const video = document.getElementById("video");
        const box = video.parentElement.getBoundingClientRect();
        return { objectFit: getComputedStyle(video).objectFit, width: box.width, height: box.height };
      })()
    JS
    assert_equal "cover", layout["objectFit"]
    assert_in_delta layout["width"], layout["height"], 1
  end

  private

  def scan(value)
    page.execute_script("window.testScanner._onDecode({ data: arguments[0] })", { type: "lands", value: value }.to_json)
  end
end
