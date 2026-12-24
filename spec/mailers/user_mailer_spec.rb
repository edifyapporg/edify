require "rails_helper"

RSpec.describe UserMailer do
  let(:unit) { units(:sunny_hills) }
  let(:requester) { users(:unassigned) }

  {
    access_request_approved_notification: AccessRequestApprovedNotification,
    access_request_rejected_notification: AccessRequestRejectedNotification,
  }.each do |method, notifier|
    describe "##{method}" do
      subject(:mail) { described_class.with(notification: notification, recipient: requester).public_send(method) }

      let(:notification) do
        notifier.with(unit: unit).deliver(requester)
        Noticed::Notification.last
      end

      it "goes to the requester, naming the ward and linking to Edify" do
        expect(mail.to).to eq([requester.email])
        expect(mail.subject).to include(unit.name)
        expect(mail.text_part.body.to_s).to include(unit.name, notification.url)
      end
    end
  end
end
