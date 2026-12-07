# frozen_string_literal: true

require "json"
require "time"
require "uri"

module MeetVault
  class MeetClient
    BASE_URL = "https://meet.googleapis.com/v2/"
    RETRYABLE_STATUSES = [429, 500, 502, 503, 504].freeze

    def initialize(credentials:, transport: HTTPTransport.new, sleeper: Kernel.method(:sleep), max_retries: 3)
      @credentials = credentials
      @transport = transport
      @sleeper = sleeper
      @max_retries = max_retries
    end

    def list_conference_records(since:)
      filter = %(start_time>="#{since.utc.iso8601}")
      paginate("conferenceRecords", "conferenceRecords", pageSize: 100, filter: filter)
    end

    def get_space(space_name)
      get_json(space_name, {})
    end

    def list_transcripts(conference_name)
      paginate("#{conference_name}/transcripts", "transcripts", pageSize: 100)
    end

    def list_transcript_entries(transcript_name)
      paginate("#{transcript_name}/entries", "transcriptEntries", pageSize: 100)
    end

    def list_participants(conference_name)
      paginate("#{conference_name}/participants", "participants", pageSize: 250)
    end

    private

    def paginate(path, collection_key, params)
      results = []
      token = nil

      loop do
        page_params = params.dup
        page_params[:pageToken] = token if token
        payload = get_json(path, page_params)
        results.concat(Array(payload[collection_key]))
        token = payload["nextPageToken"]
        break if token.to_s.empty?
      end

      results
    end

    def get_json(path, params)
      uri = URI.join(BASE_URL, path)
      uri.query = URI.encode_www_form(params)
      attempts = 0

      loop do
        response = @transport.get(uri, authorization_headers)
        return JSON.parse(response.body) if response.status.between?(200, 299)

        if RETRYABLE_STATUSES.include?(response.status) && attempts < @max_retries
          @sleeper.call(2**attempts)
          attempts += 1
          next
        end

        raise_api_error(response)
      end
    rescue JSON::ParserError => error
      raise APIError.new("Google Meet returned invalid JSON: #{error.message}")
    end

    def authorization_headers
      metadata = {}
      @credentials.apply!(metadata)
      metadata.merge("Accept" => "application/json", "User-Agent" => "nn-meet-vault/#{MeetVault::VERSION}")
    rescue StandardError => error
      raise AuthenticationError, "Google authorization could not be refreshed: #{error.message}"
    end

    def raise_api_error(response)
      message = begin
        JSON.parse(response.body).dig("error", "message")
      rescue JSON::ParserError
        nil
      end
      message = response.body.to_s.strip if message.to_s.empty?
      message = "Google Meet request failed" if message.empty?

      if [401, 403].include?(response.status)
        raise AuthenticationError, "#{message} (HTTP #{response.status})"
      end

      raise APIError.new("#{message} (HTTP #{response.status})", status: response.status)
    end
  end
end
