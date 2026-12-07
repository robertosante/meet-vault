# frozen_string_literal: true

require "time"

module MeetVault
  class TranscriptNormalizer
    UNKNOWN_SPEAKER = "Unknown"

    def normalize(conference:, space:, transcripts:, entries:, participants:)
      source_id = conference.fetch("name")
      started_at = parse_time(conference.fetch("startTime"))
      ended_at = parse_optional_time(conference["endTime"])
      meeting_code = space["meetingCode"].to_s
      participant_names = participant_map(participants)
      captions = entries
        .sort_by { |entry| [entry["startTime"].to_s, entry["name"].to_s] }
        .each_with_index
        .map { |entry, index| normalize_entry(entry, participant_names, started_at, index) }

      {
        "id" => meeting_id(source_id),
        "source_id" => source_id,
        "title" => title_for(meeting_code, started_at),
        "meeting_code" => meeting_code,
        "meeting_url" => space["meetingUri"] || (meeting_code.empty? ? nil : "https://meet.google.com/#{meeting_code}"),
        "started_at" => started_at.iso8601,
        "ended_at" => ended_at&.iso8601,
        "language" => language_for(captions),
        "participants" => captions.map { |caption| caption["speaker"] }.reject { |name| name == UNKNOWN_SPEAKER }.uniq.sort,
        "captions" => captions,
        "transcript_ids" => transcripts.map { |transcript| transcript["name"] }.compact,
        "status" => "complete"
      }
    end

    private

    def normalize_entry(entry, participant_names, meeting_started_at, index)
      start_time = parse_time(entry.fetch("startTime"))
      end_time = parse_optional_time(entry["endTime"])
      {
        "id" => entry["name"] || "entry-#{index + 1}",
        "sequence" => index + 1,
        "speaker" => participant_names.fetch(entry["participant"], UNKNOWN_SPEAKER),
        "text" => clean_text(entry["text"]),
        "language" => entry["languageCode"],
        "start_at" => start_time.iso8601,
        "end_at" => end_time&.iso8601,
        "start_ms" => [((start_time - meeting_started_at) * 1000).round, 0].max
      }
    end

    def participant_map(participants)
      participants.each_with_object({}) do |participant, result|
        name = participant.dig("signedinUser", "displayName") ||
          participant.dig("anonymousUser", "displayName") ||
          participant.dig("phoneUser", "displayName")
        result[participant["name"]] = clean_name(name) if participant["name"]
      end
    end

    def clean_name(value)
      cleaned = value.to_s.gsub(/[\r\n]+/, " ").gsub(/\s+/, " ").strip
      cleaned.empty? ? UNKNOWN_SPEAKER : cleaned
    end

    def clean_text(value)
      value.to_s.gsub("\r\n", "\n").gsub("\r", "\n").strip
    end

    def language_for(captions)
      captions.map { |caption| caption["language"] }.compact.reject(&:empty?).tally.max_by { |_code, count| count }&.first
    end

    def title_for(meeting_code, started_at)
      suffix = meeting_code.empty? ? started_at.localtime.strftime("%Y-%m-%d %H:%M") : meeting_code
      "Google Meet #{suffix}"
    end

    def meeting_id(source_id)
      tail = source_id.split("/").last.to_s.gsub(/[^a-zA-Z0-9_.-]/, "-")
      "meet_#{tail}"
    end

    def parse_time(value)
      Time.iso8601(value.to_s)
    rescue ArgumentError
      raise APIError, "Google Meet returned an invalid timestamp: #{value.inspect}"
    end

    def parse_optional_time(value)
      value.to_s.empty? ? nil : parse_time(value)
    end
  end
end
