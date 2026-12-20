module Api
  module V1
    class SpeakersController < BaseController
      StaleSpeakers = ::Members::StaleSpeakers

      # GET /api/v1/speakers/stale?months=12&limit=25&group=deacons,gatherers_of_light&gender=female
      # Members of the user's unit who have not spoken in `months` months, or never have, longest-waiting first,
      # optionally only some age groups or bands, and only one gender. Returns names, gender, age group, band and
      # last-talk dates only: never exact ages, birthdates, contact details or notes.
      def stale
        authorize :speaker, :stale?

        months = integer_param(:months, StaleSpeakers::DEFAULT_MONTHS)
        limit = integer_param(:limit, StaleSpeakers::DEFAULT_LIMIT)
        group = params[:group]
        gender = params[:gender]
        error = range_error(:months, months, StaleSpeakers::MONTHS_RANGE) ||
                range_error(:limit, limit, StaleSpeakers::LIMIT_RANGE) ||
                group_error(group) ||
                gender_error(gender)
        return invalid_request(error) if error

        query = StaleSpeakers.new(members: current_unit.visible_members_for(current_user),
                                  months: months,
                                  limit: limit,
                                  group: group,
                                  gender: gender)

        render json: {
          months: months,
          group: group,
          gender: gender,
          spoken_before: query.spoken_before,
          speakers: query.call.map { |member| ::StaleSpeakerSerializer.call(member) },
        }
      end

      private

      # @return [String, nil] a message when a group is given but names no age group or band
      def group_error(group)
        return if !params.key?(:group) || StaleSpeakers.valid_group?(group)

        "group must be #{StaleSpeakers::GROUP_HELP}."
      end

      # @return [String, nil] a message when a gender is given but is not one of StaleSpeakers::GENDERS
      def gender_error(gender)
        return if !params.key?(:gender) || StaleSpeakers::GENDERS.include?(gender)

        "gender must be #{StaleSpeakers::GENDERS.join(' or ')}."
      end
    end
  end
end
