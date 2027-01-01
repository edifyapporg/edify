module MembersHelper
  # Hidden fields that carry the active sort and filters along with a search, since submitting a search form replaces
  # the whole query string.
  # @param query [Hash, nil] the page's q parameters
  # @param except [Symbol] the field the form itself asks for
  # @return [ActiveSupport::SafeBuffer, nil]
  def active_filter_fields(query, except:)
    return unless query.is_a?(Hash)

    fields = query.with_indifferent_access.except(except).compact_blank.flat_map do |name, value|
      field_name = value.is_a?(Array) ? "q[#{name}][]" : "q[#{name}]"
      Array.wrap(value).grep(String).map { |item| hidden_field_tag(field_name, item, id: nil) }
    end
    safe_join(fields)
  end

  def button_to_pause(member, period)
    number, unit = period.split
    paused_until = number.to_i.send(unit).from_now.to_date

    button_to period, member_path(member),
              method: :patch,
              params: { member: { paused_until: paused_until, paused_on: Date.current, paused_by: current_user.id } },
              class: "btn btn-outline-primary",
              form: { class: "d-grid d-md-inline" }
  end
end
