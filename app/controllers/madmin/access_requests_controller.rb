module Madmin
  class AccessRequestsController < Madmin::ResourceController
    before_action :require_pending, only: [:approve, :reject]

    # PUT /madmin/access_requests/1/approve
    def approve
      respond_with_answer(answer.approve(role: params[:role]), "approve_success")
    end

    # PUT /madmin/access_requests/1/reject
    def reject
      respond_with_answer(answer.reject, "reject_success")
    end

    private

    # Answers as the website does, with the same emails to the requester and the ward's bishopric.
    def answer
      ::AccessRequests::Answer.new(access_request: @record, answered_by: current_user)
    end

    def respond_with_answer(saved, message)
      if saved
        redirect_to resource.show_path(@record), notice: t("controllers.access_request_controller.#{message}")
      else
        redirect_to resource.show_path(@record), alert: @record.errors.full_messages.to_sentence
      end
    end

    # A page left open can still show the buttons after someone else has answered.
    def require_pending
      return if @record.pending?

      redirect_to resource.show_path(@record),
                  alert: t("controllers.madmin.access_requests_controller.already_answered")
    end
  end
end
