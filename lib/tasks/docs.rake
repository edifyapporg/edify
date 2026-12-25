namespace :docs do
  desc "Retake the help site's screenshots in docs/assets/images. SECTION=planning_meetings retakes one section."
  task :screenshots do # rubocop:disable Rails/RakeEnvironment -- runs rspec in its own process, which loads the app itself
    path = ENV["SECTION"] ? "spec/docs_screenshots/#{ENV.fetch('SECTION')}_spec.rb" : "spec/docs_screenshots"
    sh({ "DOCS_SCREENSHOTS" => "1" }, "bin/rspec", path)
  end
end
