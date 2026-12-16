# Draws a meeting's planning progress (see Meeting::Progress) the same way wherever it appears: the meetings list and
# the meeting page's section headings. Done and needs attention differ in shape as well as color, so they can be told
# apart without color, and each icon names its state for screen readers.
module ProgressHelper
  PROGRESS_ICON_LABELS = {
    done: "Done",
    needs_attention: "Needs attention",
    not_applicable: "Not applicable",
  }.freeze

  # One part of a meeting's progress: its icon and label, and when it needs attention, `emphasis` in bold. Draws nothing
  # when progress is nil.
  #
  #   progress_cell(meeting.music_progress, "Music")  # "Music" when done, "Music **2/3**" when not
  #   progress_cell(meeting.scheduler_progress, "Scheduler", emphasis: "Unassigned")
  #
  # @param progress [Meeting::Progress, nil]
  # @param label [String]
  # @param emphasis [String, nil] defaults to the progress's fraction, such as "2/3"
  def progress_cell(progress, label, emphasis: progress&.fraction)
    return if progress.nil?

    text_class = progress.needs_attention? ? "text-body" : "text-body-secondary"
    parts = [progress_icon(progress.state), label]
    parts.push(" ", tag.strong(emphasis)) if progress.needs_attention? && emphasis.present?

    tag.span(safe_join(parts), class: "d-inline-flex align-items-center gap-1 text-nowrap #{text_class}")
  end

  # @param state [Symbol] :done, :needs_attention or :not_applicable
  def progress_icon(state)
    label = PROGRESS_ICON_LABELS.fetch(state) { raise ArgumentError, "Unknown progress state: #{state}" }
    tag.svg(progress_icon_shapes(state), width: 16, height: 16, viewBox: "0 0 16 16", role: "img",
                                         aria: { label: label }, class: "flex-shrink-0")
  end

  private

  def progress_icon_shapes(state)
    case state
    when :done # A green outlined circle with a check.
      safe_join([
                  tag.circle(cx: 8, cy: 8, r: 7, fill: "none", stroke: "currentColor", "stroke-width": 1.5,
                             class: "text-success"),
                  tag.path(d: "M5 8.2l2 2 4-4.2", fill: "none", stroke: "currentColor", "stroke-width": 1.5,
                           class: "text-success"),
                ])
    when :needs_attention # A filled amber circle with a dark "!".
      safe_join([
                  tag.circle(cx: 8, cy: 8, r: 7.5, fill: "currentColor", class: "text-warning"),
                  tag.path(d: "M8 4.3v4.4", fill: "none", stroke: "currentColor", "stroke-width": 1.8,
                           "stroke-linecap": "round", class: "text-dark"),
                  tag.circle(cx: 8, cy: 11.3, r: 1.1, fill: "currentColor", class: "text-dark"),
                ])
    when :not_applicable # A gray dash, which keeps a row of cells aligned.
      tag.path(d: "M4 8h8", fill: "none", stroke: "currentColor", "stroke-width": 1.8, "stroke-linecap": "round",
               class: "text-secondary")
    end
  end
end
