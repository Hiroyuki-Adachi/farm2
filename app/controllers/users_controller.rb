class UsersController < ApplicationController
  before_action :set_user, only: [:edit, :update, :destroy]
  before_action :set_return_to, only: [:new, :create, :edit, :update, :destroy]
  before_action :authorize_admin!, only: [:index, :new, :create, :destroy]
  before_action :permit_self, only: [:edit, :update]

  def index
    workers = Worker.for_organization(current_organization).includes(user: [:user_words, :organization])
      .usual.page(params[:page])
    @workers = WorkerDecorator.decorate_collection(workers)
  end

  def new
    @user = User.new
    @user.worker_id = Worker.for_organization(current_organization).find_by(id: params[:worker_id])&.id
  end

  def edit; end

  def create
    @user = User.new(
      user_params.merge(
        organization_id: current_organization.id,
        permission_id: :visitor,
        term: current_term
      )
    )
    if @user.save
      redirect_to @return_to
    else
      render action: :new, status: :unprocessable_content
    end
  end

  def update
    if @user.update(user_params)
      redirect_to @return_to
    else
      render action: :edit, status: :unprocessable_content
    end
  end

  def destroy
    if @user.destroy
      redirect_to @return_to, status: :see_other
    else
      redirect_to @return_to, alert: @user.errors.full_messages.to_sentence, status: :see_other
    end
  end

  private

  def set_return_to
    fallback = action_name.in?(["edit", "update"]) && @user&.id == current_user.id ? menu_index_path : users_path
    @return_to = safe_return_to_path(
      params[:return_to],
      fallback: fallback,
      allowed_paths: [users_path, menu_index_path]
    )
  end

  def set_user
    @user = User.find_by(id: params[:id], organization_id: current_organization.id)
    to_error_path unless @user
  end

  def user_params
    permitted = params.expect(user: [:login_name, :password, :password_confirmation, :worker_id])
    if permitted[:worker_id].present?
      worker = Worker.for_organization(current_organization).find_by(id: permitted[:worker_id])
      if worker
        permitted[:worker_id] = worker.id
      else
        permitted.delete(:worker_id)
      end
    end
    permitted
  end

  def permit_self
    to_error_path unless current_user.admin? || current_user.id == @user.id
  end
end
