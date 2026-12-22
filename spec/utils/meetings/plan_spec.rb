require "rails_helper"

RSpec.describe Meetings::Plan do
  let(:user) { users(:sunny_bishopric) }
  let(:unit) { units(:sunny_hills) }

  around { |example| travel_to(Date.new(2026, 6, 3)) { example.run } }

  def plan(from: Date.new(2026, 6, 3), to: Date.new(2026, 7, 5), meeting_type: "sacrament_meeting",
           exceptions: [{ date: Date.new(2026, 7, 5), meeting_type: "testimony_meeting" }], dry_run: true)
    described_class.call(user: user, from: from, to: to, meeting_type: meeting_type, exceptions: exceptions,
                         dry_run: dry_run, via: "mcp", client: "app-uid")
  end

  before { unit.meetings.create!(date: Date.new(2026, 6, 14), meeting_type: :ward_conference) }

  it "previews a meeting on every Sunday with none, with its type, and lists those skipped, saving nothing" do
    result = nil
    expect { result = plan }.not_to change(Meeting, :count)

    expect(result.body).to eq(
      dry_run: true,
      meetings: [
        { date: "2026-06-07", meeting_type: "sacrament_meeting" },
        { date: "2026-06-21", meeting_type: "sacrament_meeting" },
        { date: "2026-06-28", meeting_type: "sacrament_meeting" },
        { date: "2026-07-05", meeting_type: "testimony_meeting" },
      ],
      skipped: [{ date: "2026-06-14", meeting_type: "ward_conference" }]
    )
  end

  it "creates the meetings with no scheduler, and logs each one" do
    allow(Rails.logger).to receive(:info)

    expect { plan(dry_run: false) }.to change(unit.meetings, :count).by(4)

    created = unit.meetings.where(date: Date.new(2026, 6, 7)..)
    expect(created.where(scheduler_id: nil).count).to eq(5)
    expect(unit.meetings.find_by(date: Date.new(2026, 7, 5))).to be_testimony_meeting
    expect(Rails.logger).to have_received(:info).with(/\[write\] via=mcp client=app-uid .* action=create meeting_id=/)
                                                .exactly(4).times
  end

  it "changes nothing when the same plan is saved again" do
    plan(dry_run: false)

    result = nil
    expect { result = plan(dry_run: false) }.not_to change(Meeting, :count)
    expect(result.body[:meetings]).to be_empty
    expect(result.body[:skipped].size).to eq(5)
  end

  it "saves nothing when another request takes a date first" do
    allow_any_instance_of(::Meeting).to receive(:save!).and_raise(::ActiveRecord::RecordNotUnique) # rubocop:disable RSpec/AnyInstance

    result = nil
    expect { result = plan(dry_run: false) }.not_to change(Meeting, :count)
    expect(result.code).to eq(:conflict)
    expect(result.error).to start_with("Another change created a meeting on one of these dates")
  end

  [
    [{ from: Date.new(2026, 6, 2) }, "from must be today or later. Enter past meetings with import_meetings."],
    [{ to: Date.new(2026, 6, 2) }, "to must not be before from."],
    [{ to: Date.new(2026, 6, 6), exceptions: [] }, "The range has no Sunday."],
    [{ to: Date.new(2026, 12, 31), exceptions: [] },
     "The range has 30 Sundays, and one plan takes at most 26. Split it into shorter ranges."],
    [{ meeting_type: "fireside" }, /\Ameeting_type must be one of sacrament_meeting, testimony_meeting/],
    [{ exceptions: [{ date: Date.new(2026, 7, 4), meeting_type: "testimony_meeting" }] }, "2026-07-04 is not a Sunday."],
    [{ exceptions: [{ date: Date.new(2026, 7, 12), meeting_type: "testimony_meeting" }] },
     "2026-07-12 is outside the range 2026-06-03 to 2026-07-05."],
    [{ exceptions: [{ date: Date.new(2026, 7, 5), meeting_type: nil }] }, /\Ameeting_type must be one of/],
    [{ exceptions: [{ date: Date.new(2026, 7, 5), meeting_type: "testimony_meeting" }] * 2 },
     "2026-07-05 is given more than once in exceptions."],
  ].each do |arguments, message|
    it "refuses #{arguments}" do
      result = nil
      expect { result = plan(dry_run: false, **arguments) }.not_to change(Meeting, :count)
      expect(result.error).to match(message)
    end
  end
end
