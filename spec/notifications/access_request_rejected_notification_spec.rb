require "rails_helper"

RSpec.describe AccessRequestRejectedNotification do
  let(:unit) { units(:sunny_hills) }
  let(:requester) { users(:unassigned) }

  it "creates an event and a notification for the requester" do
    expect do
      described_class.with(unit: unit).deliver(requester)
    end.to change(Noticed::Event, :count).by(1)
                                         .and change(Noticed::Notification, :count).by(1)
    expect(Noticed::Notification.last.recipient).to eq(requester)
  end

  describe "notification methods" do
    before { described_class.with(unit: unit).deliver(requester) }

    let(:notification) { Noticed::Notification.last }

    it "names the ward in the message and subject" do
      expect(notification.message).to include(unit.name)
      expect(notification.subject).to include(unit.name)
    end

    it "links to the home page" do
      expect(URI(notification.url).path).to eq("/")
    end
  end
end
