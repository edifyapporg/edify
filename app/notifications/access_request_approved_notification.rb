# Tells the person who asked to join a ward that the bishopric approved the request. The bishopric's own notice of
# the same approval is UnitAccessApprovalNotification.
class AccessRequestApprovedNotification < ApplicationNotification
  deliver_by_email method: :access_request_approved_notification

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
