# frozen_string_literal: true

require "time"

module MeetVault
  module TimeParser
    module_function

    UNITS = {
      "h" => 3600,
      "d" => 86_400,
      "w" => 604_800
    }.freeze

    def since(value, now: Time.now)
      input = value.to_s.strip
      if (match = input.match(/\A(\d+)([hdw])\z/i))
        return now - (match[1].to_i * UNITS.fetch(match[2].downcase))
      end

      Time.iso8601(input)
    rescue ArgumentError
      raise ArgumentError, "Use a duration such as 7d or an ISO 8601 timestamp"
    end
  end
end

