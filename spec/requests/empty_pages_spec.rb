require "rails_helper"

RSpec.describe "Pages of a ward with nothing in it yet" do
  let(:unit) { Unit.create!(name: "Fountain Valley Ward") }
  let(:user) { users(:new_unit) }

  def visit_as(role, path)
    user.update!(unit: unit, role: role)
    login_as user, scope: :user
    get path
  end

  def empty_state
    response.parsed_body.at_css(".empty-state")
  end

  def empty_state_link
    empty_state.at_css("a")&.[]("href")
  end

  describe "Meetings" do
    %i[bishopric clerk music].each do |role|
      it "offers a #{role} user the first meeting's form" do
        visit_as(role, "/meetings")
        expect(empty_state_link).to eq("/meetings/new")
        expect(response.body).not_to include("End of List")
      end
    end

    it "offers a program user no button" do
      visit_as(:program, "/meetings")
      expect(empty_state.text).to include("once a leader adds them")
      expect(empty_state_link).to be_nil
    end

    it "keeps the usual list when a filter finds nothing in a ward with meetings" do
      unit.meetings.create!(date: Date.current, meeting_type: :sacrament_meeting)
      visit_as(:bishopric, "/meetings?q[meeting_type_eq]=#{Meeting.meeting_types['ward_conference']}")
      expect(empty_state).to be_nil
      expect(response.body).to include("End of List")
    end
  end

  describe "Members" do
    %i[bishopric clerk].each do |role|
      it "sends a #{role} user to the import page" do
        visit_as(role, "/members")
        expect(empty_state_link).to eq("/import_jobs/new")
        expect(response.body).not_to include("End of List")
      end
    end

    it "keeps the usual list when a search finds no one in a ward with members" do
      unit.members.create!(name: "Doe, Jane", gender: :female, birth_year: 1980)
      visit_as(:bishopric, "/members?q[name_i_cont]=Nobody")
      expect(empty_state).to be_nil
      expect(response.body).to include("End of List")
    end
  end

  describe "Imports" do
    it "offers the first import, with one button" do
      visit_as(:clerk, "/import_jobs")
      expect(empty_state_link).to eq("/import_jobs/new")
      expect(response.parsed_body.css("a[href='/import_jobs/new']").size).to eq(1)
    end

    it "lists the imports once there are any" do
      unit.import_jobs.create!(status: :finished)
      visit_as(:clerk, "/import_jobs")
      expect(empty_state).to be_nil
      expect(response.parsed_body.css("#import_jobs tr").size).to eq(1)
      expect(response.parsed_body.css("a[href='/import_jobs/new']").size).to eq(1)
    end
  end
end
