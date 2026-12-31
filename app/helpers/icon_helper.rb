module IconHelper
  # Screen readers skip the icon, so an icon on its own needs a title or label on the link or button around it.
  #
  # @param name [String] an icon's name from https://icons.getbootstrap.com, such as "check-circle"
  # @param classes [String, nil] more classes for the icon
  # @param text [String, nil] text to put after the icon, with a space between them
  # @param attributes [Hash] other HTML attributes for the icon
  # @return [ActiveSupport::SafeBuffer]
  def bootstrap_icon(name, classes = nil, text: nil, **attributes)
    icon = tag.i(class: ["bi bi-#{name}", classes], aria: { hidden: true }, **attributes)
    text.present? ? safe_join([icon, text], " ") : icon
  end
end
