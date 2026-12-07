# frozen_string_literal: true

require "json"
require "optparse"

module MeetVault
  class CLI
    def initialize(argv, out: $stdout, err: $stderr, config: Config.new)
      @argv = argv.dup
      @out = out
      @err = err
      @config = config
    end

    def run
      command = @argv.shift || "help"
      case command
      when "setup" then setup
      when "auth" then authenticate
      when "doctor" then doctor
      when "sync" then sync
      when "list" then list
      when "config" then configure
      when "logout" then logout
      when "version", "--version", "-v" then @out.puts(MeetVault::VERSION)
      when "help", "--help", "-h" then help
      else
        raise OptionParser::InvalidOption, "Unknown command: #{command}"
      end
      0
    rescue OptionParser::ParseError, ArgumentError, MeetVault::Error, SystemCallError => error
      @err.puts("Error: #{error.message}")
      @err.puts("Run `meet-vault help` for usage.")
      1
    end

    private

    def setup
      directory = nil
      credentials = nil
      parser = OptionParser.new do |options|
        options.on("--directory PATH", "Directory that contains meeting Markdown files") { |value| directory = value }
        options.on("--credentials PATH", "Google OAuth desktop credentials JSON") { |value| credentials = value }
      end
      parser.parse!(@argv)
      @config.configure(meetings_dir: directory, credentials_path: credentials)

      @out.puts("Meet Vault is configured.")
      @out.puts("  Meetings:   #{@config.meetings_dir}")
      @out.puts("  Credentials: #{@config.credentials_path || "not configured"}")
      @out.puts("Next: run `meet-vault auth`.") if @config.credentials_path
      @out.puts("Add Google credentials later with `meet-vault config --credentials PATH`.") unless @config.credentials_path
    end

    def authenticate
      OAuth.new(config: @config, out: @out).authorize!
      @out.puts("Google Meet access is authorized.")
    end

    def doctor
      @config.ensure_directories!
      oauth = OAuth.new(config: @config, out: @out)
      checks = {
        "Ruby 3.2 or newer" => Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.2"),
        "Meeting directory" => File.directory?(@config.meetings_dir) && File.writable?(@config.meetings_dir),
        "OAuth credentials" => @config.credentials_valid?,
        "Google authorization" => oauth.authorized?
      }
      checks.each { |label, ok| @out.puts("#{ok ? "OK" : "MISSING"}  #{label}") }
      @out.puts("Meetings: #{@config.meetings_dir}")
      raise ConfigurationError, "One or more checks need attention" unless checks.values.all?
    end

    def sync
      since_value = "29d"
      force = false
      parser = OptionParser.new do |options|
        options.on("--since VALUE", "Look back 7d, 2w, or from an ISO 8601 timestamp") { |value| since_value = value }
        options.on("--force", "Replace an existing generated note if Google changed the transcript") { force = true }
      end
      parser.parse!(@argv)
      since_time = TimeParser.since(since_value)
      @config.ensure_directories!

      credentials = OAuth.new(config: @config, out: @out).credentials
      service = Synchronizer.new(
        client: MeetClient.new(credentials: credentials),
        normalizer: TranscriptNormalizer.new,
        archive: Archive.new(raw_dir: @config.raw_dir),
        renderer: MarkdownRenderer.new(meetings_dir: @config.meetings_dir),
        state_store: StateStore.new(path: @config.state_path),
        out: @out
      )
      result = service.sync(since: since_time, force: force)
      print_summary(result)
      raise APIError, "One or more meetings could not be synchronized" unless result.failed.empty?
    end

    def list
      entries = StateStore.new(path: @config.state_path).entries
      if entries.empty?
        @out.puts("No meetings have been synchronized yet.")
        return
      end

      entries.each do |source_id, entry|
        @out.puts("#{entry["synced_at"]}  #{entry["meeting_id"]}  #{source_id}")
        @out.puts("  #{entry["note_path"]}")
      end
    end

    def configure
      directory = nil
      credentials = nil
      parser = OptionParser.new do |options|
        options.on("--directory PATH", "Directory that contains meeting Markdown files") { |value| directory = value }
        options.on("--credentials PATH", "Google OAuth desktop credentials JSON") { |value| credentials = value }
      end
      parser.parse!(@argv)

      if directory || credentials
        @config.configure(meetings_dir: directory, credentials_path: credentials)
      end
      @out.puts(JSON.pretty_generate(
        "meetings_dir" => @config.meetings_dir,
        "credentials_path" => @config.credentials_path
      ))
    end

    def logout
      removed = OAuth.new(config: @config, out: @out).revoke!
      @out.puts(removed ? "Google authorization was revoked." : "No stored Google authorization was found.")
    end

    def print_summary(result)
      @out.puts(
        "Sync complete: #{result.imported.length} imported, " \
        "#{result.skipped.length} unchanged, #{result.pending.length} pending, " \
        "#{result.conflicts.length} protected, #{result.failed.length} failed."
      )
      unless result.conflicts.empty?
        @out.puts("Protected notes were not replaced. Review the raw source, then rerun with --force if appropriate.")
      end
    end

    def help
      @out.puts <<~HELP
        Meet Vault #{MeetVault::VERSION}

        Usage:
          meet-vault setup [--directory PATH] [--credentials PATH]
          meet-vault auth
          meet-vault doctor
          meet-vault sync [--since 29d] [--force]
          meet-vault list
          meet-vault config [--directory PATH] [--credentials PATH]
          meet-vault logout
          meet-vault version

        Join Google Meet from any device, enable its official transcript,
        then run `meet-vault sync` after the meeting ends.
      HELP
    end
  end
end

