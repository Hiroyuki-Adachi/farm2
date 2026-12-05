# 印刷エージェント(ラズパイ)用APIの基底。利用者のログインとは分け、組織のトークンで認証する
# Authorization: Bearer <トークン>
class Api::Printer::BaseController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  before_action :authenticate_printer!

  private

  attr_reader :current_organization

  def authenticate_printer!
    @current_organization = authenticate_with_http_token do |token, _options|
      Organization.authenticate_printer_token(token)
    end
    render json: { error: "unauthorized" }, status: :unauthorized unless @current_organization
  end
end
