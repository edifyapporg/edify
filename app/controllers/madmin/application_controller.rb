module Madmin
  class ApplicationController < Madmin::BaseController
    helper MadminDisplayHelper

    before_action :authenticate_user!
    before_action :authenticate_admin_user
    before_action :set_paper_trail_whodunnit

    def authenticate_admin_user
      redirect_to "/", alert: I18n.t("controllers.madmin.application_controller.not_authorized") unless
        user_signed_in? && current_user.admin?
    end

    private

    # What the change history records about a change made here. The user is current_user, PaperTrail's default.
    def info_for_paper_trail
      { via: "web" }
    end
  end
end
