# frozen_string_literal: true

require_relative "test_helper"

class MeetClientTest < Minitest::Test
  FakeCredentials = Struct.new(:calls) do
    def apply!(metadata)
      self.calls ||= 0
      self.calls += 1
      metadata["Authorization"] = "Bearer test-token"
    end
  end

  class FakeTransport
    attr_reader :requests

    def initialize(responses)
      @responses = responses
      @requests = []
    end

    def get(uri, headers)
      @requests << [uri, headers]
      @responses.shift || raise("No fake response available")
    end
  end

  def response(status, payload)
    MeetVault::HTTPTransport::Response.new(status: status, body: JSON.generate(payload))
  end

  def test_paginates_conference_records_and_sends_bearer_token
    transport = FakeTransport.new([
      response(200, "conferenceRecords" => [{ "name" => "conferenceRecords/one" }], "nextPageToken" => "next"),
      response(200, "conferenceRecords" => [{ "name" => "conferenceRecords/two" }])
    ])
    credentials = FakeCredentials.new(0)
    client = MeetVault::MeetClient.new(credentials: credentials, transport: transport)

    records = client.list_conference_records(since: Time.utc(2026, 7, 1))

    assert_equal %w[conferenceRecords/one conferenceRecords/two], records.map { |record| record["name"] }
    assert_equal 2, credentials.calls
    assert_equal "Bearer test-token", transport.requests.first[1]["Authorization"]
    assert_includes transport.requests.last[0].query, "pageToken=next"
    assert_includes URI.decode_www_form(transport.requests.first[0].query).to_h.fetch("filter"), "2026-07-01"
  end

  def test_retries_transient_errors
    waits = []
    transport = FakeTransport.new([
      response(429, "error" => { "message" => "Slow down" }),
      response(200, "transcripts" => [])
    ])
    client = MeetVault::MeetClient.new(
      credentials: FakeCredentials.new(0),
      transport: transport,
      sleeper: ->(seconds) { waits << seconds }
    )

    assert_empty client.list_transcripts("conferenceRecords/one")
    assert_equal [1], waits
  end

  def test_raises_actionable_authentication_error
    transport = FakeTransport.new([response(403, "error" => { "message" => "Permission denied" })])
    client = MeetVault::MeetClient.new(credentials: FakeCredentials.new(0), transport: transport)

    error = assert_raises(MeetVault::AuthenticationError) do
      client.list_participants("conferenceRecords/one")
    end

    assert_match(/Permission denied/, error.message)
  end
end

