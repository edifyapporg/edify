require "rails_helper"

RSpec.describe Units::SetupChecklist do
  subject(:checklist) { described_class.new(unit: unit) }

  let(:unit) { Unit.create!(name: "Fountain Valley Ward") }

  def add_member(synced_on:)
    unit.members.create!(name: "Doe, Jane", gender: :female, birth_year: 1980, synced_on: synced_on)
  end

  def add_meeting
    unit.meetings.create!(date: Date.current.next_occurring(:sunday), meeting_type: :sacrament_meeting)
  end

  it "has nothing done for a new ward" do
    users(:new_unit).update!(unit: unit, role: :bishopric)

    expect(checklist).to have_attributes(members_imported?: false, meeting_added?: false, others_joined?: false,
                                         finished?: false)
  end

  it "counts members an import saved, even when some rows failed" do
    add_member(synced_on: Date.current)
    unit.import_jobs.create!(status: :failed, succeeded_count: 1, failed_count: 1)

    expect(checklist).to be_members_imported
    expect(checklist).not_to be_finished
  end

  it "does not count a member added by hand" do
    add_member(synced_on: nil)
    expect(checklist).not_to be_members_imported
  end

  it "does not count an import that read rows but saved no one" do
    unit.import_jobs.create!(status: :failed, succeeded_count: 5)
    expect(checklist).not_to be_members_imported
  end

  it "counts others once a second user joins" do
    users(:new_unit).update!(unit: unit, role: :bishopric)
    users(:unassigned).update!(unit: unit, role: :clerk)

    expect(checklist).to be_others_joined
  end

  it "is finished with members and a meeting, even if no one else has joined" do
    add_member(synced_on: Date.current)
    add_meeting

    expect(checklist).to be_finished
    expect(checklist).not_to be_others_joined
  end
end
