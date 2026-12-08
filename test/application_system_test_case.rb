require "test_helper"
require "capybara/cuprite"
require "capybara/rails"

REMOTE_CHROME_URL = ENV.fetch("CHROME_URL", nil)
REMOTE_CHROME_HOST, REMOTE_CHROME_PORT =
  if REMOTE_CHROME_URL
    URI.parse(REMOTE_CHROME_URL).then do |uri|
      [uri.host, uri.port]
    end
  end

# リモートのChromeが実行中かどうかをチェック
remote_chrome =
  begin
    if REMOTE_CHROME_URL.nil?
      false
    else
      Socket.tcp(REMOTE_CHROME_HOST, REMOTE_CHROME_PORT, connect_timeout: 1).close
      true
    end
  rescue Errno::ECONNREFUSED, Errno::EHOSTUNREACH, SocketError
    false
  end

remote_options = remote_chrome ? { url: REMOTE_CHROME_URL } : {}

Capybara.register_driver(:better_cuprite) do |app|
  Capybara::Cuprite::Driver.new(
    app,
    window_size: [1200, 800],
    browser_options: remote_chrome ? { "no-sandbox" => nil, window_size: [1200, 800] } : {},
    flatten: false,
    js_errors: true,
    timeout: 30,
    headless: true,
    **remote_options
  )
end

Capybara.save_path = nil
Capybara.server_host = "0.0.0.0"
Capybara.default_normalize_ws = true
# 既定の2秒では、スイート先頭テスト(Puma起動直後・テンプレート未コンパイルの初回リクエスト)で
# ページ遷移が間に合わずアサーションが失敗することがあるため延長する (#1342)
Capybara.default_max_wait_time = 5
Capybara.default_driver = Capybara.javascript_driver = :better_cuprite
Capybara.app_host = "http://#{ENV.fetch('APP_HOST', `hostname`.strip&.downcase || '0.0.0.0')}"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :better_cuprite
  include SystemSidebarHelpers

  setup do
    WebMock.allow_net_connect!
  end

  private

  # 地図を確認しないテストで Google Maps を読み込まない。
  # 管理情報の変更画面などで、読み込み中の Google Maps が内部でJSエラーを出し、
  # js_errors: true のテストがときどき失敗するため(#1364)
  def block_google_maps
    page.driver.browser.url_blacklist = [%r{maps\.googleapis\.com}]
  end
end
