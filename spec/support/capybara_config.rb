require "capybara/cuprite"

# How long a browser check waits before it fails. Capybara's default of 2 seconds is too short for the specs that load
# several pages or frames when the machine is busy. A check that passes doesn't wait any longer for this.
Capybara.default_max_wait_time = 5

# Cuprite drives Chrome over the DevTools protocol, without a WebDriver server. Each example gets a fresh browser
# context, so cookies and storage never carry over from the one before.
CUPRITE_OPTIONS = {
  window_size: [1536, 1152],
  # Chrome's sandbox can't start inside some CI containers.
  browser_options: { "no-sandbox": nil },
  # How long Chrome may take to start, and how long one DevTools command may take, on a busy machine.
  process_timeout: 20,
  timeout: 15,
}.freeze

# chrome_headless is the default driver for system tests.
Capybara.register_driver(:chrome_headless) do |app|
  Capybara::Cuprite::Driver.new(app, **CUPRITE_OPTIONS)
end

# chrome_visible shows the browser, for debugging: change the driver passed to `driven_by` in
# spec/support/basic_configure.rb from :chrome_headless to :chrome_visible. SLOWMO=0.5 pauses half a second between
# steps.
Capybara.register_driver(:chrome_visible) do |app|
  Capybara::Cuprite::Driver.new(app, **CUPRITE_OPTIONS, headless: false, slowmo: ENV.fetch("SLOWMO", 0).to_f)
end
