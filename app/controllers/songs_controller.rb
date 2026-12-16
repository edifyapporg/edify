class SongsController < ApplicationController
  before_action :authenticate_user!
  before_action :authorize_user
  before_action :set_meeting
  before_action :set_song, only: %i[show edit update destroy]
  after_action :verify_authorized

  # GET /meetings/1/songs/1
  def show
  end

  # GET /meetings/1/songs/new
  def new
    @song = @meeting.songs.new
  end

  # GET /meetings/1/songs/1/edit
  def edit
  end

  # POST /meetings/1/songs
  def create
    @song = @meeting.songs.new(song_params)

    if @song.save
      respond_to do |format|
        format.html do
          redirect_to @song, notice: t("controllers.songs_controller.created")
        end

        format.turbo_stream { render turbo_stream: songs_in_program_order_stream }
      end
    else
      render :new, status: :unprocessable_content
    end
  end

  # PATCH/PUT /meetings/1/songs/1
  def update
    if @song.update(song_params)
      respond_to do |format|
        format.html do
          redirect_to @song, notice: t("controllers.songs_controller.updated")
        end

        format.turbo_stream { render turbo_stream: songs_in_program_order_stream }
      end
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /meetings/1/songs/1
  def destroy
    @song.destroy

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [turbo_stream.remove("meeting_#{@song.meeting.id}_song_#{@song.id}"),
                              meeting_page_stream(@meeting, part: :page_music)]
      end
    end
  end

  private

  # Shows the meeting's songs again, on its card on the meetings list and on its page, whichever is open, so a song just
  # added, or one whose type changed, takes its place in program order.
  def songs_in_program_order_stream
    [turbo_stream.update("meeting_#{@meeting.id}_songs", partial: "songs/song", collection: @meeting.songs.reload),
     meeting_page_stream(@meeting, part: :page_music)]
  end

  def set_meeting
    @meeting = current_unit.meetings.find(params.expect(:meeting_id))
  end

  def set_song
    @song = @meeting.songs.find(params.expect(:id))
  end

  def song_params
    params.expect(song: [:song_type, :title])
  end
end
