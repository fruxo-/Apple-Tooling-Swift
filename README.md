# Apple Tooling (Swift)

Standalone Swift Package Manager command-line tools for exporting, searching or
backing up Apple app data. Each executable has its own package manifest and can
be built, installed, archived, and released independently.

| Tool | Package | What it does |
| --- | --- | --- |
| `whatsapp-exporter` | [WhatsApp](./WhatsApp/README.md) | Exports WhatsApp chats; message statistics and topics. |
| `messages-exporter` | [Messages](./Messages/README.md) | Exports Messages conversations; message statistics and topics. |
| `safari-tabs-backup` | [Safari](./Safari) | Incremental backup of Safari's tabs database. |
| `voice-memos-utils` | [VoiceMemos](./VoiceMemos/README.md) | Finds Voice Memos by date and title; start-time statistics and histogram. |
| `mail-utils` | [Mail](./Mail/README.md) | Lists and exports Mail conversations as Markdown or HTML. |

## Requirements

- macOS
- Swift 5.9 or newer (the Voice Memos package needs the Swift 6.0 toolchain, Xcode 16 or later)
- Full Disk Access for the terminal or process reading the app databases
- `rsync` for incremental Safari snapshot synchronization

## WhatsApp chat exporter

Exports WhatsApp chats to one UTF-8 text file per chat. If no database path is
given, the executable checks the standard WhatsApp Desktop locations and then
`./ChatStorage.sqlite`. It can also count messages per sender per day, week and
month (`--stats`) and extract the most-discussed topics of a chat (`--topics`).

More in its [README.md](./WhatsApp/README.md).

## Messages exporter

Exports macOS Messages conversations from `chat.db`, merging threads with the
same identifier. If no database path is given, the executable checks
`~/Library/Messages/chat.db` and then `./chat.db`. It accepts exactly the same
options as the WhatsApp exporter, including `--stats` and `--topics`.

More in its [README.md](./Messages/README.md).

## Safari tabs backup

Creates a consistent SQLite snapshot of Safari's tabs database, compares its
content (excluding volatile SQLite header counters) with the last successful
snapshot, and uses `rsync` to incrementally synchronize changed snapshots.
Defaults match the original script's locations under `~/Library`.

```sh
cd Safari
swift build -c release
.build/release/safari-tabs-backup --help
.build/release/safari-tabs-backup
```

Use `--database`, `--backup-dir`, `--snapshot-dir`, and `--log-dir` to override
the default paths. Each package is versioned independently in its own
`Package.swift`; release only the package you intend to distribute.

## Voice Memos utils

A small macOS command-line tool, `voice-memos-utils`, that finds Voice Memos
recordings by **date**, **date range** and a **boolean search over the title**,
and prints the paths of the matching audio files, one per line, which makes it
easy to script.

```console
$ voice-memos-utils --from 2026-10-01 --search 'meeting and (budget or roadmap)'
/Users/me/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings/20261003 091500-A1B2C3D4.m4a
/Users/me/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings/20261017 140200-E5F6A7B8.m4a
```

Add `--describe` to see each recording's description (the title you see, and can
edit, in Voice Memos) before its path:

```console
$ voice-memos-utils --from 2026-10-01 --search 'meeting and (budget or roadmap)' --describe
Description: Q4 budget meeting
Path: /Users/me/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings/20261003 091500-A1B2C3D4.m4a

Description: Roadmap meeting
Path: /Users/me/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings/20261017 140200-E5F6A7B8.m4a
```

Add `--stats` to find out at what time of day the matching recordings were
started (earliest, mean, P75, P95 and latest), and `--histogram` to plot all
start times as a text histogram:

```console
$ voice-memos-utils --search 'meeting' --stats --histogram --bin-minutes 60
Recordings:  137
Day starts:  00:00 (CET)

earliest     06:42
mean         13:17
P75          17:05
P95          21:48
latest       23:12

Start times, 60-minute bins (n=137)
06:00   3 | ███
07:00   9 | █████████████
08:00  26 | ████████████████████████████████████████
...
```

If you record around midnight, add `--day-start 04:00` (or another quiet hour)
so that late-evening and after-midnight recordings are not averaged into a
meaningless midday.

More in its [README.md](./VoiceMemos/README.md).

## Mail utils

A small macOS command-line tool, `mail-utils`, to slice and dice Mail
conversations for easy exporting to Markdown or HTML. `list` previews the
threads that would be exported, and `export` writes one file per thread.

```console
# Which threads exist?
mail-utils list --party alice@example.com --sort last

# Every thread you exchanged with alice@example.com in 2024
mail-utils export --party alice@example.com --from 2024-01-01 --to 2024-12-31 -o ~/Desktop/mail-2024

# Threads involving both addresses
mail-utils export --party alice@example.com --party bob@example.org
```

More in its [README.md](./Mail/README.md).