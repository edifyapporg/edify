require "rails_helper"

RSpec.describe ::Song do
  describe "PROGRAM_ORDER" do
    it "places every song type exactly once" do
      expect(described_class::PROGRAM_ORDER).to match_array(described_class.song_types.keys)
    end
  end

  describe ".in_program_order" do
    let(:meeting) { meetings(:meeting_1) }

    it "puts the prelude first and the postlude last, and keeps songs of one type in the order they were added" do
      songs = %w[postlude closing_hymn musical_number prelude opening_hymn sacrament_hymn prelude].map do |song_type|
        meeting.songs.create!(song_type: song_type, title: "#{song_type} #{meeting.songs.count}")
      end
      first_prelude, second_prelude = songs.select(&:prelude?)

      sorted = described_class.in_program_order(songs.shuffle)

      expect(sorted.map(&:song_type)).to eq(%w[prelude prelude opening_hymn sacrament_hymn musical_number
                                               closing_hymn postlude])
      expect(sorted.first(2)).to eq([first_prelude, second_prelude])
    end

    it "puts unsaved songs last within their type" do
      saved = meeting.songs.create!(song_type: :prelude, title: "Saved")
      unsaved = meeting.songs.build(song_type: :prelude, title: "Unsaved")

      expect(described_class.in_program_order([unsaved, saved])).to eq([saved, unsaved])
    end
  end
end
