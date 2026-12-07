# frozen_string_literal: true

require "digest"
require "json"
require "time"

module MeetVault
  class Synchronizer
    Result = Struct.new(:imported, :skipped, :pending, :conflicts, :failed, keyword_init: true)

    def initialize(client:, normalizer:, archive:, renderer:, state_store:, out: $stdout)
      @client = client
      @normalizer = normalizer
      @archive = archive
      @renderer = renderer
      @state_store = state_store
      @out = out
    end

    def sync(since:, force: false)
      result = Result.new(imported: [], skipped: [], pending: [], conflicts: [], failed: [])
      conferences = @client.list_conference_records(since: since)

      conferences.each do |conference|
        process_conference(conference, result, force: force)
      rescue StandardError => error
        source_id = conference["name"] || "unknown"
        result.failed << { "source_id" => source_id, "error" => error.message }
        @out.puts("Failed #{source_id}: #{error.message}")
      end

      result
    end

    private

    def process_conference(conference, result, force:)
      source_id = conference.fetch("name")
      unless conference["endTime"]
        result.pending << source_id
        return
      end

      transcripts = @client.list_transcripts(source_id)
      if transcripts.empty? || transcripts.any? { |transcript| transcript["state"] != "FILE_GENERATED" }
        result.pending << source_id
        return
      end

      entries = transcripts.flat_map { |transcript| @client.list_transcript_entries(transcript.fetch("name")) }
      participants = @client.list_participants(source_id)
      space = @client.get_space(conference.fetch("space"))
      meeting = @normalizer.normalize(
        conference: conference,
        space: space,
        transcripts: transcripts,
        entries: entries,
        participants: participants
      )
      source_payload = {
        "conference" => conference,
        "space" => space,
        "transcripts" => transcripts.sort_by { |transcript| transcript["name"].to_s },
        "entries" => entries.sort_by { |entry| [entry["startTime"].to_s, entry["name"].to_s] },
        "participants" => participants.sort_by { |participant| participant["name"].to_s }
      }
      digest = Digest::SHA256.hexdigest(canonical_json(source_payload))

      if @state_store.synced?(source_id, digest)
        result.skipped << source_id
        return
      end

      previous = @state_store.entry(source_id)
      destination = previous&.fetch("note_path", nil) || @renderer.path_for(meeting)
      if File.file?(destination) && !force
        @archive.write(meeting.fetch("id"), source_payload.merge("fetched_at" => Time.now.iso8601))
        result.conflicts << source_id
        return
      end

      raw_path = @archive.write(meeting.fetch("id"), source_payload.merge("fetched_at" => Time.now.iso8601))
      raw_relative = relative_raw_path(raw_path)
      note_path = @renderer.render(meeting, raw_relative_path: raw_relative, destination: destination)
      @state_store.record(
        source_id: source_id,
        meeting_id: meeting.fetch("id"),
        digest: digest,
        note_path: note_path,
        raw_path: raw_path
      )
      result.imported << note_path
      @out.puts("Imported #{note_path}")
    end

    def canonical_json(value)
      JSON.generate(canonicalize(value))
    end

    def canonicalize(value)
      case value
      when Hash
        value.keys.sort.each_with_object({}) { |key, result| result[key] = canonicalize(value[key]) }
      when Array
        value.map { |item| canonicalize(item) }
      else
        value
      end
    end

    def relative_raw_path(path)
      marker = "#{File::SEPARATOR}.meet-vault#{File::SEPARATOR}"
      suffix = path.split(marker, 2)[1]
      suffix ? ".meet-vault/#{suffix}" : path
    end
  end
end
