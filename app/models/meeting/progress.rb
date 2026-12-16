class Meeting
  # How far along one part of planning a meeting is, such as its talks or its music. `state` is :done,
  # :needs_attention or :not_applicable. `have` and `need` count what is filled and what is wanted, for example two of
  # the three required hymns. Parts that aren't counted, such as the scheduler, leave them nil.
  Progress = ::Data.define(:state, :have, :need) do
    def self.done = new(state: :done, have: nil, need: nil)
    def self.needs_attention = new(state: :needs_attention, have: nil, need: nil)
    def self.not_applicable = new(state: :not_applicable, have: nil, need: nil)

    # Done once `have` reaches `need`. Having more than needed, such as a third speaker, is fine.
    # @param have [Integer]
    # @param need [Integer]
    def self.counted(have, need)
      new(state: have >= need ? :done : :needs_attention, have: have, need: need)
    end

    def done? = state == :done
    def needs_attention? = state == :needs_attention
    def not_applicable? = state == :not_applicable

    # Progress as the text "have/need", such as "2/3", or nil when this part isn't counted.
    # @return [String, nil]
    def fraction
      "#{have}/#{need}" if need
    end
  end
end
