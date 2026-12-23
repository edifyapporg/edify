class MeetingsController < ApplicationController
  # The most meetings one page may hold. "Show More" records how many it has loaded as ?limit=, so a refresh fetches
  # them all (see shared/_pager).
  MOST_MEETINGS_PER_PAGE = 1000

  before_action :authenticate_user!
  before_action :authorize_user
  before_action :set_meeting, only: %i[
    show edit update destroy edit_contributors update_contributors edit_music update_music
  ]
  before_action :set_meetings_and_pagy, only: %i[index music show], if: :list_shown?
  before_action :set_list_last_viewed_at, only: %i[index show], if: :list_shown?, unless: -> { params[:page] }
  after_action :verify_authorized

  # GET /meetings
  def index
    @meetings_view_object = ::MeetingsViewObject.new(@meetings, view_context, @pagy)
    # "Show More" asks for the next page as a stream to append. Any other request gets the list itself, including Turbo
    # following the redirect after a meeting is deleted from its page, which still asks for a stream.
    return if params[:page]

    render formats: :html
  end

  # PATCH /meetings/list_viewed
  # The browser reports that the viewer saw the meetings list, when the list's page or a meeting's page opens or
  # refreshes with the list showing (meetings_controller.js). A meeting's page shows it only on a wide screen, and only
  # the browser knows the screen's width. Changes up to now no longer flash (meeting_flash_data).
  def list_viewed
    current_user.update_column(:meetings_list_last_viewed_at, Time.current)
    head :no_content
  end

  # GET /meetings/1
  def show
    @meetings_view_object = ::MeetingsViewObject.new(@meetings, view_context, @pagy) if @meetings
  end

  # GET /meetings/new
  def new
    @meeting = current_unit.meetings.new
  end

  # GET /meetings/1/edit
  def edit
    render :edit_header if header_request?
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

        # From the meeting's page, the form is in place of its heading, and the whole page is re-rendered, since a new
        # date or type changes the earlier and later meetings and the sections. From its own page (meetings/edit), the
        # meeting's page is shown.
        format.turbo_stream do
          if header_request?
            render partial: "meetings/page_stream", locals: { meeting: @meeting }
          else
            redirect_to @meeting, notice: t("controllers.meetings_controller.updated")
          end
        end
      end
    else
      render header_request? ? :edit_header : :edit, formats: :html, status: :unprocessable_content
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

      # The meeting's page has nothing left to show, so it goes to the list.
      format.turbo_stream do
        redirect_to meetings_url, notice: t("controllers.meetings_controller.destroyed"), status: :see_other
      end
    end
  end

  # GET /meetings/1/edit_contributors
  # The meeting page's form for its whole program.
  def edit_contributors
    render :edit_program
  end

  # PATCH/PUT /meetings/1/update_contributors
  def update_contributors
    respond_to do |format|
      format.turbo_stream do
        if @meeting.update(meeting_program_member_params)
          render
        else
          render :edit_program, status: :unprocessable_content
        end
      end
    end
  end

  # GET /meetings/1/edit_music
  def edit_music
    @titles = @meeting.songs.group_by(&:song_type).transform_values { |songs| songs.map(&:title) }
  end

  # PATCH /meetings/1/update_music
  # Saves every song type's titles through Songs::Update, as the API and MCP do, so hymn numbers are looked up and
  # titles matched to the hymnbook the same way.
  def update_music
    @titles = music_params
    result = ::Songs::Update.call(user: current_user, date: @meeting.date, songs: @titles, dry_run: false,
                                  via: "web", client: "web")
    if result.refused?
      @error = result.error
      render :edit_music, status: :unprocessable_content
    else
      render
    end
  end

  # GET /meetings/music
  def music
    use_fluid_container
    @meetings_view_object = ::MeetingsViewObject.new(@meetings, view_context, @pagy)
  end

  private

  def refuse_destroy
    @message = @meeting.errors.full_messages.to_sentence

    respond_to do |format|
      format.html { redirect_to meetings_url, alert: @message }

      # The meeting's page is shown again with the message.
      format.turbo_stream { redirect_to @meeting, alert: @message, status: :see_other }
    end
  end

  # Whether the response shows the meetings list. A meeting's page shows it beside the meeting on a wide screen, but
  # loaded into a frame, as the list's pane or to show one of the page's own frames again, it's only the meeting.
  def list_shown?
    !(action_name == "show" && turbo_frame_request?)
  end

  # Each row of the list flashes if its meeting changed since the list was last viewed (meeting_flash_data). The first
  # view has no earlier one, so nothing flashes. Showing the list doesn't count as a view: the browser reports one when
  # the list is on screen (list_viewed), which a prefetch, or a meeting's page on a phone, never is.
  def set_list_last_viewed_at
    @last_viewed_at = current_user.meetings_list_last_viewed_at || Time.current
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

  # Whether the form is for the meeting page's program section, which edits every role in one form, rather than for one
  # role on the meetings list.
  def header_request?
    turbo_frame_request_id == helpers.dom_id(@meeting, :page_header)
  end

  def program_section_request?
    turbo_frame_request_id == helpers.dom_id(@meeting, :page_program)
  end

  # @return [Hash{String => Array<String>}] each song type's titles from the Music form, without its empty fields. A
  #   type with none left has its songs removed.
  def music_params
    songs = params.permit(songs: ::Song.song_types.keys.index_with { [] }).fetch(:songs, {})
    ::Song.song_types.keys.index_with { |song_type| Array(songs[song_type]).compact_blank }
  end

  def meeting_program_member_params
    params.expect(meeting: [*Meeting::CONTRIBUTOR_TITLES.keys])
  end
end
