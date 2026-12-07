# frozen_string_literal: true

require_relative "test_helper"

class ConfigTest < Minitest::Test
  def test_configures_destination_and_credentials
    with_tmpdir do |directory|
      credentials = File.join(directory, "credentials.json")
      File.write(credentials, JSON.generate("installed" => {
        "client_id" => "client.apps.googleusercontent.com",
        "client_secret" => "secret"
      }))
      config = build_config(directory)
      destination = File.join(directory, "Vault", "Meetings")

      config.configure(meetings_dir: destination, credentials_path: credentials)

      assert_equal destination, config.meetings_dir
      assert_equal credentials, config.credentials_path
      assert config.credentials_valid?
      assert File.directory?(config.raw_dir)
      assert_equal 0o600, File.stat(config.settings_path).mode & 0o777
    end
  end

  def test_rejects_invalid_credentials
    with_tmpdir do |directory|
      path = File.join(directory, "credentials.json")
      File.write(path, "{}")

      error = assert_raises(MeetVault::ConfigurationError) do
        build_config(directory).configure(credentials_path: path)
      end

      assert_match(/OAuth desktop credentials/, error.message)
    end
  end

  def test_environment_destination_wins_over_saved_setting
    with_tmpdir do |directory|
      config = build_config(directory, env: {
        "MEET_VAULT_DIRECTORY" => File.join(directory, "Meetings")
      })
      saved = File.join(directory, "Saved")
      config.configure(meetings_dir: saved)

      assert_equal File.join(directory, "Meetings"), config.meetings_dir
    end
  end
end
