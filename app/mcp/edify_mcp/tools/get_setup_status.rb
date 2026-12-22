module EdifyMcp
  module Tools
    # Reports how far the ward has come in setting up Edify, with Units::SetupStatus. It has no API endpoint yet.
    class GetSetupStatus < Tool
      tool_name "get_setup_status"
      title "Get the ward's setup status"
      description <<~DESC.squish
        Reports how far the ward has come in setting up Edify, in counts and dates only. members: how many are on the
        roster, the date of the last membership import (null if never), and how many pairs of member records may be
        the same person. meetings: how many there are, the first and last dates, how many past sacrament meetings and
        ward conferences have no talks, how many past meetings the ward planned have no songs, and how many are
        still to come. unmatched_speakers: how many speaker names on talks match no member. Use it when a leader of
        a new ward starts, or asks what is left to do. Past meetings can be entered with import_meetings, unmatched
        speaker names fixed with list_unmatched_speakers and rename_speaker, and future meetings added with
        create_meeting. Some steps happen only on the Edify website, and the leader does them there rather than
        through these tools: creating the ward; importing the membership from the Church's Member Directory (the
        Imports page); approving other leaders' requests for access (a bishopric task, on the All Users page in the
        account menu); and merging duplicate members (Review, on the Members page). It needs a bishopric or clerk
        role.
      DESC
      input_schema(
        properties: {},
        # The ward always comes from the token, so anything else (a unit id, for one) is refused rather than ignored.
        additionalProperties: false
      )
      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      class << self
        def call(server_context:)
          log_call(server_context, {})
          user = current_user(server_context)
          return not_authorized unless authorized?(user, %i[members possible_duplicate], :index?)

          respond_with(::Units::SetupStatus.new(user: user).call)
        end
      end
    end
  end
end
