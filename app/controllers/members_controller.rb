class MembersController < ApplicationController
  before_action :authenticate_user!
  before_action :authorize_user
  before_action :set_member, only: %i[show edit update destroy]
  after_action :verify_authorized

  # GET /members
  def index
    # Only the pager's Show More link asks for the next page as a turbo stream. The browser follows a redirect from a
    # Turbo form submission with the same Accept header, and that request should get the page.
    load_members
    render formats: :html if request.format.turbo_stream? && params[:page].blank?
  end

  # PATCH /members/moved_filter
  # Saves the "Hide moved members" preference and re-renders the roster in
  # place. It lives here rather than on the settings form so the list, the count
  # and the filter controls can all be replaced without a page load.
  def moved_filter
    current_user.update(moved_filter_params)
    load_members
  end

  # GET /members/1
  def show
  end

  # GET /members/new
  def new
    @member = current_unit.members.new
  end

  # GET /members/1/edit
  def edit
  end

  # POST /members
  def create
    @member = current_unit.members.new(member_params)

    if @member.save
      respond_to do |format|
        format.html do
          redirect_to @member, notice: t("controllers.members_controller.created")
        end

        format.turbo_stream do
          render turbo_stream: turbo_stream.prepend(:members, partial: "members/member", locals: { member: @member })
        end
      end
    else
      render :new, status: :unprocessable_content
    end
  end

  # PATCH/PUT /members/1
  def update
    if @member.update(member_params)
      respond_to do |format|
        format.html do
          redirect_to @member, notice: t("controllers.members_controller.updated")
        end

        format.turbo_stream do
          render turbo_stream: turbo_stream.replace(@member, partial: "members/member", locals: { member: @member })
        end
      end
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /members/1
  def destroy
    @member.destroy

    respond_to do |format|
      format.html do
        redirect_to members_url, notice: t("controllers.members_controller.destroyed")
      end

      format.turbo_stream do
        if deleted_from_member_page?
          redirect_to members_url, notice: t("controllers.members_controller.destroyed"), status: :see_other
        else
          render turbo_stream: turbo_stream.remove(@member)
        end
      end
    end
  end

  # POST /members/upsert
  # This is an upsert using name and birth year (from the given birthdate) as a composite unique key
  def upsert
    @member = current_unit.members.find_or_initialize_by(name: member_params[:name],
                                                         birth_year: Member.birth_year_from(member_params[:birthdate]))
    existing_member = @member.persisted?
    @member.assign_attributes(member_params)

    if @member.save
      respond_to do |format|
        format.json do
          if existing_member
            status = :ok
            synced_on = Date.current
          else
            status = :created
            synced_on = @member.created_at.to_date
          end

          @member.update_column(:synced_on, synced_on)
          render json: @member.to_json, status: status
        end
      end
    else
      respond_to do |format|
        format.json { render json: @member.errors.full_messages.to_json, status: :unprocessable_content }
      end
    end
  end

  private

  # Removing the card is enough on the members list, but the member's own page is all about the deleted member. Turbo
  # asks for a turbo stream either way, so the page the request came from tells them apart.
  def deleted_from_member_page?
    request.referrer.present? && URI(request.referrer).path == member_path(@member)
  rescue URI::InvalidURIError
    false
  end

  def set_member
    @member = current_unit.members.find(params.expect(:id))
  end

  def load_members
    # Narrowed before Ransack sees it, so the hide-moved-members preference survives sorting, searching and paging.
    @q = current_unit.visible_members_for(current_user).with_last_talk_date.ransack(params[:q])
    @q.sorts = ["name asc"] if @q.sorts.empty?
    @pagy, @members = pagy(@q.result.includes(:unit), items: params[:items])
  end

  def moved_filter_params
    params.expect(user: [:hide_moved_members])
  end

  def member_params
    params.expect(
      member: [:birth_year,
               :birthdate,
               :email,
               :gender,
               :name,
               :paused_on,
               :paused_by,
               :paused_until,
               :phone_number],
    )
  end
end
