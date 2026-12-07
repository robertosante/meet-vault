# frozen_string_literal: true

require "fileutils"
require "json"
require "time"

module MeetVault
  class MarkdownRenderer
    def initialize(meetings_dir:)
      @meetings_dir = meetings_dir
      FileUtils.mkdir_p(@meetings_dir, mode: 0o700)
    end

    def render(meeting, raw_relative_path:, destination: nil)
      path = destination || path_for(meeting)
      atomic_write(path, markdown(meeting, raw_relative_path))
      path
    end

    def path_for(meeting)
      File.join(@meetings_dir, filename(meeting))
    end

    def markdown(meeting, raw_relative_path)
      participants = meeting.fetch("participants")
      captions = meeting.fetch("captions")
      lines = [
        "---",
        "id: #{yaml_string(meeting.fetch("id"))}",
        "type: meeting",
        "source: google-meet-api",
        "date: #{yaml_string(meeting["started_at"])}",
        "ended_at: #{yaml_string(meeting["ended_at"])}",
        "meeting_url: #{yaml_string(meeting["meeting_url"])}",
        "meeting_code: #{yaml_string(meeting["meeting_code"])}",
        "language: #{yaml_string(meeting["language"])}",
        "status: complete",
        "caption_count: #{captions.length}",
        "participants:"
      ]

      if participants.empty?
        lines << "  []"
      else
        participants.each { |participant| lines << "  - #{yaml_string("[[#{participant}]]")}" }
      end

      lines.concat([
        "tags:",
        "  - meeting",
        "  - google-meet",
        "  - meet-vault",
        "raw_source: #{yaml_string(raw_relative_path)}",
        "---",
        "",
        "# #{heading(meeting.fetch("title"))}",
        "",
        "> [!info] Google Meet transcript",
        "> Imported from the official transcript artifact. The raw API response is kept locally.",
        "",
        "## Summary",
        "",
        "> [!note] Summary pending.",
        "",
        "## Decisions",
        "",
        "- ",
        "",
        "## Action items",
        "",
        "- [ ] ",
        "",
        "## Participants",
        ""
      ])

      if participants.empty?
        lines << "- Unknown"
      else
        participants.each { |participant| lines << "- [[#{obsidian_name(participant)}]]" }
      end

      lines.concat(["", "## Transcript", ""])
      if captions.empty?
        lines << "_No transcript entries were returned._"
      else
        captions.each do |caption|
          lines << "### #{format_offset(caption["start_ms"])} — #{heading(caption["speaker"])}"
          lines << ""
          lines << caption["text"].to_s
          lines << ""
        end
      end

      lines.join("\n").rstrip + "\n"
    end

    private

    def filename(meeting)
      started_at = Time.iso8601(meeting.fetch("started_at")).localtime
      title = sanitize_filename(meeting.fetch("title"))
      short_id = meeting.fetch("id").sub(/\Ameet_/, "")[0, 8]
      "#{started_at.strftime("%Y-%m-%d %H%M")} - #{title} - #{short_id}.md"
    end

    def sanitize_filename(value)
      cleaned = value.to_s.gsub(/[\x00-\x1f\/:\\]/, "-").gsub(/\s+/, " ").strip
      cleaned = "Google Meet" if cleaned.empty?
      cleaned[0, 100].sub(/[. ]+\z/, "")
    end

    def heading(value)
      value.to_s.gsub(/[\r\n]+/, " ").strip
    end

    def obsidian_name(value)
      heading(value).gsub("]", "\\]")
    end

    def yaml_string(value)
      value.nil? || value.to_s.empty? ? "null" : JSON.generate(value.to_s)
    end

    def format_offset(milliseconds)
      seconds = milliseconds.to_i / 1000
      hours = seconds / 3600
      minutes = (seconds % 3600) / 60
      remainder = seconds % 60
      format("%02d:%02d:%02d", hours, minutes, remainder)
    end

    def atomic_write(path, content)
      temporary = "#{path}.tmp-#{Process.pid}"
      File.open(temporary, "w", 0o600) do |file|
        file.write(content)
        file.flush
        file.fsync
      end
      File.rename(temporary, path)
      File.chmod(0o600, path)
    ensure
      FileUtils.rm_f(temporary) if temporary
    end
  end
end

