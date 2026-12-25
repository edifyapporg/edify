class AccessRequestsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_access_request, only: %i[review approve reject destroy]
  before_action :authorize_access_request, only: %i[review approve reject destroy]
  before_action :authorize_action, except: %i[review approve reject destroy]
  after_action :verify_authorized

  # GET /access_requests/new
  def new
    @access_request = ::AccessRequest.new
  end

  # POST /access_requests
  def create
    unit_name_param = access_request_params[:unit_name]
    @unit = Unit.find_by(name: unit_name_param)

    if @unit.present?
      if @unit.members.exists?(["email ilike ?", current_user.email])
        discard_rejected_request
        @unit.access_requests.create(user: current_user)
        ::UnitAccessRequestJob.perform_later(unit: @unit, user: current_user)

        flash[:success] = t("controllers.access_request_controller.request_sent", unit_name: @unit.name)
        redirect_to root_path
      else
        flash[:alert] =
          t("controllers.access_request_controller.email_not_found", email: current_user.email, unit_name: @unit.name)
        redirect_to new_access_request_path
      end
    else
      flash[:alert] = t("controllers.access_request_controller.unit_not_found", unit_name: unit_name_param)
      redirect_to new_access_request_path
    end
  end

  # GET /access_requests/1/review
  def review
  end

  # PATCH/PUT /access_requests/1/approve
  def approve
    if answer.approve(role: params[:role])
      redirect_to users_path, notice: t("controllers.access_request_controller.approve_success")
    else
      render :review, status: :unprocessable_content
    end
  end

  # PATCH/PUT /access_requests/1/reject
  def reject
    if answer.reject
      redirect_to users_path, notice: t("controllers.access_request_controller.reject_success")
    else
      render :review, status: :unprocessable_content
    end
  end

  # DELETE /access_requests/1
  def destroy
    @access_request.destroy
    redirect_to access_requests_path, notice: t("controllers.access_request_controller.destroy_success")
  end

  private

  def answer
    ::AccessRequests::Answer.new(access_request: @access_request, answered_by: current_user)
  end

  # A user whose request was rejected may ask again, of the same ward or another. A user has one request, so the
  # rejected one goes first.
  def discard_rejected_request
    current_user.access_request&.destroy!
  end

  def authorize_access_request
    authorize @access_request
  end

  def authorize_action
    authorize ::AccessRequest
  end

  def set_access_request
    @access_request = AccessRequest.find(params.expect(:id))
  end

  def access_request_params
    params.expect(access_request: [:unit_name])
  end
end
