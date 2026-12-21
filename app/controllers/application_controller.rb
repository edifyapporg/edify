class ApplicationController < ActionController::Base
  include Pagy::Method
  include Pundit::Authorization

  impersonates :user

  protect_from_forgery with: :exception

  rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized

  before_action :configure_permitted_parameters, if: :devise_controller?
  before_action :turbo_frame_request_variant

  helper_method :cancel_path
  helper_method :container_class
  helper_method :current_unit
  helper_method :user_assigned_to_unit?
  helper_method :user_needs_onboarding?

  # Where a form's Cancel link goes. A form opened inside a frame cancels by loading the page it was opened from, so
  # Turbo puts back that page's own frame: the meetings list, the talks list and a meeting's page each draw the
  # same frame differently. Anywhere else, and when the browser sends no Referer from this site, Cancel goes to
  # the fallback.
  def cancel_path(fallback)
    (turbo_frame_request? && url_from(request.referer)) || fallback
  end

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
    devise_parameter_sanitizer.permit(:sign_up, keys: [:name, :phone_number])
    devise_parameter_sanitizer.permit(:account_update, keys: [:name, :phone_number, :avatar])
  end

  private

  def authorize_user
    authorize controller_name.classify.constantize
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
