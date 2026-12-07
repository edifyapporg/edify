require "rails_helper"

# Every button here changes data (DELETE, PUT, PATCH or POST), so each one must send the right request,
# ask first where it should, and leave the user on a sensible page.
describe "Buttons that change data", :js do
  let(:bishopric_user) { users(:sunny_bishopric) }

  # The delete buttons carry a Bootstrap tooltip, which moves their title aside, so find them by class.
  def delete_within(scope, confirm:)
    accept_confirm(confirm) { find(scope).find(".btn-outline-danger").click }
  end

  context "when deleting" do
    before { login_as bishopric_user, scope: :user }

    it "deletes a member after asking" do
      member = members(:wilderman_kati)
      visit members_path(q: { name_i_cont: "Wilderman" })
      delete_within("#member_#{member.id}", confirm: "Delete this member?")

      expect(page).to have_no_css("#member_#{member.id}")
      expect(Member.exists?(member.id)).to be(false)
    end

    it "keeps the member when the user says no" do
      member = members(:wilderman_kati)
      visit members_path(q: { name_i_cont: "Wilderman" })
      dismiss_confirm("Delete this member?") { find("#member_#{member.id}").find(".btn-outline-danger").click }

      expect(page).to have_css("#member_#{member.id}")
      expect(Member.exists?(member.id)).to be(true)
    end

    # The rest of the member's page is about the deleted member too, so it goes back to the members list.
    it "deletes a member from the member's own page and goes back to the members list" do
      member = members(:wilderman_kati)
      visit member_path(member)
      delete_within("#member_#{member.id}", confirm: "Delete this member?")

      expect(page).to have_text("Member was successfully destroyed.")
      expect(page).to have_current_path(members_path)
      expect(Member.exists?(member.id)).to be(false)
    end

    it "edits a member in place on the member's own page" do
      member = members(:wilderman_kati)
      visit member_path(member)
      expect(page).to have_css("#member_#{member.id}", count: 1)

      within("#member_#{member.id}") { find(".btn-outline-primary").click }
      fill_in "member_name", with: "Wilderman, Katherine"
      within("#member_#{member.id}") { find("button[type=submit]").click }

      expect(page).to have_css("#member_#{member.id}", text: "Katherine", count: 1)
      expect(page).to have_current_path(member_path(member))
      expect(member.reload.name).to eq("Wilderman, Katherine")
    end

    it "deletes a note after asking" do
      note = notes(:note_1)
      visit member_path(note.member)
      delete_within("#note_#{note.id}", confirm: "Delete this note?")

      expect(page).to have_no_text(note.content)
      expect(Note.exists?(note.id)).to be(false)
    end

    it "deletes a song after asking" do
      song = songs(:song_1)
      frame = "#meeting_#{song.meeting.id}_song_#{song.id}"
      visit meetings_path
      find("#nav-music-tab-meeting_#{song.meeting.id}").click
      delete_within(frame, confirm: "Delete this song?")

      expect(page).to have_no_css(frame)
      expect(Song.exists?(song.id)).to be(false)
    end

    it "deletes a talk after asking" do
      talk = talks(:talk_1)
      frame = "#meeting_#{talk.meeting.id}_talk_#{talk.id}"
      visit meetings_path
      delete_within(frame, confirm: "Delete this talk?")

      expect(page).to have_no_css(frame)
      expect(Talk.exists?(talk.id)).to be(false)
    end
  end

  context "when pausing invitations for a member" do
    let(:member) { members(:hill_waylon) }

    before { login_as bishopric_user, scope: :user }

    it "pauses for the chosen period" do
      visit member_path(member)
      click_on "3 months"

      paused_until = 3.months.from_now.to_date
      expect(page).to have_css("#member_#{member.id}", text: "Invitations paused until #{paused_until.strftime('%d %b %Y')}")
      expect(member.reload.paused_until).to eq(paused_until)
      expect(member.paused_on).to eq(Date.current)
      expect(member.paused_by).to eq(bishopric_user.id)
    end

    it "clears the pause" do
      member.update!(paused_until: 1.month.from_now.to_date, paused_on: Date.current, paused_by: bishopric_user.id)
      visit member_path(member)
      expect(page).to have_css("#member_#{member.id}", text: "Invitations paused until")
      click_on "Clear"

      expect(page).to have_no_css("#member_#{member.id}", text: "Invitations paused until")
      expect(member.reload.paused_until).to be_nil
      expect(member.paused_on).to be_nil
      expect(member.paused_by).to be_nil
    end
  end

  context "when changing the user's own account" do
    let(:user) { users(:sunny_music) }

    before { login_as user, scope: :user }

    it "removes the avatar" do
      # An SVG can't be resized, so the page shows the Gravatar instead and the spec doesn't need libvips, which CI lacks.
      user.avatar.attach(io: file_fixture("avatar.svg").open, filename: "avatar.svg", content_type: "image/svg+xml")
      visit settings_avatar_path
      click_on "Remove avatar"

      expect(page).to have_current_path(settings_avatar_path)
      expect(page).to have_no_button("Remove avatar")
      expect(page).to have_no_link("Remove avatar")
      expect(user.reload.avatar).not_to be_attached
    end

    it "deactivates the account after asking" do
      visit settings_password_path
      accept_confirm("Are you sure? You cannot undo this.") { click_on "Deactivate my account" }

      expect(page).to have_current_path(root_path)
      expect(User.exists?(user.id)).to be(false)
    end

    it "keeps the account when the user says no" do
      visit settings_password_path
      dismiss_confirm("Are you sure? You cannot undo this.") { click_on "Deactivate my account" }

      expect(page).to have_current_path(settings_password_path)
      expect(User.exists?(user.id)).to be(true)
    end
  end

  context "when an admin is impersonating a user" do
    it "stops impersonating" do
      login_as users(:admin), scope: :user
      visit "/madmin/users/#{users(:sunny_music).id}"
      click_on "Impersonate"
      expect(page).to have_text(users(:sunny_music).name)

      click_on "Stop impersonating"

      expect(page).to have_current_path(root_path)
      expect(page).to have_no_text("Stop impersonating")
    end
  end
end
