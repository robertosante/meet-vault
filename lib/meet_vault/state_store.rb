# frozen_string_literal: true

require "fileutils"
require "json"
require "time"

module MeetVault
  class StateStore
    FORMAT_VERSION = 1

    def initialize(path:)
      @path = path
    end

    def entry(source_id)
      read.fetch("meetings", {}).fetch(source_id, nil)
    end

    def synced?(source_id, digest)
      item = entry(source_id)
      item && item["source_digest"] == digest && File.file?(item["note_path"].to_s)
    end

    def record(source_id:, meeting_id:, digest:, note_path:, raw_path:)
      update do |data|
        data["meetings"][source_id] = {
          "meeting_id" => meeting_id,
          "source_digest" => digest,
          "note_path" => note_path,
          "raw_path" => raw_path,
          "synced_at" => Time.now.iso8601
        }
      end
    end

    def entries
      read.fetch("meetings", {}).sort_by { |_source_id, item| item["synced_at"].to_s }.reverse
    end

    private

    def read
      return empty_state unless File.file?(@path)

      data = JSON.parse(File.read(@path, encoding: "UTF-8"))
      data["meetings"] ||= {}
      data
    rescue JSON::ParserError, SystemCallError
      empty_state
    end

    def empty_state
      { "version" => FORMAT_VERSION, "meetings" => {} }
    end

    def update
      FileUtils.mkdir_p(File.dirname(@path), mode: 0o700)
      File.open("#{@path}.lock", File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        data = read
        yield data
        atomic_write(JSON.pretty_generate(data) + "\n")
      ensure
        lock.flock(File::LOCK_UN)
      end
    end

    def atomic_write(content)
      temporary = "#{@path}.tmp-#{Process.pid}"
      File.open(temporary, "w", 0o600) do |file|
        file.write(content)
        file.flush
        file.fsync
      end
      File.rename(temporary, @path)
      File.chmod(0o600, @path)
    ensure
      FileUtils.rm_f(temporary) if temporary
    end
  end
end

