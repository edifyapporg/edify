require "rails_helper"

# Deleting from the meetings page arrives as a Turbo stream request; these cover the HTML responses.
RSpec.describe "Meetings" do
  before { login_as users(:sunny_bishopric), scope: :user }

  describe "DELETE /meetings/:id" do
    it "returns to the meetings list after deleting a meeting without talks" do
      delete meeting_path(meetings(:meeting_1))

      expect(response).to redirect_to(meetings_url)
      expect(flash[:notice]).to eq("Meeting was successfully destroyed.")
    end

    it "returns to the meetings list with the reason when the meeting has talks" do
      delete meeting_path(meetings(:meeting_2))

      expect(response).to redirect_to(meetings_url)
      expect(flash[:alert]).to eq("This meeting has talks. Move or delete them before deleting the meeting.")
      expect(Meeting.exists?(meetings(:meeting_2).id)).to be(true)
    end
  end
end
