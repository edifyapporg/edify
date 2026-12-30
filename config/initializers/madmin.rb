# Load Edify's additions to Madmin's stylesheet, after Madmin's own, on the admin area's pages only.
Rails.application.config.to_prepare do
  Madmin.stylesheets |= ["madmin_overrides"]
end
