require "rails_helper"

RSpec.describe RefreshesMeetingPages do
  let(:unit) { units(:sunny_hills) }
  let(:other_unit) { units(:pleasant_forest) }
  let(:meeting) { unit.meetings.create!(date: Date.new(2027, 1, 31), meeting_type: :sacrament_meeting) }

  def stream_name(for_unit = unit)
    ::Turbo::StreamsChannel.send(:stream_name_from, described_class.stream_for(for_unit))
  end

  # Tests don't debounce refreshes, so a change to several records enqueues one for each.
  def refresh_for(for_unit = unit)
    have_enqueued_job(::Turbo::Streams::BroadcastStreamJob)
      .with(stream_name(for_unit), content: a_string_including('action="refresh"')).at_least(:once)
  end

  describe ".stream_for" do
    it "is the unit's meetings stream" do
      expect(described_class.stream_for(unit)).to eq([unit, :meetings])
    end
  end

  describe "a meeting" do
    it "refreshes the unit's pages when created" do
      expect { meeting }.to refresh_for
    end

    it "refreshes them when changed" do
      meeting
      expect { meeting.update!(presider_name: "Bishop Example") }.to refresh_for
    end

    it "refreshes them when deleted, with its songs" do
      meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2")
      expect { meeting.destroy! }.to refresh_for
    end

    it "refreshes only its own unit's pages" do
      expect { meeting }.not_to refresh_for(other_unit)
    end
  end

  describe "a talk" do
    let!(:talk) { meeting.talks.create!(speaker_name: "Smith, Jane") }

    it "refreshes the unit's pages when added, changed, moved or removed" do
      second = nil
      expect { second = meeting.talks.create!(speaker_name: "Jones, Sam") }.to refresh_for
      expect { talk.update!(topic: "Faith") }.to refresh_for
      expect { second.insert_at(1) }.to refresh_for
      expect { talk.destroy! }.to refresh_for
    end
  end

  describe "a talk saved more than once in a transaction" do
    # Loaded afresh, as a request does, so its meeting carries no changes from being created here.
    let(:talk) { ::Talk.find(meeting.talks.create!(speaker_name: "Smith, Jane").id) }

    before { talk }

    def one_refresh
      have_enqueued_job(::Turbo::Streams::BroadcastStreamJob).once
    end

    # Moving a talk to another meeting saves it twice, and the second save may find it already in its place.
    it "sends one refresh when the last save changes nothing" do
      expect do
        ::Talk.transaction do
          talk.update!(topic: "Faith")
          talk.save!
        end
      end.to one_refresh
    end

    it "sends one refresh when each save changes something, and another for the next transaction" do
      expect do
        ::Talk.transaction do
          talk.update!(topic: "Faith")
          talk.update!(topic: "Hope")
        end
      end.to one_refresh
      expect { talk.update!(topic: "Charity") }.to one_refresh
    end

    it "still sends one when an earlier save was rolled back" do
      expect do
        ::Talk.transaction do
          ::Talk.transaction(requires_new: true) do
            talk.update!(topic: "Faith")
            raise ::ActiveRecord::Rollback
          end
          talk.update!(topic: "Hope")
        end
      end.to one_refresh
    end

    it "sends none when no save changes anything" do
      expect { talk.save! }.not_to have_enqueued_job(::Turbo::Streams::BroadcastStreamJob)
    end
  end

  describe "a song" do
    it "refreshes the unit's pages when added, changed or removed" do
      song = nil
      expect { song = meeting.songs.create!(song_type: :opening_hymn, title: "The Spirit of God #2") }.to refresh_for
      expect { song.update!(title: "Now Let Us Rejoice #3") }.to refresh_for
      expect { song.destroy! }.to refresh_for
    end
  end

  it "broadcasts nothing for a change that is rolled back" do
    meeting
    expect do
      ::ActiveRecord::Base.transaction do
        meeting.talks.create!(speaker_name: "Smith, Jane")
        raise ::ActiveRecord::Rollback
      end
    end.not_to have_enqueued_job(::Turbo::Streams::BroadcastStreamJob)
  end
end
