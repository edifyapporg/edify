require "fileutils"
require "open3"
require "tmpdir"
require "yaml"

# Saves cropped screenshots for the help site, in docs/assets/images/<section>/. Each shot is captured at twice the CSS
# size, so text stays sharp on high-resolution screens. See spec/docs_screenshots/README.md.
module ScreenshotHelpers
  IMAGES = Rails.root.join("docs/assets/images")
  # Each image's size on screen, in CSS pixels, half its size in pixels. docs/_includes/screenshot.html reads it to size
  # the image on the page.
  SIZES = Rails.root.join("docs/_data/screenshots.yml")
  DESKTOP_WIDTH = 1100
  PHONE_WIDTH = 390
  TABLET_WIDTH = 820

  # Turns off what would make two runs differ: transitions, animations, the text caret and smooth scrolling.
  # The last rule draws dividers in the solid grey they show as. Bootstrap draws them translucent, and Chrome sometimes
  # blends part of one a shade lighter, which would change the file without changing the picture.
  STILL_CSS = <<~CSS.squish.freeze
    *, *::before, *::after { transition: none !important; animation: none !important; caret-color: transparent !important; }
    html { scroll-behavior: auto !important; }
    hr { opacity: 1 !important; color: rgb(199 200 201) !important; }
  CSS

  # What every avatar shows: a plain silhouette like Gravatar's default, drawn here so the pictures don't depend on
  # what Gravatar sends back. It's as many pixels square as the request's `s` asks for, as Gravatar's would be.
  AVATAR_SVG = <<~SVG.squish.freeze
    <svg xmlns="http://www.w3.org/2000/svg" width="%<size>d" height="%<size>d" viewBox="0 0 40 40">
    <rect width="40" height="40" fill="#c5c5c5"/><circle cx="20" cy="15" r="8" fill="#fff"/>
    <ellipse cx="20" cy="38" rx="14" ry="12" fill="#fff"/></svg>
  SVG

  # Lays the page out as on a screen this size, with the browser's clock at the frozen time and avatars drawn locally.
  # Visit the page after calling this.
  def screen(width, height: 900, phone: false)
    browser_page = page.driver.current_page
    browser_page.set_viewport(width: width, height: height, scale_factor: 2, mobile: phone)
    browser_page.evaluate_on_new_document(clock_script(Time.current))
    browser_page.network.intercept(pattern: "https://secure.gravatar.com/*")
    browser_page.on(:request) do |request|
      size = request.url[/[?&]s=(\d+)/, 1] || 80
      request.respond(body: format(AVATAR_SVG, size: size.to_i), responseHeaders: { "content-type" => "image/svg+xml" })
    end
  end

  # Sets the browser's clock to the time Rails is frozen at. The browser keeps its own clock, so without this, anything
  # the page dates in JavaScript, such as the flash on a record changed in the last few seconds, would go by today.
  # The clock still runs from there, so timers behave as usual.
  def clock_script(time)
    <<~JS
      (() => {
        const RealDate = Date;
        const offset = #{(time.to_f * 1000).round} - RealDate.now();
        class FrozenDate extends RealDate {
          constructor(...args) { args.length ? super(...args) : super(RealDate.now() + offset); }
          static now() { return RealDate.now() + offset; }
        }
        window.Date = FrozenDate;
      })();
    JS
  end

  def desktop(height: 900) = screen(DESKTOP_WIDTH, height: height)

  def phone(height: 844) = screen(PHONE_WIDTH, height: height, phone: true)

  # A tablet held upright, where a meeting's sections each take the page's full width.
  def tablet(height: 1100) = screen(TABLET_WIDTH, height: height)

  # Waits for the page to be still: running animations and transitions finished, then styles that stop any more, no
  # element with focus, scrolled to the top, and fonts and images loaded.
  def settle
    page.evaluate_async_script(<<~JS)
      const done = arguments[0];
      const finished = document.getAnimations().map((animation) => animation.finished.catch(() => {}));
      Promise.race([Promise.all(finished), new Promise((resolve) => setTimeout(resolve, 3000))]).then(() => done());
    JS
    page.execute_script(<<~JS, STILL_CSS)
      const style = document.createElement("style");
      style.textContent = arguments[0];
      document.head.append(style);
      document.activeElement?.blur();
      window.scrollTo(0, 0);
    JS
    page.evaluate_async_script(<<~JS)
      const done = arguments[0];
      const images = [...document.images].map((image) => image.decode().catch(() => {}));
      Promise.all([document.fonts.ready, ...images]).then(() => done());
    JS
  end

  # Saves the part of the screen from the top of `from` to the bottom of `to`, across the full width of the wider of
  # the two, with `pad` pixels around it. Each is a CSS selector or an element. Both must be on screen: make the screen
  # taller if not.
  def shot(section, name, from:, to: from, pad: 12)
    settle
    top = rect_of(from.is_a?(String) ? find(from, match: :first) : from)
    bottom = rect_of(to.is_a?(String) ? find(to, match: :first) : to)
    viewport_width, viewport_height = page.evaluate_script("[window.innerWidth, window.innerHeight]")

    left = [[top.x, bottom.x].min - pad, 0].max
    right = [[top.x + top.width, bottom.x + bottom.width].max + pad, viewport_width].min
    y = [top.y - pad, 0].max
    height = [bottom.y + bottom.height + pad, viewport_height].min - y

    path = IMAGES.join(section, "#{name}.webp")
    save_webp(path, area: { x: left, y: y, width: right - left, height: height })
    record_size("#{section}/#{name}.webp", (right - left).round, height.round)
  end

  private

  # Lossless WebP, the same pixels as a PNG at about a third of the size. The browser's own WebP is lossy, so the shot
  # is taken as a PNG and converted with cwebp (`brew install webp`).
  def save_webp(path, area:)
    FileUtils.mkdir_p(path.dirname)
    Dir.mktmpdir do |dir|
      png = File.join(dir, "shot.png")
      page.driver.current_page.screenshot(path: png, area: area)
      _output, error, status = Open3.capture3("cwebp", "-quiet", "-lossless", "-z", "9", "-metadata", "none", png,
                                              "-o", path.to_s)
      raise "cwebp couldn't write #{path}: #{error}" unless status.success?
    end
  rescue Errno::ENOENT
    raise "The help site's screenshots need cwebp to save them as WebP: brew install webp"
  end

  def record_size(image, width, height)
    sizes = SIZES.exist? ? YAML.load_file(SIZES) : {}
    sizes[image] = { "width" => width, "height" => height }
    FileUtils.mkdir_p(SIZES.dirname)
    SIZES.write("# Written by spec/docs_screenshots: each screenshot's size on the page, in CSS pixels.\n" \
                "#{sizes.sort.to_h.to_yaml.delete_prefix("---\n")}")
  end
end
