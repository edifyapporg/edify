# Reminds a new ward's bishopric to import its members. SetupReminderJob sends it once per ward, and finds the ones
# already sent by their record, the ward.
class SetupReminderNotification < ApplicationNotification
  deliver_by_email method: :setup_reminder_notification

  required_param :unit

  notification_methods do
    def message
      t(".message", unit_name: params[:unit].name)
    end

    def subject
      t(".subject", unit_name: params[:unit].name)
    end

    def url
      new_import_job_url
    end
  end
end
