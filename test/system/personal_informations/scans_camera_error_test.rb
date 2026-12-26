require "application_system_test_case"

# カメラを起動できないときに、理由をポップアップで表示する(#1430)
class PersonalInformations::ScansCameraErrorTest < ApplicationSystemTestCase
  setup do
    @user = users(:users1)
  end

  test "カメラが許可されていないときは、許可するよう表示する" do
    stub_media_devices('{ getUserMedia: () => Promise.reject(new DOMException("denied", "NotAllowedError")) }')
    visit_scan

    assert_selector "#popup_alert_message", text: "カメラの使用が許可されていません。"
    assert_selector "#popup_alert_message", text: "(NotAllowedError)"
  end

  test "カメラを要求し直さずに、起動失敗をすぐに表示する" do
    # 同梱の qr-scanner は最大6回カメラを要求する。7回目以降(診断のための再要求)は
    # 許可確認に応答がない状態として終わらせない。
    stub_media_devices(<<~JS)
      {
        getUserMedia: () => {
          window.getUserMediaCalls = (window.getUserMediaCalls || 0) + 1;
          if (window.getUserMediaCalls > 6) return new Promise(() => {});
          return Promise.reject(new DOMException("denied", "NotAllowedError"));
        }
      }
    JS
    visit_scan

    assert_selector "#popup_alert_message", text: "(NotAllowedError)"
    assert_operator page.evaluate_script("window.getUserMediaCalls"), :<=, 6
  end

  test "カメラが他で使われているときは、他のアプリを確認するよう表示する" do
    stub_media_devices('{ getUserMedia: () => Promise.reject(new DOMException("busy", "NotReadableError")) }')
    visit_scan

    assert_selector "#popup_alert_message", text: "他のアプリでカメラを使っていないか確認してください。"
  end

  test "ブラウザがカメラに対応していないときは、別のブラウザで開くよう表示する" do
    stub_media_devices("undefined")
    visit_scan

    assert_selector "#popup_alert_message", text: "このブラウザではカメラを使えません。"
    assert_selector "#popup_alert_message", text: "SafariやChromeで開き直してください。"
  end

  private

  def stub_media_devices(value)
    page.driver.browser.evaluate_on_new_document(<<~JS)
      Object.defineProperty(navigator, "mediaDevices", { configurable: true, value: #{value} });
    JS
  end

  def visit_scan
    visit new_personal_information_scan_path(personal_information_token: @user.token)
  end
end
