require "rails_helper"

RSpec.describe "Setup checklist on the home page" do
  let(:unit) { Unit.create!(name: "Fountain Valley Ward") }
  let(:user) { users(:new_unit) }

  def steps
    get "/"
    response.parsed_body.css("section[aria-labelledby=setup_checklist_title] li")
  end

  def add_member
    unit.members.create!(name: "Doe, Jane", gender: :female, birth_year: 1980, synced_on: Date.current)
  end

  def add_meeting
    unit.meetings.create!(date: Date.current.next_occurring(:sunday), meeting_type: :sacrament_meeting)
  end

  %i[bishopric clerk].each do |role|
    it "shows a new ward's #{role} every step, as links" do
      user.update!(unit: unit, role: role)
      login_as user, scope: :user

      expect(steps.css("a").pluck("href")).to eq(
        ["/import_jobs/new", "/meetings", "https://docs.edifyapp.org/getting-started/joining-a-ward/"]
      )
    end
  end

  it "checks off a step that is done" do
    user.update!(unit: unit, role: :bishopric)
    add_member
    login_as user, scope: :user

    expect(steps.first.text.squish).to eq("Import your members (done)")
    expect(steps.css("a").pluck("href")).to start_with("/meetings")
  end

  it "goes away once the ward has members and a meeting" do
    user.update!(unit: unit, role: :bishopric)
    add_member
    add_meeting
    login_as user, scope: :user

    expect(steps).to be_empty
    expect(response.body).to include(unit.name)
  end

  %i[music program].each do |role|
    it "does not show it to a #{role} user" do
      user.update!(unit: unit, role: role)
      login_as user, scope: :user

      expect(steps).to be_empty
    end
  end

  it "does not show it to a visitor or to a user without a ward" do
    expect(steps).to be_empty

    login_as user, scope: :user
    expect(steps).to be_empty
  end
end
