# PC版のログインで使うIPアドレス認証。
# IDの有無を推測されないよう、IDが存在しない・認証手段がない・ロック中の場合も、
# 同じ番号入力画面へ進み、番号の入力後に同じエラーメッセージを表示する(#1426)。
class IpListsController < ApplicationController
  THROTTLE_WINDOW = 1.minute
  THROTTLE_LIMIT = 10

  layout false
  skip_before_action :authenticate_user!, only: %i[new create edit update]
  before_action :set_return_to
  before_action :check_ip_access!

  def new; end

  def edit; end

  def create
    ip = start_confirmation
    return to_error_path unless ip

    redirect_to edit_ip_list_path(ip, return_to: @return_to)
  end

  def update
    user = IpList.find_valid(params[:id], request.remote_ip)&.confirm!(params[:token])

    if user
      reset_session
      log_in(user, target: login_target_for_return_to)
      redirect_to @return_to.presence || menu_index_path
    else
      Rails.logger.warn("IP confirmation failed for ip_list_id=#{params[:id].to_i}")
      flash.now[:alert] = I18n.t("ip_confirmation.error")
      render :edit, status: :unprocessable_content
    end
  end

  private

  def start_confirmation
    return IpList.find_by(ip_address: request.remote_ip) if throttled?

    user = User.find_by(login_name: params[:login_name].to_s.strip.downcase)
    ip = IpList.start_confirmation!(request.remote_ip, user)
    # 応答時間の差でIDの有無が分からないよう、送信の要否もジョブの中で判断する
    IpConfirmationCodeDeliverJob.perform_later(ip.id)
    ip
  end

  # 共有IPの他の利用者を巻き込まないよう、ブラックリストには加えず、続けて送る回数だけを制限する
  def throttled?
    count = Rails.cache.increment("ip_confirmation/#{request.remote_ip}", 1, expires_in: THROTTLE_WINDOW)
    count.to_i > THROTTLE_LIMIT
  end

  def check_ip_access!
    if IpList.white_list.any? { |ip| ip.include?(request.remote_ip) }
      redirect_to @return_to.presence || root_path and return
    elsif IpList.black_list.any? { |ip| ip.include?(request.remote_ip) }
      to_error_path and return
    end
  end

  def set_return_to
    @return_to = safe_return_to_path(params[:return_to], allowed_path_prefixes: ["/tablets"])
  end

  def login_target_for_return_to
    return :TB if @return_to&.start_with?("/tablets")

    :PC
  end
end
