# Browser actions Capybara has no API for, kept in one place so that the specs don't depend on the driver.
module BrowserHelpers
  # An element's position and size on the page, in CSS pixels.
  Rect = Struct.new(:x, :y, :width, :height, keyword_init: true)

  # @param element [Capybara::Node::Element]
  # @return [Rect]
  def rect_of(element)
    box = element.evaluate_script("(({ x, y, width, height }) => ({ x, y, width, height }))(this.getBoundingClientRect())")
    Rect.new(**box.symbolize_keys)
  end

  # Lays the page out as on a screen this wide, narrower than Chrome's window can be made, until the block ends.
  # Visit the page inside the block.
  def at_screen_width(width, height: 844)
    browser_page.set_viewport(width: width, height: height, scale_factor: 1, mobile: false)
    yield
  ensure
    browser_page.set_viewport(width: 0, height: 0)
  end

  # Presses the mouse on an element's center, moves it by each [x, y] step in turn as a hand would, in small moves that
  # fire pointer events along the way, and leaves the button down. Capybara's drag_to imitates the browser's own drag
  # and drop instead, which a pointer-driven drag (drag_controller) doesn't listen to.
  def press_and_move(element, *steps)
    box = rect_of(element)
    x = box.x + (box.width / 2)
    y = box.y + (box.height / 2)
    mouse.move(x: x, y: y).down

    steps.each do |dx, dy|
      x += dx
      y += dy
      mouse.move(x: x, y: y, steps: 5)
    end
  end

  # Waits for a dragged talk to take its new place in the list. Sortable moves it on a timer, up to 50 ms after the
  # pointer moves, so a mouse released sooner drops the talk back where it started.
  def expect_talk_above(upper, lower)
    expect(page).to have_css("[data-id='#{upper.id}'] ~ [data-id='#{lower.id}']")
  end

  def release_mouse
    mouse.up
  end

  # Presses the mouse just inside an element's top edge, where anything that pushes the element down even a little moves
  # it out from under the pointer, and leaves the button down.
  def press_near_top(element)
    box = rect_of(element)
    mouse.move(x: box.x + (box.width / 2), y: box.y + 3).down
  end

  # Waits until the page has no requests in flight, for a check that something it fetched has not changed the page.
  def wait_for_requests
    browser_page.network.wait_idle!(timeout: Capybara.default_max_wait_time)
  end

  private

  def browser_page
    page.driver.current_page
  end

  def mouse
    browser_page.mouse
  end
end

RSpec.configure do |config|
  config.include BrowserHelpers, type: :system
end
