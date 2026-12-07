# frozen_string_literal: true

require "fileutils"
require "json"

module MeetVault
  class Archive
    def initialize(raw_dir:)
      @raw_dir = raw_dir
      FileUtils.mkdir_p(@raw_dir, mode: 0o700)
    end

    def write(meeting_id, payload)
      path = path_for(meeting_id)
      atomic_write(path, JSON.pretty_generate(payload) + "\n")
      path
    end

    def path_for(meeting_id)
      safe_id = meeting_id.to_s.gsub(/[^a-zA-Z0-9_.-]/, "-")
      raise ArgumentError, "Invalid meeting id" if safe_id.empty?

      File.join(@raw_dir, "#{safe_id}.json")
    end

    private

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

