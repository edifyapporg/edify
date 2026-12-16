class ApplicationController < ActionController::Base
  include Pagy::Method
  include Pundit::Authorization

  impersonates :user

  protect_from_forgery with: :exception

  rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized

  before_action :configure_permitted_parameters, if: :devise_controller?
  before_action :turbo_frame_request_variant

  helper_method :container_class
  helper_method :current_unit
  helper_method :user_assigned_to_unit?
  helper_method :user_needs_onboarding?

  # The parts of a meeting's page (meetings/show) that a change re-renders: the whole page, or only its music list or
  # program section. Keys are the prefixes of their element ids.
  MEETING_PAGE_PARTS = {
    page: "meetings/page",
    page_music: "meetings/page/music_list",
    page_program: "meetings/page/program",
  }.freeze

  # Re-renders part of a meeting's page after a change made on it, so its section statuses stay current. Other pages,
  # such as the meetings list, have no such element and ignore it. It reads the meeting afresh, since the change may
  # have loaded or memoized its talks or songs before saving.
  # @param meeting [Meeting]
  # @param part [Symbol] a key of MEETING_PAGE_PARTS
  def meeting_page_stream(meeting, part: :page)
    meeting = ::Meeting.find(meeting.id)
    part = :page unless meeting.planned_by_ward? # A conference's page has no sections.
    turbo_stream.replace(helpers.dom_id(meeting, part), partial: MEETING_PAGE_PARTS.fetch(part),
                                                        locals: { meeting: meeting })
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
