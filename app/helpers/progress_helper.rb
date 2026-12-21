# Draws a meeting's planning progress (see Meeting::Progress) the same way wherever it appears: the meetings list and
# the meeting page's section headings. Done and needs attention differ in shape as well as color, so they can be told
# apart without color, and each icon names its state for screen readers. The icons are Bootstrap Icons.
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

  # A Bootstrap Icons glyph, 16 px whatever the text around it, named for screen readers.
  #   done: a green outlined check
  #   needs attention: a dark "!" on a filled amber circle, two glyphs stacked, since Bootstrap's filled "!" icon would
  #     show the "!" in white, which is hard to read on amber
  #   not applicable: a gray dash, which keeps a row of cells aligned
  # @param state [Symbol] :done, :needs_attention or :not_applicable
  def progress_icon(state)
    label = PROGRESS_ICON_LABELS.fetch(state) { raise ArgumentError, "Unknown progress state: #{state}" }
    glyphs = case state
             when :done then bootstrap_icon("check-circle", "text-success")
             when :needs_attention
               safe_join([bootstrap_icon("circle-fill", "text-warning"),
                          bootstrap_icon("exclamation",
                                         "text-dark position-absolute top-50 start-50 translate-middle")])
             when :not_applicable then bootstrap_icon("dash", "text-secondary")
             end
    tag.span(glyphs, role: "img", aria: { label: label },
                     class: "position-relative d-inline-flex flex-shrink-0 fs-6 lh-1")
  end

  private

  def bootstrap_icon(name, classes)
    tag.i(class: "bi bi-#{name} #{classes}", aria: { hidden: true })
  end
end
