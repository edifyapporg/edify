# The meeting page's small line icons, drawn in the text's color (currentColor) at the sizes its design gives. Each is
# decoration beside a label or inside a labelled button, so it's hidden from screen readers.
module MeetingPageHelper
  # @param direction [Symbol] :left or :right
  # @param size [Integer] pixels
  # @param weight [Numeric] stroke width, in the icon's 16-unit grid
  def chevron_icon(direction, size:, weight: 1.8)
    path = direction == :left ? "M10 3L5 8l5 5" : "M6 3l5 5-5 5"
    line_icon(tag.path(d: path, fill: "none", stroke: "currentColor", "stroke-width": weight), size: size)
  end

  # Three dots in a column, for a ⋯ menu button.
  # @param size [Integer] pixels
  def dots_icon(size:, radius: 1.4)
    dots = [3, 8, 13].map { |y| tag.circle(cx: 8, cy: y, r: radius, fill: "currentColor") }
    line_icon(safe_join(dots), size: size)
  end

  # Six dots in two columns, the handle a talk is dragged by.
  def drag_handle_icon
    dots = [4, 8, 12].flat_map { |y| [4, 8].map { |x| tag.circle(cx: x, cy: y, r: 1.3, fill: "currentColor") } }
    tag.svg(safe_join(dots), width: 12, height: 16, viewBox: "0 0 12 16", aria: { hidden: true })
  end

  private

  def line_icon(shapes, size:)
    tag.svg(shapes, width: size, height: size, viewBox: "0 0 16 16", aria: { hidden: true }, class: "flex-shrink-0")
  end
end
