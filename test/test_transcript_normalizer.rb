# frozen_string_literal: true

require_relative "test_helper"

class TranscriptNormalizerTest < Minitest::Test
  def test_resolves_speakers_and_orders_entries
    bundle = fixture("meet_api_bundle.json")

    meeting = MeetVault::TranscriptNormalizer.new.normalize(
      conference: bundle.fetch("conference"),
      space: bundle.fetch("space"),
      transcripts: bundle.fetch("transcripts"),
      entries: bundle.fetch("entries"),
      participants: bundle.fetch("participants")
    )

    assert_equal "meet_conf_abc123", meeting["id"]
    assert_equal "Google Meet abc-defg-hij", meeting["title"]
    assert_equal ["Ana Pérez", "Roberto Santelices"], meeting["participants"]
    assert_equal ["Roberto Santelices", "Ana Pérez"], meeting["captions"].map { |caption| caption["speaker"] }
    assert_equal [10_000, 72_000], meeting["captions"].map { |caption| caption["start_ms"] }
    assert_equal "en-US", meeting["language"]
  end

  def test_uses_unknown_for_missing_participant
    bundle = fixture("meet_api_bundle.json")
    bundle.fetch("entries").first["participant"] = "conferenceRecords/conf_abc123/participants/missing"

    meeting = MeetVault::TranscriptNormalizer.new.normalize(
      conference: bundle.fetch("conference"),
      space: bundle.fetch("space"),
      transcripts: bundle.fetch("transcripts"),
      entries: bundle.fetch("entries"),
      participants: bundle.fetch("participants")
    )

    assert_includes meeting["captions"].map { |caption| caption["speaker"] }, "Unknown"
    refute_includes meeting["participants"], "Unknown"
  end
end
