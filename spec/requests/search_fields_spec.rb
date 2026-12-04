require "rails_helper"

# Ransack ignores a search condition it can't apply, so a broken search field would just stop filtering the list.
# These specs read each search field's name from the rendered page and check that ransack! accepts it, which raises
# on any condition Ransack would drop.
RSpec.describe "Search fields" do
  before { login_as users(:sunny_bishopric), scope: :user }

  shared_examples "a page whose search fields all apply" do |path_helper, model|
    it "applies every search field" do
      get public_send(path_helper)

      conditions = response.parsed_body.css("input[type=search][name^='q[']").map do |field|
        field["name"][/\Aq\[(.+)\]\z/, 1]
      end

      expect(conditions).not_to be_empty
      conditions.each do |condition|
        expect { model.ransack!(condition => "x") }
          .not_to raise_error, "the #{condition} search field uses a condition Ransack drops"
      end
    end
  end

  describe "the members page" do
    it_behaves_like "a page whose search fields all apply", :members_path, Member
  end

  describe "the talks page" do
    it_behaves_like "a page whose search fields all apply", :talks_path, Talk
  end
end
