require "rails_helper"

RSpec.describe Members::NameMatcher do
  let(:unit) { Unit.create!(name: "Matcher Ward") }

  def members(*names)
    names.map.with_index { |name, index| unit.members.create!(name: name, gender: :female, birth_year: 1950 + index) }
  end

  def matched(typed, *names)
    described_class.new(members(*names)).match(typed)&.name
  end

  ["Smith, Jane Ann", "smith, jane ann", "Jane Smith", "Jane Ann Smith", "Sister Jane Smith", "Sis. Jane A. Smith",
   "J. A. Smith"].each do |typed|
    it "takes #{typed.inspect} to mean Smith, Jane Ann" do
      expect(matched(typed, "Smith, Jane Ann", "Jones, Jane", "Smith, Robert")).to eq("Smith, Jane Ann")
    end
  end

  # A last name alone, a nickname, a different middle initial, and a name inside another.
  ["Smith", "Sister Smith", "Jenny Smith", "Jane B. Smith", "Ann Smit", "", nil].each do |typed|
    it "doesn't guess who #{typed.inspect} is" do
      expect(matched(typed, "Smith, Jane Ann")).to be_nil
    end
  end

  ["Jane Bishop", "Bishop, Jane", "Sister Jane Bishop", "Sister Bishop, Jane", "Bishop Jane Bishop"].each do |typed|
    it "takes the title in #{typed.inspect} that is a last name to be one" do
      expect(matched(typed, "Bishop, Jane", "Smith, Jane")).to eq("Bishop, Jane")
    end
  end

  it "doesn't take a title for a last name" do
    expect(matched("Bishop Jane Smith", "Bishop, Jane", "Smith, Jane")).to eq("Smith, Jane")
  end

  it "doesn't match a title and a last name alone" do
    expect(matched("Sister Bishop", "Bishop, Jane")).to be_nil
  end

  it "ignores accents and matches either part of a hyphenated name" do
    expect(matched("Jose Nunez", "Núñez, José")).to eq("Núñez, José")
    expect(matched("Kim Dyches", "Bentley-Dyches, Kim")).to eq("Bentley-Dyches, Kim")
  end

  it "takes a name that fits several members to mean the one it gives in full" do
    expect(matched("Jane Smith", "Smith, Jane", "Smith, Jane Ann")).to eq("Smith, Jane")
  end

  it "doesn't choose between members it fits equally well" do
    expect(matched("Jane Smith", "Smith, Jane Ann", "Smith, Jane Beth")).to be_nil
    expect(matched("Robin Lee", "Lee, Robin", "Robin, Lee")).to be_nil
  end
end
