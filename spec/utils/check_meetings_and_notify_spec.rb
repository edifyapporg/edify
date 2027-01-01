require "rails_helper"

describe CheckMeetingsAndNotify do
  subject { described_class.new(unit) }

  let(:unit) { units(:sunny_hills) }

  before do
    travel_to(test_date)
  end

  context "when there are unscheduled meetings in the relevant timeframe" do
    let(:test_date) { "2022-04-30" }

    it "sends notifications of missing dates to each meeting scheduler" do
      expect do
        subject.perform!
      end.to change(Noticed::Notification, :count).by_at_least(unit.users.meeting_schedulers.count)

      event = Noticed::Event.where(type: "MissingMeetingsNotification").last
      expect(event).to be_present
      expect(event.params[:dates]).to include(Date.new(2022, 5, 8), Date.new(2022, 5, 22))
    end
  end

  context "when there are no unscheduled meetings in the relevant timeframe" do
    let(:test_date) { "2022-04-01" }

    it "does not send missing meeting notifications" do
      expect do
        subject.perform!
      end.not_to(change { Noticed::Event.where(type: "MissingMeetingsNotification").count })
    end
  end

  context "when the ward may not be planning in Edify" do
    let(:unit) { Unit.create!(name: "Fountain Valley Ward") }
    let(:scheduler) { users(:new_unit) }

    before { scheduler.update!(unit: unit, role: :bishopric) }

    # A Wednesday looks only at the coming Sunday, and a Saturday looks four Sundays ahead.
    { "a Wednesday" => "2022-06-15", "a Saturday" => "2022-06-18" }.each do |day, date|
      context "when it is #{day}" do
        let(:test_date) { date }

        def missing_meetings_recipients
          subject.perform!
          Noticed::Event.where(type: "MissingMeetingsNotification").flat_map { it.notifications.map(&:recipient) }
        end

        it "does not remind a ward that has never had a meeting" do
          expect(missing_meetings_recipients).to be_empty
        end

        it "does not remind a ward whose last meeting was more than four weeks ago" do
          unit.meetings.create!(date: Date.current - 29.days, meeting_type: :sacrament_meeting)
          expect(missing_meetings_recipients).to be_empty
        end

        it "reminds a ward whose last meeting was four weeks ago" do
          unit.meetings.create!(date: Date.current - 28.days, meeting_type: :sacrament_meeting)
          expect(missing_meetings_recipients).to eq([scheduler])
        end

        it "reminds a ward whose only meeting is still to come" do
          unit.meetings.create!(date: Date.current + 60.days, meeting_type: :sacrament_meeting)
          expect(missing_meetings_recipients).to eq([scheduler])
        end
      end
    end
  end

  context "when there are incomplete meetings in the relevant timeframe" do
    let(:test_date) { "2022-04-30" }
    let(:incomplete_meeting) { unit.meetings.find_by(date: "2022-05-15") }

    context "when the meeting has no scheduler" do
      it "sends an incomplete meeting notification to each meeting scheduler" do
        expect do
          subject.perform!
        end.to change { Noticed::Event.where(type: "IncompleteMeetingNotification").count }.by(1)

        event = Noticed::Event.where(type: "IncompleteMeetingNotification").last
        scheduler_ids = unit.users.meeting_schedulers.pluck(:id)
        recipient_ids = event.notifications.pluck(:recipient_id)
        expect(recipient_ids).to match_array(scheduler_ids)
      end
    end

    context "when the meeting has a scheduler" do
      let(:scheduler) { unit.users.first }

      before { incomplete_meeting.update(scheduler: scheduler) }

      it "sends an incomplete meeting notification to the scheduler" do
        subject.perform!

        event = Noticed::Event.where(type: "IncompleteMeetingNotification").last
        expect(event.notifications.pluck(:recipient_id)).to eq([scheduler.id])
      end
    end

    context "when the meeting has two speakers" do
      before do
        incomplete_meeting.talks.create!(speaker_name: "Speaker, First", position: 1)
        incomplete_meeting.talks.create!(speaker_name: "Speaker, Second", position: 2)
      end

      it "does not send an incomplete meeting notification" do
        expect do
          subject.perform!
        end.not_to(change { Noticed::Event.where(type: "IncompleteMeetingNotification").count })
      end
    end
  end

  context "when there are no incomplete meetings in the relevant timeframe" do
    let(:test_date) { "2022-04-01" }

    before do
      conference = unit.meetings.find_by(date: "2022-04-17")
      conference.update(meeting_type: :stake_conference)
      conference.talks.destroy_all
      conference.talks.create!(speaker_name: "Speaker, First")
      unit.meetings.find_by(date: "2022-04-24").update(meeting_type: :testimony_meeting)
    end

    it "does not send an incomplete meeting notification" do
      expect do
        subject.perform!
      end.not_to(change { Noticed::Event.where(type: "IncompleteMeetingNotification").count })
    end
  end
end
