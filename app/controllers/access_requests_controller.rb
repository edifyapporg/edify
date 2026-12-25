class AccessRequestsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_access_request, only: %i[review approve reject destroy]
  before_action :authorize_access_request, only: %i[review approve reject destroy]
  before_action :authorize_action, except: %i[review approve reject destroy]
  after_action :verify_authorized

  # GET /access_requests/new
  def new
    @submission = ::AccessRequests::Submission.new(user: current_user)
  end

  # POST /access_requests
  def create
    @submission = ::AccessRequests::Submission.new(user: current_user, unit_name: access_request_params[:unit_name])

    if @submission.submit
      flash[:success] = t("controllers.access_request_controller.request_sent", unit_name: @submission.unit.name)
      redirect_to root_path
    else
      render :new, status: :unprocessable_content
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
