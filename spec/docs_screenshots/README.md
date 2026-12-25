# Help site screenshots

The specs here take the screenshots on the help site (`docs/`) and save them in `docs/assets/images/<section>/`, with
each one's size on the page in `docs/_data/screenshots.yml`. They're kept out of the normal test run. Images are saved as
lossless WebP, which needs `cwebp` (`brew install webp`).

```sh
bin/rake docs:screenshots                            # every section
bin/rake docs:screenshots SECTION=planning_meetings  # one section, spec/docs_screenshots/planning_meetings_spec.rb
```

When a pull request changes a screen the help site shows, retake that section's screenshots and commit the new images
with it. Look at each image before committing.

- **Data:** `support/demo_ward.rb` builds a made-up ward, Maple Grove Ward, for every example. Nothing in it comes from a
  real ward. Add what a new screenshot needs there, so every section shows the same ward.
- **Time:** each spec freezes Rails, and the browser's clock with it, on `DemoWard::TODAY`, so dates, "last spoke" notes
  and the Today line come out the same on every run. Anything the demo ward creates is dated before the bishop last
  looked, so nothing flashes as new.
- **Taking a shot:** `support/screenshot_helpers.rb`. Call `desktop`, `tablet` or `phone` before visiting the page, then
  `shot(section, name, from:, to:)` with the elements whose top and bottom bound the picture. It's taken at twice the
  size, for sharp text on high-resolution screens.
- **Showing it:** `{% include screenshot.html src="<section>/<name>.webp" alt="..." %}` in the page, with alt text that
  says what the picture shows. Add `phone=true` for a phone's screen.
