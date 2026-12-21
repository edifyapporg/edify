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

        format.turbo_stream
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

        format.turbo_stream
      end
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /meetings/1/songs/1
  def destroy
    @song.destroy

    respond_to(&:turbo_stream)
  end

  private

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
