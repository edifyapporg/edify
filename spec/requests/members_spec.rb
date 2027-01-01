require "rails_helper"

RSpec.describe "Members" do
  let(:user) { users(:sunny_bishopric) }
  let(:member) { members(:bartell_randal) }

  before { login_as user, scope: :user }

  describe "GET /members/:id/edit" do
    it "shows the stored birth year" do
      get edit_member_path(member)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('name="member[birth_year]"', 'value="1997"')
      expect(response.body).not_to include("member[birthdate]")
    end
  end

  describe "GET /members/new" do
    it "asks for a birth year" do
      get new_member_path

      expect(response.body).to include('name="member[birth_year]"')
      expect(response.body).not_to include("member[birthdate]")
    end
  end

  describe "POST /members" do
    def create_member(birth_year)
      post members_path, params: { member: { name: "Newcomer, Nia", gender: "female", birth_year: birth_year } }
    end

    it "adds a member who turns eight this year" do
      expect { create_member(Date.current.year - 8) }.to change(Member, :count).by(1)
      expect(Member.find_by(name: "Newcomer, Nia").birth_year).to eq(Date.current.year - 8)
    end

    it "refuses a member who turns seven this year" do
      expect { create_member(Date.current.year - 7) }.not_to change(Member, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Birth year member is not old enough")
    end
  end

  describe "PATCH /members/:id" do
    def update(birth_year)
      patch member_path(member), params: { member: { name: member.name, gender: member.gender, birth_year: birth_year } }
    end

    it "changes the birth year" do
      update("1996")
      expect(member.reload.birth_year).to eq(1996)
    end

    it "refuses a blank or future birth year" do
      update("")
      expect(response).to have_http_status(:unprocessable_content)

      update((Date.current.year + 1).to_s)
      expect(response).to have_http_status(:unprocessable_content)
      expect(member.reload.birth_year).to eq(1997)
    end
  end

  describe "GET /members/:id" do
    let!(:note) { member.notes.create!(date: Date.current, content: "Out of town until spring") }

    it "gives the bishopric the edit, pause and note controls" do
      get member_path(member)

      expect(response.body).to include(edit_member_path(member), "Pause Invitations", "Clear")
      expect(response.body).to include(%(action="#{member_notes_path(member)}"))
      expect(response.body).to include(edit_member_note_path(member, note), %(action="#{member_note_path(member, note)}"))
    end

    context "when the user is a clerk" do
      let(:user) { users(:sunny_clerk) }

      it "shows the member, notes and talks without controls the clerk can't use" do
        member.update!(paused_until: 1.month.from_now.to_date, paused_on: Date.current)

        get member_path(member)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Invitations paused until", "Out of town until spring", "Talks")
        expect(response.body).not_to include(edit_member_path(member), %(action="#{member_path(member)}"))
        expect(response.body).not_to include("Pause Invitations")
        expect(response.body).not_to include(%(action="#{member_notes_path(member)}"))
        expect(response.body).not_to include(edit_member_note_path(member, note), %(action="#{member_note_path(member, note)}"))
      end
    end
  end

  describe "GET /members with a search" do
    it "searches with a predicate that ignores case" do
      get members_path

      expect(response.body).to include('name="q[name_i_cont]"')
    end

    it "carries the active sort and filters along with a search" do
      get members_path(q: { newcomers: "true", gender_eq: "", name_i_cont: "nora", s: Member::LAST_TALK_SORTS })

      hidden_fields = response.parsed_body.css("form.member_search input[type=hidden]")
      expect(hidden_fields.map { |field| [field["name"], field["value"]] }).to contain_exactly(
        ["q[newcomers]", "true"], *Member::LAST_TALK_SORTS.map { |sort| ["q[s][]", sort] }
      )
    end

    it "ignores case" do
      get members_path(q: { name_i_cont: "BARTELL, randal" })

      expect(response.body).to include("Bartell, Randal")
      expect(response.body).not_to include("Predovic, Mohamed")
    end
  end

  describe "GET /members filtered to new members" do
    before do
      user.unit.members.update_all(created_at: user.unit.first_synced_on)
      user.unit.members.create!(name: "Newcomer, Nora", gender: :female, birth_year: 1990)
    end

    it "lists only new members, in any sort" do
      [nil, "birth_year desc", Member::LAST_TALK_SORTS].each do |sort|
        get members_path(q: { newcomers: true, s: sort })

        expect(response.body).to include("Newcomer, Nora")
        expect(response.body).not_to include("Bartell, Randal")
      end
    end

    it "narrows the other filters and the search" do
      get members_path(q: { newcomers: true, gender_eq: "0" })
      expect(response.body).not_to include("Newcomer, Nora")

      get members_path(q: { newcomers: true, name_i_cont: "nora" })
      expect(response.body).to include("Newcomer, Nora")
    end

    it "doesn't fail on a value the filter never sends" do
      get members_path(q: { newcomers: "nonsense" })
      expect(response).to have_http_status(:ok)

      get members_path(q: { newcomers: %w[1 2] })
      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /members asking for a turbo stream" do
    let(:turbo_stream) { { "Accept" => "#{Mime[:turbo_stream]}, text/html" } }

    it "sends the next page as a stream for the pager" do
      get members_path(page: 2), headers: turbo_stream

      expect(response.media_type).to eq(Mime[:turbo_stream].to_s)
      expect(response.body).to include('<turbo-stream action="append" target="members">')
    end

    # The browser follows a redirect from a Turbo form submission with the form's Accept header.
    it "sends the page itself without a page number" do
      get members_path, headers: turbo_stream

      expect(response.media_type).to eq("text/html")
      expect(response.body).to include('id="members"')
    end
  end

  describe "DELETE /members/:id from Turbo" do
    let(:turbo_stream) { { "Accept" => "#{Mime[:turbo_stream]}, text/html" } }

    it "removes the card on the members list" do
      delete member_path(member), headers: turbo_stream.merge("Referer" => members_url)

      expect(response.media_type).to eq(Mime[:turbo_stream].to_s)
      expect(response.body).to include(%(<turbo-stream action="remove" target="member_#{member.id}">))
      expect(Member.exists?(member.id)).to be(false)
    end

    it "goes back to the members list from the member's own page" do
      delete member_path(member), headers: turbo_stream.merge("Referer" => member_url(member))

      expect(response).to redirect_to(members_url)
      expect(response).to have_http_status(:see_other)
      expect(Member.exists?(member.id)).to be(false)
    end
  end
end
