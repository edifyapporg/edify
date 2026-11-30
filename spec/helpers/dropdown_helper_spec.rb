require "rails_helper"

RSpec.describe DropdownHelper, type: :helper do
  describe "#filter_members_age_dropdown" do
    subject(:dropdown) { helper.filter_members_age_dropdown(params) }

    let(:params) { ActionController::Parameters.new(controller: "members", action: "index").permit! }
    let(:youth_threshold) { Member.earliest_child_birth_year.to_s }
    let(:adult_threshold) { Member.earliest_youth_birth_year.to_s }

    it "offers each group a speaker can belong to" do
      expect(dropdown).to include("All", "Adults", "Youth", "Children")
    end

    it "bounds youth below so children are a group of their own" do
      expect(dropdown).to include("q%5Bbirth_year_gteq%5D=#{adult_threshold}")
      expect(dropdown).to include("q%5Bbirth_year_lt%5D=#{youth_threshold}")
    end

    context "when the children filter is active" do
      let(:params) do
        ActionController::Parameters.new(controller: "members", action: "index",
                                         q: { birth_year_gteq: youth_threshold }).permit!
      end

      it "names the active filter" do
        expect(dropdown).to include("Children")
        expect(dropdown).to match(/dropdown-item[^>]*active/)
      end
    end
  end

  # Ransack drops a sort it can't apply without raising, so a broken option would just fall back to the default order.
  # ransack! raises on such a sort instead, which lets these specs check every option a dropdown links to.
  shared_examples "a sort dropdown whose options all apply" do |expected_option_count|
    let(:sort_params) do
      Nokogiri::HTML.fragment(dropdown).css("a.dropdown-item").to_h do |link|
        query = Rack::Utils.parse_nested_query(URI.parse(link["href"]).query)
        [link.text, query.fetch("q").slice("s")]
      end
    end

    it "offers sort options" do
      expect(sort_params.size).to eq(expected_option_count)
    end

    it "applies every sort each option asks for" do
      sort_params.each do |option, query|
        expect { base_relation.ransack!(query) }.not_to raise_error, "the #{option} option links to a sort Ransack drops"
      end
    end
  end

  # The title and the active option name the sort the list is actually in, skipping any sort Ransack drops.
  shared_examples "a sort dropdown titled by the applied sort" do |requested_sort, title:, active:|
    let(:sort) { requested_sort }
    let(:html) { Nokogiri::HTML.fragment(dropdown) }

    it "is titled #{title.inspect} when sorted by #{requested_sort.inspect}" do
      expect(html.at_css("button.dropdown-toggle").text.squish).to eq(title)
      expect(html.css("a.dropdown-item.active").map(&:text)).to eq(Array(active))
    end
  end

  describe "#sort_members_dropdown" do
    subject(:dropdown) { helper.sort_members_dropdown(params, base_relation.ransack(s: sort)) }

    let(:params) { ActionController::Parameters.new(controller: "members", action: "index").permit! }
    let(:base_relation) { Member.with_last_talk_date }
    let(:sort) { "name asc" }

    it_behaves_like "a sort dropdown whose options all apply", 3

    it_behaves_like "a sort dropdown titled by the applied sort", "birth_year desc", title: "By age", active: "Age"
    it_behaves_like "a sort dropdown titled by the applied sort", Member::LAST_TALK_SORTS,
                    title: "By last talk", active: "Last talk"
    it_behaves_like "a sort dropdown titled by the applied sort", "unknown asc", title: "By custom sort", active: nil
    it_behaves_like "a sort dropdown titled by the applied sort", ["unknown asc", "birth_year desc"],
                    title: "By age", active: "Age"
  end

  describe "#sort_talks_dropdown" do
    subject(:dropdown) { helper.sort_talks_dropdown(base_relation.ransack(s: sort)) }

    let(:base_relation) { Talk.all }
    let(:sort) { nil }

    before { helper.request.path_parameters = { controller: "talks", action: "index" } }

    it_behaves_like "a sort dropdown whose options all apply", 2

    it_behaves_like "a sort dropdown titled by the applied sort", nil, title: "By date", active: "Date"
    it_behaves_like "a sort dropdown titled by the applied sort", "speaker_name asc", title: "By name", active: "Name"
    # meeting_date is not a column; the sort_by_meeting_date_* scopes apply it.
    it_behaves_like "a sort dropdown titled by the applied sort", "meeting_date asc", title: "By date", active: "Date"
    # With every requested sort dropped, the talks are left in the controller's default order, newest meeting first.
    it_behaves_like "a sort dropdown titled by the applied sort", "unknown asc", title: "By date", active: "Date"
  end
end
