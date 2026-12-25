require "rails_helper"

RSpec.describe FailedAccessRequest do
  let(:user) { users(:new_unit) }

  it "needs one of the known reasons" do
    expect(described_class.new(user: user, reason: "ward_not_found")).to be_valid
    expect(described_class.new(user: user, reason: "other")).not_to be_valid
  end

  it "goes when its user is deleted" do
    described_class.create!(user: user, reason: :ward_not_found)
    expect { user.destroy! }.to change(described_class, :count).by(-1)
  end
end
