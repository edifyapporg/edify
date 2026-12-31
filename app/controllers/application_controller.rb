class ApplicationController < ActionController::Base
  include Pagy::Method
  include Pundit::Authorization

  impersonates :user

  protect_from_forgery with: :exception

  rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized

  before_action :configure_permitted_parameters, if: :devise_controller?
  before_action :turbo_frame_request_variant
  before_action :set_paper_trail_whodunnit

  helper_method :container_class
  helper_method :current_unit
  helper_method :user_assigned_to_unit?
  helper_method :user_needs_onboarding?

  def container_class
    @container_class || "container"
  end

  def current_unit
    @current_unit ||= current_user&.unit
  end

  def user_needs_onboarding?
    @user_needs_onboarding ||= current_user.present? && current_user.needs_onboarding?
  end

  def user_assigned_to_unit?
    @user_assigned_to_unit ||= current_unit.present?
  end

  protected

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:name])
    devise_parameter_sanitizer.permit(:account_update, keys: [:name, :avatar])
  end

  private

  def authorize_user
    authorize controller_name.classify.constantize
  end

  # What the change history records about a change made on the website.
  def info_for_paper_trail
    { via: "web" }
  end

  # Who the change history credits: the person signed in, so an admin impersonating a leader, not the leader. A lambda,
  # so the user is looked up only when something changes, and not before Devise has handled a sign-in.
  def user_for_paper_trail
    -> { true_user&.id }
  end

  def turbo_frame_request_variant
    request.variant = :turbo_frame if turbo_frame_request?
  end

  def use_fluid_container
    @container_class = "container-fluid"
  end

  def user_not_authorized
    flash[:alert] = t("controllers.application_controller.not_authorized")
    redirect_back_or_to(root_path)
  end
end
