# frozen_string_literal: true

require_relative "test_helper"

class MarkdownRendererTest < Minitest::Test
  def test_writes_obsidian_ready_markdown
    with_tmpdir do |directory|
      bundle = fixture("meet_api_bundle.json")
      meeting = MeetVault::TranscriptNormalizer.new.normalize(
        conference: bundle.fetch("conference"),
        space: bundle.fetch("space"),
        transcripts: bundle.fetch("transcripts"),
        entries: bundle.fetch("entries"),
        participants: bundle.fetch("participants")
      )
      renderer = MeetVault::MarkdownRenderer.new(meetings_dir: directory)

      path = renderer.render(meeting, raw_relative_path: ".meet-vault/raw/meet_conf_abc123.json")
      markdown = File.read(path, encoding: "UTF-8")

      assert_match(/source: google-meet-api/, markdown)
      assert_match(/- "\[\[Ana Pérez\]\]"/, markdown)
      assert_match(/### 00:00:10 — Roberto Santelices/, markdown)
      assert_match(/### 00:01:12 — Ana Pérez/, markdown)
      assert_match(/## Summary/, markdown)
      assert_match(/## Action items/, markdown)
      assert_equal 0o600, File.stat(path).mode & 0o777
    end
  end
end
