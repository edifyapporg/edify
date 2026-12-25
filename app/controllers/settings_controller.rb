class SettingsController < ApplicationController
  before_action :authenticate_user!
  before_action :authorize_action
  after_action :verify_authorized

  # GET /settings/preferences
  def preferences
  end

  # GET /settings/avatar
  def avatar
  end

  # GET /settings/password
  def password
  end

  # PUT /settings/update
  def update
    message = current_user.update(settings_update_params) ? nil : current_user.errors.full_messages.join("; ")

    redirect_to request.referrer, notice: message, status: :see_other
  end

  # PUT /settings/cancel_email_change
  #
  # Drops a new email address that hasn't been confirmed, so its confirmation link stops working.
  def cancel_email_change
    current_user.update!(unconfirmed_email: nil, confirmation_token: nil) if current_user.pending_reconfirmation?

    redirect_to settings_password_path, notice: t("controllers.settings_controller.email_change_cancelled"),
                                        status: :see_other
  end

  # DELETE /settings/remove_avatar
  def remove_avatar
    current_user.avatar.purge if current_user.avatar.attached?

    redirect_to settings_avatar_path
  end

  private

  def authorize_action
    authorize self, policy_class: ::SettingsPolicy
  end

  def settings_update_params
    params
      .expect(
        user: [:avatar,
               :name,
               :notification_preference_email]
      )
  end
end
