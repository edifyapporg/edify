require "csv"

module Edify
  class Hymns
    class << self
      attr_reader :database, :datalist

      def load!
        load_database!
        create_datalist!
      end

      def load_database!
        array = ::CSV.readlines(::Rails.root.join("lib/edify/db/hymns.txt"), :col_sep => "\t").map do |title, number|
          [number.to_i, title]
        end

        @database = array.sort
        @titles_by_number = @database.to_h
      end

      # @param number [Integer]
      # @return [String, nil] the hymn as the song form stores it, such as "The Morning Breaks #1", or nil for a
      #   number that isn't a hymn
      def song_title(number)
        title = @titles_by_number[number]
        stored_title(number, title) if title
      end

      def create_datalist!
        options_array = database.map do |number, title|
          ::ActionController::Base.helpers.content_tag(:option, nil, value: stored_title(number, title))
        end

        @datalist = options_array.join("\n").html_safe
      end

      private

      def stored_title(number, title)
        "#{title} ##{number}"
      end
    end
  end
end
