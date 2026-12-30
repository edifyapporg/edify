require "rails_helper"

# Madmin's show pages: a label beside each value, a dash for an empty value, Yes or No for a boolean, and real buttons.
RSpec.describe "Madmin show pages" do
  before { login_as users(:admin), scope: :user }

  def row_value(label)
    row = response.parsed_body.css("table tbody tr").find { it.at_css("th.label")&.text&.squish == label }
    raise "No #{label} row" unless row

    row.at_css("td").text.squish
  end

  def header_button(text)
    response.parsed_body.css("header.header .actions").css("a, button").find { it.text.squish == text }
  end

  describe "a user" do
    let(:user) { users(:sunny_clerk) }

    it "shows each label beside its value in a table" do
      get madmin_user_path(user)

      expect(response).to have_http_status(:ok)
      expect(row_value("Email")).to eq(user.email)
    end

    it "shows booleans as Yes or No" do
      user.update!(admin: false, notification_preference_email: true)

      get madmin_user_path(user)

      expect(row_value("Admin")).to eq("No")
      expect(row_value("Notification preference email")).to eq("Yes")
    end

    it "shows a dash for an empty value and for a boolean that was never set" do
      user.update!(reset_password_sent_at: nil, admin: nil)

      get madmin_user_path(user)

      expect(row_value("Reset password sent at")).to eq("—")
      expect(row_value("Admin")).to eq("—")
    end

    it "offers Impersonate, Edit and Delete as buttons, and asks before deleting" do
      get madmin_user_path(user)

      impersonate = header_button("Impersonate")
      expect(impersonate[:class]).to include("btn", "btn-secondary")
      expect(impersonate.ancestors("form").first[:action]).to eq(impersonate_start_path(user))
      expect(header_button("Edit")[:class]).to include("btn", "btn-secondary")

      delete = header_button("Delete")
      expect(delete[:class]).to include("btn", "btn-danger")
      expect(delete["data-turbo-confirm"]).to be_present
    end
  end

  it "shows a unit's values with Edit and Delete buttons and no Impersonate" do
    get madmin_unit_path(units(:sunny_hills))

    expect(row_value("Name")).to eq(units(:sunny_hills).name)
    expect(header_button("Edit")[:class]).to include("btn")
    expect(header_button("Delete")[:class]).to include("btn-danger")
    expect(header_button("Impersonate")).to be_nil
  end

  it "shows a dash for an import job's empty values" do
    get madmin_import_job_path(import_jobs(:import_job_7))

    expect(row_value("Status text")).to eq("—")
    expect(row_value("Owner")).to eq("—")
    expect(row_value("Row count")).to eq("10")
  end

  it "loads Edify's additions to Madmin's stylesheet after Madmin's own" do
    get madmin_unit_path(units(:sunny_hills))

    hrefs = response.parsed_body.css("link[rel=stylesheet]").pluck("href")
    expect(hrefs.index { it.include?("madmin_overrides") }).to be > hrefs.index { it.include?("madmin/application") }
  end
end
