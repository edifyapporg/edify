module MembersHelper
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
