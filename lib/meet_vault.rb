# frozen_string_literal: true

require_relative "meet_vault/config"
require_relative "meet_vault/token_store"
require_relative "meet_vault/oauth"
require_relative "meet_vault/http_transport"
require_relative "meet_vault/meet_client"
require_relative "meet_vault/transcript_normalizer"
require_relative "meet_vault/archive"
require_relative "meet_vault/state_store"
require_relative "meet_vault/markdown_renderer"
require_relative "meet_vault/synchronizer"
require_relative "meet_vault/time_parser"
require_relative "meet_vault/cli"

module MeetVault
  VERSION = File.read(File.expand_path("../VERSION", __dir__), encoding: "UTF-8").strip.freeze

  class Error < StandardError; end
  class ConfigurationError < Error; end
  class AuthenticationError < Error; end
  class APIError < Error
    attr_reader :status

    def initialize(message, status: nil)
      @status = status
      super(message)
    end
  end
end

