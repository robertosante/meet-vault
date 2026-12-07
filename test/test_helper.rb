# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "json"
require "minitest/autorun"
require "stringio"
require "tmpdir"
require "meet_vault"

module TestHelpers
  def fixture(name)
    JSON.parse(File.read(File.join(__dir__, "fixtures", name), encoding: "UTF-8"))
  end

  def with_tmpdir
    Dir.mktmpdir("meet-vault-test") { |directory| yield directory }
  end

  def build_config(directory, env: {})
    MeetVault::Config.new(
      home: directory,
      env: {
        "MEET_VAULT_CONFIG_PATH" => File.join(directory, "config.json"),
        "MEET_VAULT_TOKEN_PATH" => File.join(directory, "token.json")
      }.merge(env)
    )
  end
end

class Minitest::Test
  include TestHelpers
end
