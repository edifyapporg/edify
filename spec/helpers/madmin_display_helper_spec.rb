require "rails_helper"

RSpec.describe MadminDisplayHelper do
  def boolean_field(attribute_name)
    Madmin::Fields::Boolean.new(attribute_name: attribute_name, model: User, resource: UserResource, options: {})
  end

  describe "#madmin_boolean" do
    it "shows Yes for true and No for false" do
      expect(helper.madmin_boolean(boolean_field(:admin), User.new(admin: true))).to eq("Yes")
      expect(helper.madmin_boolean(boolean_field(:admin), User.new(admin: false))).to eq("No")
    end

    it "shows a dash for nil when the column can be null" do
      expect(helper.madmin_boolean(boolean_field(:admin), User.new(admin: nil)))
        .to have_css("span.empty-value", text: "—")
    end

    it "shows No for nil when the column can't be null" do
      expect(helper.madmin_boolean(boolean_field(:hide_moved_members), User.new(hide_moved_members: nil))).to eq("No")
    end
  end
end
