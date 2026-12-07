# frozen_string_literal: true

require "cgi"
require "securerandom"
require "socket"
require "timeout"
require "uri"

module MeetVault
  class OAuth
    SCOPE = "https://www.googleapis.com/auth/meetings.space.readonly"
    USER_ID = "default"
    CALLBACK_PATH = "/oauth2callback"

    def initialize(config:, out: $stdout, opener: nil, timeout_seconds: 180)
      @config = config
      @out = out
      @opener = opener || method(:open_browser)
      @timeout_seconds = timeout_seconds
    end

    def authorized?
      return false unless configured?

      !authorizer(callback_uri: "http://127.0.0.1#{CALLBACK_PATH}").get_credentials(USER_ID, SCOPE).nil?
    rescue StandardError
      false
    end

    def credentials
      ensure_configured!
      value = authorizer(callback_uri: "http://127.0.0.1#{CALLBACK_PATH}").get_credentials(USER_ID, SCOPE)
      raise AuthenticationError, "Google is not authorized. Run `meet-vault auth` first." unless value

      value
    end

    def authorize!
      ensure_configured!
      server = TCPServer.new("127.0.0.1", 0)
      callback_uri = "http://127.0.0.1:#{server.addr[1]}#{CALLBACK_PATH}"
      state = SecureRandom.hex(24)
      verifier = user_authorizer_class.generate_code_verifier
      auth = authorizer(callback_uri: callback_uri, code_verifier: verifier)
      url = auth.get_authorization_url(state: state, additional_parameters: { prompt: "consent" })

      @out.puts("Opening Google authorization in your browser...")
      @out.puts(url)
      @opener.call(url)
      params = wait_for_callback(server, state)
      credentials = auth.get_and_store_credentials_from_code(
        user_id: USER_ID,
        code: params.fetch("code"),
        base_url: callback_uri
      )
      File.chmod(0o600, @config.token_path) if File.file?(@config.token_path)
      credentials
    ensure
      server&.close
    end

    def revoke!
      return false unless configured? && File.file?(@config.token_path)

      authorizer(callback_uri: "http://127.0.0.1#{CALLBACK_PATH}").revoke_authorization(USER_ID)
      true
    end

    private

    def configured?
      @config.credentials_path && File.file?(@config.credentials_path)
    end

    def ensure_configured!
      return if configured?

      raise ConfigurationError,
        "Google OAuth credentials are missing. Run `meet-vault setup --credentials /path/to/credentials.json`."
    end

    def authorizer(callback_uri:, code_verifier: nil)
      require_googleauth!
      client_id = Google::Auth::ClientId.from_file(@config.credentials_path)
      Google::Auth::UserAuthorizer.new(
        client_id,
        SCOPE,
        TokenStore.new(@config.token_path),
        callback_uri: callback_uri,
        code_verifier: code_verifier
      )
    end

    def user_authorizer_class
      require_googleauth!
      Google::Auth::UserAuthorizer
    end

    def require_googleauth!
      require "googleauth"
      require "googleauth/client_id"
    rescue LoadError
      raise ConfigurationError, "The googleauth gem is missing. Run `bundle install`."
    end

    def wait_for_callback(server, expected_state)
      socket = Timeout.timeout(@timeout_seconds) { server.accept }
      request_line = socket.gets.to_s
      while (header = socket.gets)
        break if header.strip.empty?
      end
      target = request_line.split(" ", 3)[1]
      params = target ? URI.decode_www_form(URI(target).query.to_s).to_h : {}

      if params["state"] != expected_state
        respond(socket, 400, "Authorization could not be verified.")
        raise AuthenticationError, "OAuth state did not match"
      end
      if params["error"]
        respond(socket, 400, "Authorization was not granted. You can close this tab.")
        raise AuthenticationError, "Google authorization failed: #{params["error"]}"
      end
      unless params["code"]
        respond(socket, 400, "Google did not return an authorization code.")
        raise AuthenticationError, "Google did not return an authorization code"
      end

      respond(socket, 200, "Meet Vault is connected. You can close this tab and return to the terminal.")
      params
    rescue Timeout::Error
      raise AuthenticationError, "Timed out waiting for Google authorization"
    ensure
      socket&.close
    end

    def respond(socket, status, message)
      body = <<~HTML
        <!doctype html><meta charset="utf-8"><title>Meet Vault</title>
        <style>body{font:16px system-ui;max-width:38rem;margin:12vh auto;padding:2rem;color:#202124}h1{font-size:1.5rem}</style>
        <h1>Meet Vault</h1><p>#{CGI.escapeHTML(message)}</p>
      HTML
      reason = status == 200 ? "OK" : "Bad Request"
      socket.write("HTTP/1.1 #{status} #{reason}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
    end

    def open_browser(url)
      command = if RUBY_PLATFORM.include?("darwin")
        ["open", url]
      elsif RUBY_PLATFORM.match?(/linux/)
        ["xdg-open", url]
      end
      return false unless command

      pid = Process.spawn(*command, out: File::NULL, err: File::NULL)
      Process.detach(pid)
      true
    rescue SystemCallError
      false
    end
  end
end
