::Ransack.configure do |config|
  # Blanks sort first when ascending and last when descending.
  config.fields_sort_option = :nulls_first
end
