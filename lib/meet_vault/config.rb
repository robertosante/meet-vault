# frozen_string_literal: true

require "fileutils"
require "json"

module MeetVault
  class Config
    DEFAULT_MEETINGS_DIR = "~/Documents/Note-Taker/Meetings"

    attr_reader :env, :home

    def initialize(env: ENV, home: Dir.home)
      @env = env
      @home = home
    end

    def settings_path
      expand(env["MEET_VAULT_CONFIG_PATH"] || File.join(app_support_dir, "config.json"))
    end

    def settings
      return {} unless File.file?(settings_path)

      JSON.parse(File.read(settings_path, encoding: "UTF-8"))
    rescue JSON::ParserError, SystemCallError
      {}
    end

    def meetings_dir
      expand(env["MEET_VAULT_DIRECTORY"] || settings["meetings_dir"] || DEFAULT_MEETINGS_DIR)
    end

    def credentials_path
      value = env["GOOGLE_OAUTH_CREDENTIALS"] || settings["credentials_path"]
      value && expand(value)
    end

    def token_path
      expand(env["MEET_VAULT_TOKEN_PATH"] || File.join(app_support_dir, "token.json"))
    end

    def data_dir
      File.join(meetings_dir, ".meet-vault")
    end

    def raw_dir
      File.join(data_dir, "raw")
    end

    def state_path
      File.join(data_dir, "state.json")
    end

    def ensure_directories!
      FileUtils.mkdir_p([meetings_dir, data_dir, raw_dir, File.dirname(settings_path)], mode: 0o700)
    end

    def configure(meetings_dir: nil, credentials_path: nil)
      updated = settings

      if meetings_dir
        destination = expand(meetings_dir)
        FileUtils.mkdir_p(destination, mode: 0o700)
        updated["meetings_dir"] = destination
      end

      if credentials_path
        source = expand(credentials_path)
        raise ConfigurationError, "OAuth credentials file not found: #{source}" unless File.file?(source)

        validate_credentials_file!(source)
        updated["credentials_path"] = source
      end

      atomic_write(settings_path, JSON.pretty_generate(updated) + "\n", mode: 0o600)
      ensure_directories!
      updated
    end

    def credentials_valid?
      return false unless credentials_path && File.file?(credentials_path)

      validate_credentials_file!(credentials_path)
    rescue ConfigurationError
      false
    end

    private

    def app_support_dir
      if RUBY_PLATFORM.include?("darwin")
        File.join(home, "Library", "Application Support", "Meet Vault")
      else
        root = env["XDG_CONFIG_HOME"] || File.join(home, ".config")
        File.join(root, "meet-vault")
      end
    end

    def expand(path)
      File.expand_path(path.to_s.sub(/\A~/, home))
    end

    def validate_credentials_file!(path)
      data = JSON.parse(File.read(path, encoding: "UTF-8"))
      client = data["installed"] || data["web"]
      valid = client.is_a?(Hash) && client["client_id"].to_s != "" && client["client_secret"].to_s != ""
      raise ConfigurationError, "Expected a Google OAuth desktop credentials JSON file" unless valid

      true
    rescue JSON::ParserError => error
      raise ConfigurationError, "Invalid OAuth credentials JSON: #{error.message}"
    end

    def atomic_write(path, content, mode:)
      FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
      temporary = "#{path}.tmp-#{Process.pid}"
      File.open(temporary, "w", mode) do |file|
        file.write(content)
        file.flush
        file.fsync
      end
      File.rename(temporary, path)
      File.chmod(mode, path)
    ensure
      FileUtils.rm_f(temporary) if temporary
    end
  end
end
