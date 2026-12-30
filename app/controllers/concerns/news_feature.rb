# 組織の設定(organizations.news_enabled)でニュース機能が無効なら、画面を開けないようにする(#1443)
module NewsFeature
  extend ActiveSupport::Concern

  included do
    before_action :require_news_enabled!
  end

  private

  def require_news_enabled!
    to_error_path unless current_user&.organization&.news_enabled?
  end
end
