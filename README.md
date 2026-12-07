# Meet Vault

Meet Vault archives official Google Meet transcripts as plain Markdown. You can join a call from Android, turn on Meet's transcript, and sync the finished meeting to an Obsidian vault from your computer later.

It does not record audio, inspect the Meet screen, run a meeting bot, or send transcripts to an LLM. The source is the transcript that Google Meet generates for the meeting.

## What works

- Google OAuth for a local command-line application
- discovery of recent, completed Meet conferences
- transcript and participant download through Meet REST API v2
- speaker names, timestamps, and multiple transcript sessions
- configurable Markdown destination
- raw JSON archive next to the generated notes
- idempotent syncs
- protection for existing notes when the upstream transcript changes

Meet Vault currently runs on macOS and Linux. It is useful for meetings attended from Android, but it is not itself an Android app.

## Requirements

- Ruby 3.2 or newer
- a Google Workspace account that can create Meet transcripts
- a Google Cloud OAuth desktop client
- consent from the people whose meeting transcript you retain

Google keeps conference records and structured transcript entries for 30 days after a meeting ends. Sync regularly if the transcript matters.

Google documents the supported Workspace editions and the Android control in [Use transcripts with Google Meet](https://support.google.com/meet/answer/12849897?co=GENIE.Platform%3DAndroid&hl=en).

## Install

Clone the repository, then run:

```sh
chmod +x bin/setup bin/meet-vault
bin/setup
bin/meet-vault setup --directory ~/Documents/Note-Taker/Meetings
```

The repository includes a `mise` Ruby configuration. If mise asks, approve it once with `mise trust`; the command wrappers also use an installed mise automatically when macOS selects its older system Ruby.

You can run `setup` before creating Google credentials. The default destination is `~/Documents/Note-Taker/Meetings`.

## Connect Google later

The repository does not contain a shared client ID. Each developer supplies credentials from their own Google Cloud project.

When you are ready:

1. Create or select a project in Google Cloud Console.
2. Enable [Google Meet REST API](https://console.cloud.google.com/apis/library/meet.googleapis.com).
3. Configure the Google Auth consent screen.
4. Create an OAuth client with application type **Desktop app**.
5. Download the JSON file.
6. Point Meet Vault to the file and authorize it:

```sh
bin/meet-vault config --credentials ~/Downloads/client_secret_….json
bin/meet-vault auth
bin/meet-vault doctor
```

Meet Vault asks only for `meetings.space.readonly`. It reads Meet conference metadata, participants, and transcript entries. It does not request general access to Google Drive.

Google's [Meet authorization guide](https://developers.google.com/workspace/meet/api/guides/authenticate-authorize) describes this scope and its review category.

OAuth tokens are stored locally with user-only permissions. The downloaded credentials file and token files are ignored if they are placed at the repository root, but keeping credentials outside the repository is safer.

## Use it with Android

In the Google Meet Android app:

1. Join the meeting.
2. Open **More → Tools → Transcribe**.
3. Start the transcript and leave it enabled.
4. End or leave the meeting normally.

After Google finishes generating the transcript, run on your computer:

```sh
bin/meet-vault sync
```

The first sync looks back 29 days. You can narrow the window:

```sh
bin/meet-vault sync --since 7d
bin/meet-vault sync --since 2026-07-01T00:00:00Z
```

Run `bin/meet-vault list` to see imported meetings.

## Files

The selected folder looks like this:

```text
Meetings/
├── 2026-07-29 1000 - Google Meet abc-defg-hij - conf_abc.md
└── .meet-vault/
    ├── state.json
    └── raw/
        └── meet_conf_abc123.json
```

The raw response is retained so the note can be rebuilt without downloading the transcript again. Both raw data and generated Markdown contain private meeting information; do not commit this directory to a public repository.

Each note contains Obsidian-friendly frontmatter, participants, a timestamped transcript, and empty sections for a summary, decisions, and action items.

## Existing notes are protected

Repeating `sync` does not duplicate a meeting or replace an unchanged note. If Google returns different source data after a note has already been created, Meet Vault updates the raw archive but leaves the Markdown alone.

After reviewing the situation, you can replace the generated note explicitly:

```sh
bin/meet-vault sync --force
```

`--force` replaces the complete Markdown file, including anything you added manually.

## Configuration

```sh
bin/meet-vault config
bin/meet-vault config --directory /path/to/your/vault/Meetings
bin/meet-vault config --credentials /path/to/credentials.json
```

Environment variables are also supported:

- `MEET_VAULT_DIRECTORY`
- `MEET_VAULT_CONFIG_PATH`
- `MEET_VAULT_TOKEN_PATH`
- `GOOGLE_OAUTH_CREDENTIALS`

On macOS, configuration and OAuth tokens normally live in `~/Library/Application Support/Meet Vault`.

## Development

```sh
bundle install
rake test
```

Tests use anonymized API fixtures and do not require a Google account or network access.

## Current limits

- A meeting must have the official transcript enabled. Live captions alone do not create an API artifact.
- The Meet API does not expose the Calendar event title in a conference record, so filenames use the date and Meet code.
- Sync is manual in this MVP. A macOS LaunchAgent and Calendar title enrichment can be added later.
- Public OAuth distribution may require Google verification because the Meet read scope is sensitive.

## License

Apache License 2.0. See [LICENSE](LICENSE).
