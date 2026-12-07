require "rails_helper"

# How config/initializers/ransack.rb sets Ransack up for this app.
RSpec.describe ::Ransack do
  let(:unit) { units(:sunny_hills) }

  def order_sql(sort)
    unit.members.ransack(s: sort).result.to_sql[/ORDER BY .*/]
  end

  it "sorts blanks first when ascending and last when descending" do
    expect(order_sql("birth_year asc")).to eq('ORDER BY "members"."birth_year" ASC NULLS FIRST')
    expect(order_sql("birth_year desc")).to eq('ORDER BY "members"."birth_year" DESC NULLS LAST')
  end

  it "rejects a malformed search" do
    expect { unit.members.ransack(s: { "0" => "name" }).result }.to raise_error(::Ransack::InvalidSearchError)
  end
end
