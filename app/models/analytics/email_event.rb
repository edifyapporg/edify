module Analytics
  class EmailEvent < ApplicationRecord
    # An SMTP code such as 550, or an enhanced one such as 5.1.1.
    STATUS_CODE = /\A(?:\d{3}|\d\.\d{1,3}\.\d{1,3})\z/

    validates :email, :event, :timestamp, presence: true

    def timestamp=(timestamp)
      if timestamp.is_a?(Numeric)
        super(Time.zone.at(timestamp))
      elsif timestamp.respond_to?(:numeric?) && timestamp.numeric?
        super(Time.zone.at(timestamp.to_i))
      else
        super
      end
    end

    # The mail server's status, if it is only a code. Unlike status, it is safe to show outside the admin dashboard.
    # @return [String, nil]
    def status_code
      status&.slice(STATUS_CODE)
    end

    # The provider's short code for what went wrong, for providers known to give one. Unlike reason, which can be the
    # mail server's whole reply and quote the recipient, it is safe to show outside the admin dashboard.
    # @return [String, nil]
    def reason_code
      nil
    end
  end
end
