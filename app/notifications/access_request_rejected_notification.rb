# Tells the person who asked to join a ward that the bishopric turned the request down, and that the person can ask
# again or set up a ward. The bishopric's own notice of the same rejection is UnitAccessRejectionNotification.
class AccessRequestRejectedNotification < ApplicationNotification
  deliver_by_email method: :access_request_rejected_notification

  required_param :unit

  notification_methods do
    def message
      t(".message", unit_name: params[:unit].name)
    end

    def subject
      t(".subject", unit_name: params[:unit].name)
    end

    def url
      root_url
    end
  end
end
