# frozen_string_literal: true

require_relative "test_helper"

class CLITest < Minitest::Test
  def test_help_and_version
    output = StringIO.new
    assert_equal 0, MeetVault::CLI.new(["help"], out: output, err: StringIO.new).run
    assert_includes output.string, "meet-vault sync"

    output = StringIO.new
    assert_equal 0, MeetVault::CLI.new(["version"], out: output, err: StringIO.new).run
    assert_equal "0.1.0\n", output.string
  end

  def test_setup_can_run_before_google_credentials_exist
    with_tmpdir do |directory|
      output = StringIO.new
      config = build_config(directory)

      result = MeetVault::CLI.new(["setup"], out: output, err: StringIO.new, config: config).run

      assert_equal 0, result
      assert_includes output.string, "Add Google credentials later"
      assert File.directory?(config.meetings_dir)
    end
  end

  def test_time_parser_accepts_relative_and_absolute_values
    now = Time.utc(2026, 7, 29, 12)
    assert_equal Time.utc(2026, 7, 22, 12), MeetVault::TimeParser.since("7d", now: now)
    assert_equal Time.utc(2026, 7, 1), MeetVault::TimeParser.since("2026-07-01T00:00:00Z", now: now)
    assert_raises(ArgumentError) { MeetVault::TimeParser.since("yesterday", now: now) }
  end
end
