# frozen_string_literal: true

require_relative "test_helper"

class SynchronizerTest < Minitest::Test
  class FakeClient
    attr_reader :bundle

    def initialize(bundle)
      @bundle = bundle
    end

    def list_conference_records(since:)
      raise "since is required" unless since
      [bundle.fetch("conference")]
    end

    def list_transcripts(_conference_name)
      bundle.fetch("transcripts")
    end

    def get_space(_space_name)
      bundle.fetch("space")
    end

    def list_transcript_entries(_transcript_name)
      bundle.fetch("entries")
    end

    def list_participants(_conference_name)
      bundle.fetch("participants")
    end
  end

  def test_imports_once_and_protects_user_note_if_source_changes
    with_tmpdir do |directory|
      bundle = fixture("meet_api_bundle.json")
      client = FakeClient.new(bundle)
      output = StringIO.new
      service, state = build_service(directory, client, output)

      first = service.sync(since: Time.utc(2026, 7, 1))
      assert_equal 1, first.imported.length
      note_path = first.imported.first
      assert File.file?(note_path)
      assert File.file?(state.entry("conferenceRecords/conf_abc123").fetch("raw_path"))

      second = service.sync(since: Time.utc(2026, 7, 1))
      assert_equal ["conferenceRecords/conf_abc123"], second.skipped

      File.open(note_path, "a") { |file| file.puts("My private notes") }
      bundle.fetch("entries").last["text"] = "Updated by Google."
      changed = service.sync(since: Time.utc(2026, 7, 1))
      assert_equal ["conferenceRecords/conf_abc123"], changed.conflicts
      assert_includes File.read(note_path), "My private notes"

      forced = service.sync(since: Time.utc(2026, 7, 1), force: true)
      assert_equal [note_path], forced.imported
      assert_includes File.read(note_path), "Updated by Google."
      refute_includes File.read(note_path), "My private notes"
    end
  end

  def test_marks_active_conference_as_pending
    with_tmpdir do |directory|
      bundle = fixture("meet_api_bundle.json")
      bundle.fetch("conference").delete("endTime")
      service, = build_service(directory, FakeClient.new(bundle), StringIO.new)

      result = service.sync(since: Time.utc(2026, 7, 1))

      assert_equal ["conferenceRecords/conf_abc123"], result.pending
      assert_empty result.imported
    end
  end

  def test_protects_a_matching_note_even_if_state_is_missing
    with_tmpdir do |directory|
      bundle = fixture("meet_api_bundle.json")
      client = FakeClient.new(bundle)
      service, = build_service(directory, client, StringIO.new)
      meeting = MeetVault::TranscriptNormalizer.new.normalize(
        conference: bundle.fetch("conference"),
        space: bundle.fetch("space"),
        transcripts: bundle.fetch("transcripts"),
        entries: bundle.fetch("entries"),
        participants: bundle.fetch("participants")
      )
      renderer = MeetVault::MarkdownRenderer.new(meetings_dir: File.join(directory, "Meetings"))
      path = renderer.path_for(meeting)
      File.write(path, "hand-written note\n")

      result = service.sync(since: Time.utc(2026, 7, 1))

      assert_equal ["conferenceRecords/conf_abc123"], result.conflicts
      assert_equal "hand-written note\n", File.read(path)
    end
  end

  private

  def build_service(directory, client, output)
    meetings_dir = File.join(directory, "Meetings")
    raw_dir = File.join(meetings_dir, ".meet-vault", "raw")
    state = MeetVault::StateStore.new(path: File.join(meetings_dir, ".meet-vault", "state.json"))
    service = MeetVault::Synchronizer.new(
      client: client,
      normalizer: MeetVault::TranscriptNormalizer.new,
      archive: MeetVault::Archive.new(raw_dir: raw_dir),
      renderer: MeetVault::MarkdownRenderer.new(meetings_dir: meetings_dir),
      state_store: state,
      out: output
    )
    [service, state]
  end
end
