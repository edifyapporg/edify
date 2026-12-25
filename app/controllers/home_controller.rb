class HomeController < ApplicationController
  def index
    @setup_checklist = ::Units::SetupChecklist.new(unit: current_unit) if current_user&.access_to_lcr?
  end

  def terms
  end

  def privacy
  end
end
