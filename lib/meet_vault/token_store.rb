# frozen_string_literal: true

require "fileutils"
require "json"

module MeetVault
  class TokenStore
    def initialize(path)
      @path = path
    end

    def load(id)
      read.fetch(id.to_s, nil)
    end

    def store(id, token)
      update { |data| data[id.to_s] = token }
      token
    end

    def delete(id)
      update { |data| data.delete(id.to_s) }
    end

    private

    def read
      return {} unless File.file?(@path)

      JSON.parse(File.read(@path, encoding: "UTF-8"))
    rescue JSON::ParserError, SystemCallError
      {}
    end

    def update
      FileUtils.mkdir_p(File.dirname(@path), mode: 0o700)
      lock_path = "#{@path}.lock"
      File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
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

