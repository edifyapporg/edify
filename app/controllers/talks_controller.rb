class TalksController < ApplicationController
  include ChangedMeetings

  # The most talks one page of the talks list may hold. "Show More" records how many it has loaded as ?limit=, so a
  # refresh fetches them all (see shared/_pager).
  MOST_TALKS_PER_PAGE = 1000

  before_action :authenticate_user!
  before_action :authorize_user
  before_action :set_meeting, except: :index
  before_action :set_talk, only: %i[show edit update destroy move reschedule destinations]
  after_action :verify_authorized

  # GET /talks
  def index
    # unscope(:order) is needed to remove the position order inserted by acts_as_list
    @q = current_unit.talks.unscope(:order).sort_by_meeting_date_desc.ransack(params[:q])
    @pagy, @talks = pagy(@q.result.includes(:member, :meeting), client_limit: MOST_TALKS_PER_PAGE)
  end

  # GET /meetings/1/talks/1
  def show
  end

  # GET /meetings/1/talks/new
  def new
    @talk = @meeting.talks.new
  end

  # GET /meetings/1/talks/1/edit
  def edit
  end

  # POST /meetings/1/talks
  def create
    @talk = @meeting.talks.new(talk_params)

    if @talk.save
      record_changed_meetings(@meeting)
      respond_to do |format|
        format.html do
          redirect_to @talk, notice: t("controllers.talks_controller.created")
        end

        format.turbo_stream
      end
    else
      render :new, status: :unprocessable_content
    end
  end

  # PATCH/PUT /meetings/1/talks/1
  def update
    if @talk.update(talk_params)
      record_changed_meetings(@meeting)
      respond_to do |format|
        format.html do
          redirect_to @talk, notice: t("controllers.talks_controller.updated")
        end

        format.turbo_stream
      end
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /meetings/1/talks/1
  def destroy
    @talk.destroy
    record_changed_meetings(@meeting)

    respond_to do |format|
      format.html do
        redirect_to talks_url, notice: t("controllers.talks_controller.destroyed")
      end

      format.turbo_stream
    end
  end

  # PATCH /meetings/1/talks/1/move
  def move
    respond_to do |format|
      format.json do
        position = params[:position]&.to_i

        if position.present? && @talk.insert_at(position)
          record_changed_meetings(@meeting)
          head :ok
        else
          @talk.errors.add(:position, "was not provided") if position.nil?

          render json: @talk.errors.full_messages.to_json, status: :unprocessable_content
        end
      end
    end
  end

  # PATCH /meetings/1/talks/1/reschedule
  # Moves the talk to another of the unit's meetings through Talks::Move, so the web follows the same rules and
  # refusals as the API and MCP. Without new_position the talk goes to the end of that meeting's talks. After a move,
  # flash[:undo_move] holds the move's message, the talk, its new meeting, and its old meeting and position, which the
  # meeting page shows with Undo (meetings/page/_undo_move). Undo sends them back to this action with undo set, which
  # moves the talk back with a plain notice and no further Undo.
  def reschedule
    destination = current_unit.meetings.find(params.expect(:new_meeting_id))
    undoing = params[:undo].present?
    undo = { "talk_id" => @talk.id, "meeting_id" => @meeting.id, "position" => @talk.position,
             "destination_id" => destination.id }
    result = ::Talks::Move.call(user: current_user, date: @meeting.date, dry_run: false, via: "web", client: "web",
                                position: @talk.position, speaker: @talk.speaker_name, new_date: destination.date,
                                new_position: new_position_param)

    if result.refused?
      redirect_back_or_to meeting_path(@meeting), alert: result.error
      return
    end

    # The talk left one meeting and joined the other, so both have changed, whether moving or undoing a move.
    record_changed_meetings(@meeting, destination)
    if undoing
      redirect_back_or_to meeting_path(@meeting), notice: moved_message("moved_back", destination)
    else
      flash[:undo_move] = undo.merge("message" => moved_message("rescheduled", destination))
      redirect_back_or_to meeting_path(@meeting)
    end
  end

  # GET /meetings/1/talks/1/destinations
  # The meetings the talk can move to, for the meeting page's "Move to another Sunday" sheet: every meeting from today
  # on except the talk's own, of any type, since meeting types are informational.
  def destinations
    @destinations = current_unit.meetings.occurring_on_or_after(Date.current).where.not(id: @meeting.id)
                                .oldest_first.includes(:talks)
  end

  private

  def moved_message(key, destination)
    t("controllers.talks_controller.#{key}", speaker: @talk.speaker_name, date: l(destination.date, format: :long))
  end

  # A whole number, or what was sent, so Talks::Move refuses anything else; nil when none was sent.
  def new_position_param
    value = params[:new_position]
    return if value.blank?

    Integer(value, 10, exception: false) || value
  end

  def set_meeting
    @meeting = current_unit.meetings.find(params.expect(:meeting_id))
  end

  def set_talk
    @talk = @meeting.talks.find(params.expect(:id))
  end

  def talk_params
    params.expect(talk: [:speaker_name, :purpose, :topic])
  end
end
