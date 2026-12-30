# Display helpers for the Madmin admin area's field partials and views.
module MadminDisplayHelper
  EMPTY_VALUE = "—".freeze

  # Shown in place of a value that renders nothing, so an empty row still reads as empty.
  def madmin_empty_value
    tag.span(EMPTY_VALUE, class: "empty-value", title: "Empty")
  end

  # Yes or No for a boolean field. A nil value counts as empty, unless its column can't be null.
  def madmin_boolean(field, record)
    value = field.value(record)
    return madmin_empty_value if value.nil? && madmin_column_nullable?(field)

    value ? "Yes" : "No"
  end

  private

  def madmin_column_nullable?(field)
    column = field.model.columns_hash[field.attribute_name.to_s]
    column.nil? || column.null
  end
end
