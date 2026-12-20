class UserMailer < ApplicationMailer
  def email_confirmation(user)
    @user = user
    @recipient_name = recipient_name(user)
    mail(to: @user.mail, subject: 'メールアドレス認証')
  end

  def ip_confirmation(ip, token)
    @ip = ip
    @recipient_name = recipient_name(ip.created_user)
    @token = token
    mail(to: @ip.created_user.mail, subject: 'IPアドレス認証')
  end

  def tablet_login_code(user, code)
    @recipient_name = recipient_name(user)
    @code = code
    mail(to: user.mail, subject: 'タブレットログインの認証番号')
  end

  def schedule_notification(user, header, schedules)
    @user = user
    @recipient_name = recipient_name(user)
    @header = header
    @schedules = schedules
    mail(to: @user.mail, subject: '作業予定のお知らせ')
  end

  def works_notification(user)
    @user = user
    @recipient_name = recipient_name(user)
    mail(to: @user.mail, subject: '日報登録のお知らせ')
  end

  def news_notification(user, user_topics)
    @user = user
    @recipient_name = recipient_name(user)
    @user_topics = user_topics
    mail(to: @user.mail, subject: 'ニュースのお知らせ')
  end

  private

  def recipient_name(user)
    user.worker&.name.presence || user.login_name
  end
end
