require "rails_helper"

# A browser follows a 302 after a form post with a GET, but Turbo sends a link's PUT, PATCH or DELETE as that method
# and fetch follows a 302 with the same method again. A 303 makes every one of these redirects land as a GET.
RSpec.describe "Redirects after a PUT, PATCH or DELETE" do
  let(:bishopric) { users(:sunny_bishopric) }

  before { login_as bishopric, scope: :user }

  shared_examples "a see-other redirect" do |location|
    it "redirects with 303 See Other" do
      make_request

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(instance_exec(&location))
    end
  end

  describe "PATCH /members/:id" do
    subject(:make_request) { patch member_path(members(:hill_waylon)), params: { member: { name: "Hill, Wayne" } } }

    it_behaves_like "a see-other redirect", -> { member_path(members(:hill_waylon)) }
  end

  describe "DELETE /members/:id" do
    subject(:make_request) { delete member_path(members(:hill_waylon)) }

    it_behaves_like "a see-other redirect", -> { members_url }
  end

  describe "PATCH /meetings/:id" do
    subject(:make_request) { patch meeting_path(meetings(:meeting_2)), params: { meeting: { scheduler_id: users(:sunny_clerk).id } } }

    it_behaves_like "a see-other redirect", -> { meeting_path(meetings(:meeting_2)) }
  end

  describe "DELETE /meetings/:meeting_id/talks/:id" do
    subject(:make_request) { delete meeting_talk_path(meetings(:meeting_2), talks(:talk_1)) }

    it_behaves_like "a see-other redirect", -> { talks_url }
  end

  describe "DELETE /members/:member_id/notes/:id" do
    subject(:make_request) { delete member_note_path(members(:hill_waylon), notes(:note_1)) }

    it_behaves_like "a see-other redirect", -> { member_url(members(:hill_waylon)) }
  end

  describe "PATCH /users/:id" do
    subject(:make_request) { patch user_path(users(:sunny_music)), params: { user: { role: "clerk" } } }

    it_behaves_like "a see-other redirect", -> { users_path }
  end

  describe "DELETE /users/:id" do
    subject(:make_request) { delete user_path(users(:sunny_music)) }

    it_behaves_like "a see-other redirect", -> { users_url }
  end

  describe "PUT /access_requests/:id/approve" do
    subject(:make_request) { put approve_access_request_path(access_requests(:access_request_1)), params: { role: "clerk" } }

    it_behaves_like "a see-other redirect", -> { users_path }
  end

  describe "PUT /access_requests/:id/reject" do
    subject(:make_request) { put reject_access_request_path(access_requests(:access_request_1)) }

    it_behaves_like "a see-other redirect", -> { users_path }
  end

  describe "DELETE /access_requests/:id" do
    subject(:make_request) { delete access_request_path(access_requests(:access_request_1)) }

    it_behaves_like "a see-other redirect", -> { access_requests_path }
  end

  describe "PUT /members/possible_duplicates/merge" do
    subject(:make_request) do
      put merge_members_possible_duplicates_path,
          params: { keep_id: members(:hill_waylon).id, remove_id: members(:zboncak_ivy).id }
    end

    it_behaves_like "a see-other redirect", -> { members_possible_duplicates_path }
  end

  describe "PUT /settings/remove_avatar" do
    subject(:make_request) { put settings_remove_avatar_path }

    it_behaves_like "a see-other redirect", -> { settings_avatar_path }
  end

  describe "PUT /users (Devise account update)" do
    context "when the update succeeds" do
      subject(:make_request) do
        put user_registration_path, params: { user: { first_name: "Sunny", current_password: "password" } }
      end

      it_behaves_like "a see-other redirect", -> { settings_password_path }
    end

    context "when the update fails" do
      subject(:make_request) do
        put user_registration_path, params: { user: { first_name: "Sunny", current_password: "wrong" } }
      end

      it_behaves_like "a see-other redirect", -> { settings_password_path }
    end
  end

  describe "DELETE /users (Devise account deactivation)" do
    subject(:make_request) { delete user_registration_path }

    it_behaves_like "a see-other redirect", -> { root_path }
  end
end
