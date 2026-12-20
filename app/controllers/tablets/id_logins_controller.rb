# タブレットのID入力によるログイン(#1423)。
# IDの有無を推測されないよう、IDが存在しない・認証手段がない・送信を制限した場合も、
# 同じ番号入力画面へ進み、番号の入力後に同じエラーメッセージを表示する。
class Tablets::IdLoginsController < TabletsController
  include IpRestrictedLogin

  THROTTLE_WINDOW = 1.minute
  THROTTLE_LIMIT = 10

  layout "tablets_login"
  skip_before_action :authenticate_user!
  before_action :reject_blacklisted_ip!

  def edit; end

  def create
    user = User.find_by(login_name: params[:login_name].to_s.strip.downcase)
    start_challenge(user) unless reusable_challenge?(user)

    redirect_to edit_tablets_id_login_path, status: :see_other
  end

  def update
    user = current_challenge&.authenticate!(params[:otp])

    if user
      reset_session
      log_in(user, target: :TB)
      redirect_to tablets_menu_index_path, status: :see_other
    else
      Rails.logger.warn("Tablet ID login failed for user_id=#{current_challenge&.user_id.inspect}")
      flash.now[:alert] = I18n.t("tablet_login.error")
      render :edit, status: :unprocessable_content
    end
  end

  private

  def current_challenge
    return if session[:tablet_login_token].blank?
    return @current_challenge if defined?(@current_challenge)

    @current_challenge = TabletLoginChallenge.find_by(token: session[:tablet_login_token])
  end

  # 戻って同じIDを入れ直したときに、送信済みの番号をそのまま使えるようにする
  def reusable_challenge?(user)
    current_challenge.present? && current_challenge.usable? &&
      current_challenge.user_id == user&.id &&
      current_challenge.created_at > TabletLoginChallenge::RESEND_INTERVAL.ago
  end

  def start_challenge(user)
    session.delete(:tablet_login_token)
    return if throttled?

    challenge = TabletLoginChallenge.create!(user: user, ip_address: request.remote_ip)
    session[:tablet_login_token] = challenge.token
    # 応答時間の差でIDの有無が分からないよう、送信の要否もジョブの中で判断する
    TabletLoginCodeDeliverJob.perform_later(challenge.id)
  end

  # 携帯回線の共有IPを巻き込まないよう、ブラックリストには加えない
  def throttled?
    TabletLoginChallenge.created_from_ip_since(request.remote_ip, THROTTLE_WINDOW.ago).count >= THROTTLE_LIMIT
  end
end
