class MeetingsController < ApplicationController
  include ActionView::RecordIdentifier

  # The most meetings one page may hold. "Show More" records how many it has loaded as ?limit=, so a refresh fetches
  # them all (see shared/_pager).
  MOST_MEETINGS_PER_PAGE = 1000

  before_action :authenticate_user!
  before_action :authorize_user
  before_action :set_meeting, only: %i[show edit update destroy edit_contributors update_contributors]
  before_action :set_meetings_and_pagy, only: %i[index music]
  after_action :verify_authorized

  # GET /meetings
  def index
    @meetings_view_object = ::MeetingsViewObject.new(@meetings, view_context, @pagy)
    # "Show More" asks for the next page as a stream to append. Any other request gets the list itself, including Turbo
    # following the redirect after a meeting is deleted from its page, which still asks for a stream.
    render formats: :html unless params[:page]
  end

  # GET /meetings/1
  def show
  end

  # GET /meetings/new
  def new
    @meeting = current_unit.meetings.new
  end

  # GET /meetings/1/edit
  def edit
  end

  # POST /meetings
  def create
    @meeting = current_unit.meetings.new(meeting_params)

    if @meeting.save
      respond_to do |format|
        format.html do
          redirect_to meetings_path, notice: t("controllers.meetings_controller.created")
        end

        format.turbo_stream
      end
    else
      render :new, status: :unprocessable_content
    end
  end

  # PATCH/PUT /meetings/1
  def update
    if @meeting.update(meeting_params)
      respond_to do |format|
        format.html do
          redirect_to @meeting, notice: t("controllers.meetings_controller.updated")
        end

        # From the meeting's card on the meetings list, the form is in the card's frame. From the meeting's page, it
        # is on its own page (see meetings/edit), so the page is shown again.
        format.turbo_stream do
          if turbo_frame_request?
            render turbo_stream: turbo_stream.replace(@meeting,
                                                      partial: "meetings/meeting",
                                                      locals: { meeting: @meeting })
          else
            redirect_to @meeting, notice: t("controllers.meetings_controller.updated")
          end
        end
      end
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /meetings/1
  def destroy
    # A meeting with talks refuses to be destroyed; the talks would lose their date and ward.
    return refuse_destroy unless @meeting.destroy

    respond_to do |format|
      format.html do
        redirect_to meetings_url, notice: t("controllers.meetings_controller.destroyed")
      end

      # The meeting's card on the meetings list deletes it from within the card's frame. Its page has nothing left to
      # show, so it goes to the list.
      format.turbo_stream do
        if turbo_frame_request?
          render turbo_stream: turbo_stream.remove(@meeting)
        else
          redirect_to meetings_url, notice: t("controllers.meetings_controller.destroyed"), status: :see_other
        end
      end
    end
  end

  # GET /meetings/1/edit_contributors
  def edit_contributors
  end

  # PATCH/PUT /meetings/1/update_contributors
  def update_contributors
    respond_to do |format|
      format.turbo_stream do
        if @meeting.update(meeting_program_member_params)
          render turbo_stream: [turbo_stream.replace(dom_id(@meeting, :contributors),
                                                     partial: "meetings/contributors",
                                                     locals: { meeting: @meeting }),
                                meeting_page_stream(@meeting, part: :page_program)]
        else
          render :edit_contributors, status: :unprocessable_content
        end
      end
    end
  end

  # GET /meetings/music
  def music
    use_fluid_container
    @meetings_view_object = ::MeetingsViewObject.new(@meetings, view_context, @pagy)
  end

  private

  def refuse_destroy
    message = @meeting.errors.full_messages.to_sentence

    respond_to do |format|
      format.html { redirect_to meetings_url, alert: message }

      # Shown just above the meeting's card, where the user clicked. Turbo replaces an earlier copy with the same id.
      # From the meeting's page, which isn't in a frame, the page is shown again with the message.
      format.turbo_stream do
        if turbo_frame_request?
          render turbo_stream: turbo_stream.before(@meeting, partial: "meetings/destroy_refused",
                                                             locals: { meeting: @meeting, message: message }),
                 status: :unprocessable_content
        else
          redirect_to @meeting, alert: message, status: :see_other
        end
      end
    end
  end

  def set_meetings_and_pagy
    @q = current_unit.meetings.ransack(params[:q])
    @q.sorts = ["date desc"] if @q.sorts.empty?
    @pagy, @meetings = pagy(@q.result.includes(:talks, :songs, :scheduler), client_limit: MOST_MEETINGS_PER_PAGE)
  end

  # A meeting's page that's open when the meeting is deleted elsewhere refreshes to this action. It stays where it is
  # and says the meeting no longer exists, rather than going somewhere the viewer didn't ask to go. It sets no notice:
  # notices are shared by every tab in the browser, so a meetings list open in another tab could show it. Other actions
  # on a missing meeting are still not found.
  def set_meeting
    @meeting = current_unit.meetings.find_by(id: params.expect(:id))
    return if @meeting

    raise ::ActiveRecord::RecordNotFound unless action_name == "show"

    render :gone, status: :not_found
  end

  # Only those who may choose the scheduler can set it; from anyone else it is ignored, leaving a new meeting
  # unassigned and an existing one's scheduler as it was.
  def meeting_params
    fields = [:date, :meeting_type]
    fields << :scheduler_id if policy(::Meeting).change_scheduler?
    params.expect(meeting: fields)
  end

  def meeting_program_member_params
    params.expect(meeting: [*Meeting::CONTRIBUTOR_TITLES.keys])
  end
end
