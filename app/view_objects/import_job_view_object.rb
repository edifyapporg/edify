# Presents one import for the leaders who ran it: what happened, in plain words, and what to do about each problem.
# The importer stores its errors for developers (ImportJob#parsed_errors): a sentence for a problem with the whole
# paste, or a hash per row that couldn't be saved, with the row's attributes and validation messages. This reads both
# shapes, old imports included, and gives each a sentence a leader can act on. The help site's "Checking an import"
# page explains the same problems in the same words; keep the two in step.
class ImportJobViewObject
  # One thing that went wrong: the row and record it concerns, if any, what happened and what to do.
  Problem = Struct.new(:row, :name, :message, :advice, keyword_init: true)

  # Problems with the whole paste, matched against the importer's message: what went wrong and what to do.
  PASTE_PROBLEMS = [
    [/has been filtered/,
     "LCR's list was filtered or hadn't finished loading.",
     "Clear any search or filter in LCR, scroll to the very bottom of the list, and copy it again."],
    [/could not be parsed/,
     "Part of the list is missing, usually the top or the \"Count:\" line at the bottom.",
     "Copy the whole page from LCR again."],
    [/did not contain expected header (.+)\z/,
     "The paste is missing LCR's %<detail>s column.",
     "Copy the Individuals tab with that column showing."],
    [/did not look like the Households tab/,
     "You chose Households, but the paste is from another tab.",
     "Check which tab you copied, and import again."],
    [/was not provided/,
     "Nothing was pasted.",
     "Copy the list from LCR and import again."],
    [/\AExtraction error at row (\d+)/,
     "Edify couldn't read row %<detail>s of the paste.",
     "Copy the list from LCR again and import again."],
  ].freeze

  # Advice for a row that couldn't be saved, matched against its validation message.
  ROW_ADVICE = {
    "Gender can't be blank" => "LCR's list didn't include a gender. You can add the member by hand.",
    "Birth year can't be blank" => "LCR's list didn't include a birth date. You can add the member by hand.",
    "Name can't be blank" => "LCR's list didn't include a name for this row.",
  }.freeze

  GENERIC_ADVICE = "If importing again doesn't fix it, write to support with this import's number.".freeze

  def initialize(import_job)
    @import_job = import_job
  end

  attr_reader :import_job

  delegate :row_count, :succeeded_count, :failed_count, :ignored_count, :logs, :created_at, :owner_first_name,
           to: :import_job

  # @return [String] "Individuals" or "Households"
  def tab
    import_job.kind.titleize
  end

  # @return [String] what each row is, for counts
  def row_noun
    import_job.households? ? "household" : "member"
  end

  # @return [Symbol] :running, :finished, :partly_failed or :failed
  def outcome
    return :finished if import_job.finished?
    return :running unless import_job.failed?

    succeeded_count.positive? ? :partly_failed : :failed
  end

  # Moved and New badges follow the last Individuals import that finished, so one that didn't leaves them alone.
  # @return [Boolean]
  def badges_not_updated?
    import_job.individuals? && import_job.failed? && succeeded_count.positive?
  end

  # @return [Array<Problem>] problems with the whole paste, then each row that couldn't be saved, in row order
  def problems
    @problems ||= errors.filter_map { |error| problem_for(error) }.sort_by { |problem| problem.row || 0 }
  end

  # @return [Boolean]
  def logs?
    logs.present?
  end

  private

  def errors
    import_job.error_message.present? ? import_job.parsed_errors : []
  rescue JSON::ParserError
    [import_job.error_message]
  end

  def problem_for(error)
    case error
    when Hash then row_problem(error)
    when String then paste_problem(error)
    end
  end

  # A message the importer wrote for leaders already, such as a Households import that didn't run, is shown as it is.
  def paste_problem(message)
    PASTE_PROBLEMS.each do |pattern, explanation, advice|
      match = message.match(pattern)
      next unless match

      return Problem.new(message: format(explanation, detail: match[1]), advice: advice)
    end

    Problem.new(message: message, advice: message.start_with?("Not run:") ? nil : GENERIC_ADVICE)
  end

  def row_problem(error)
    detail = error["detail"] || {}
    messages = Array(detail["messages"])

    Problem.new(row: detail["row_index"],
                name: detail.dig("attributes", "name"),
                message: messages.join(". "),
                advice: messages.filter_map { |message| ROW_ADVICE[message] }.first || GENERIC_ADVICE)
  end
end
