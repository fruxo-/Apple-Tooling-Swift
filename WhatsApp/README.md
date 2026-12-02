# whatsapp-exporter

A small, dependency-free macOS command-line tool (Swift) that reads the local WhatsApp
`ChatStorage.sqlite` database and can:

1. **Export** every chat to a readable, one-file-per-chat text transcript.
2. **Copy the media** (photos, and optionally video, audio and more) of those chats next to the transcripts (`--media`).
3. **Count messages** per sender per day, ISO week and month (`--stats`).
4. **Extract the main topics** of a conversation, with who talks about them and when (`--topics`).

Everything runs locally. The tool never touches the network, never modifies your WhatsApp data,
and the topic extraction uses Apple's on-device NaturalLanguage framework (no cloud, no model download).

---

## Contents

- [Requirements](#requirements)
- [Build and install](#build-and-install)
- [Where the database lives](#where-the-database-lives)
- [Quick start](#quick-start)
- [Command-line reference](#command-line-reference)
- [Shared CLI with messages-exporter](#shared-cli-with-messages-exporter)
- [Selecting a chat with `--party`](#selecting-a-chat-with---party)
- [Export mode](#export-mode)
- [Media export (`--media`)](#media-export---media)
- [Statistics mode (`--stats`)](#statistics-mode---stats)
- [Topic mode (`--topics`)](#topic-mode---topics)
- [Time zones](#time-zones)
- [Privacy and safety](#privacy-and-safety)
- [Troubleshooting](#troubleshooting)
- [Project layout and internals](#project-layout-and-internals)
- [Known limitations](#known-limitations)
- [Ideas for future work](#ideas-for-future-work)

---

## Requirements

| Item | Requirement |
| --- | --- |
| OS | macOS 13 (Ventura) or later |
| Hardware | Intel **and** Apple silicon Macs |
| Toolchain | Swift 5.9+ (Xcode or the Command Line Tools) |
| Libraries | System `sqlite3` and the built-in `NaturalLanguage` framework. No third-party packages. |

`--topics` relies on NaturalLanguage language models that ship with macOS. Which languages have
part-of-speech and lemmatization models depends on your macOS version; the tool checks this at
runtime and prints a warning on stderr when something is missing (see [Troubleshooting](#troubleshooting)).

## Build and install

```bash
cd WhatsApp
swift build -c release
```

The binary is produced at `.build/release/whatsapp-exporter`. To use it from anywhere:

```bash
sudo cp .build/release/whatsapp-exporter /usr/local/bin/
whatsapp-exporter --help
```

Or run it without installing: `swift run whatsapp-exporter --stats --party "Ana"`.

## Where the database lives

If you don't pass a database path, the tool looks, in order, for:

1. `~/Library/Group Containers/group.net.whatsapp.WhatsApp.shared/ChatStorage.sqlite`
2. `~/Library/Group Containers/group.net.whatsapp.WhatsApp/ChatStorage.sqlite`
3. `./ChatStorage.sqlite` (current directory)

You can also pass any `ChatStorage.sqlite` path explicitly, for example a copy extracted from a
backup that uses the same Core Data schema.

The media files (used by [`--media`](#media-export---media)) live in the same container, under
`Message/Media/`, e.g.
`~/Library/Group Containers/group.net.whatsapp.WhatsApp.shared/Message/Media/<jid>/9/1/<uuid>.jpg`.

**macOS privacy protection:** the WhatsApp group container is protected. If you see
`Operation not permitted`, grant your terminal app **Full Disk Access**
(System Settings > Privacy & Security > Full Disk Access), then restart the terminal.

## Quick start

```bash
# Export all chats to ./whatsapp_export/ (newest message first)
whatsapp-exporter

# Same, but oldest message first, with "Marco" as the label for your own messages
whatsapp-exporter --oldest-first --me Marco

# Export one chat together with its photos
whatsapp-exporter --party "Ana" --media

# Export every chat with all its media (photos, video, audio, documents, GIFs, stickers)
whatsapp-exporter --media all

# Message counts per sender (daily / weekly / monthly) for one chat
whatsapp-exporter --stats --party "Ana"

# The 20 most-discussed topics of one chat
whatsapp-exporter --topics 20 --party "Ana"

# Stats and topics together, saved to a file (reports go to stdout)
whatsapp-exporter --stats --topics --party "Ana" > ana-report.txt
```

## Command-line reference

```
whatsapp-exporter [DB] [-o|--output DIR] [--me NAME] [--oldest-first] [--utc]
                  [--include-status] [--party NAME] [--stats]
                  [--topics [N]] [--lang CODE] [--ignore WORD,WORD,...]
                  [--media [images|all]] [--media-root DIR]
```

| Option | Description |
| --- | --- |
| `DB` | Path to `ChatStorage.sqlite`. Auto-detected if omitted (see above). |
| `-o`, `--output DIR` | Output directory for the export (default `./whatsapp_export`). `--out` is accepted as an alias. Ignored with `--stats` / `--topics`. |
| `--me NAME` | Label for your own messages in exports and reports (default `Me`). |
| `--oldest-first` | Export messages oldest to newest. The default is **newest first**. Affects the export only. |
| `--utc` | Use UTC instead of local time, both for timestamps and for day/week/month boundaries. |
| `--include-status` | Include status/broadcast pseudo-chats (skipped by default). WhatsApp only: `messages-exporter` accepts and ignores it. |
| `--party NAME` | Process only one chat. Matches the chat name, phone number or JID (the chat ID). See [below](#selecting-a-chat-with---party). Works with and without `--stats`. |
| `--stats` | Print message counts per sender per day, ISO week and month instead of exporting. Covers every chat unless `--party` is given. |
| `--topics [N]` | Print the `N` (default 15) most-discussed topics of one chat. **Requires `--party`.** |
| `--lang CODE` | Language of the chat for `--topics`, e.g. `it`, `en`, `es` (default: auto-detect). |
| `--ignore W1,W2,...` | Comma-separated nouns to exclude from `--topics` (case- and accent-insensitive). |
| `--media [images\|all]` | Copy the media files of each exported chat into a folder next to its transcript, and make the transcript point at the copies. `images` (the default when the value is omitted) copies photos only; `all` also copies video, audio, documents, GIFs and stickers. See [Media export](#media-export---media). Ignored with `--stats` / `--topics`. WhatsApp only for now (see [Shared CLI](#shared-cli-with-messages-exporter)). |
| `--media-root DIR` | The folder that contains WhatsApp's `Media` directory. Default: the `Message` folder next to the database. Needs `--media`. |
| `-h`, `--help` | Show usage. |

Notes:

- `--stats` and `--topics` can be combined; the stats report is printed first.
- In `--stats` / `--topics` mode the report goes to **stdout** and the `Reading: ...` line goes to
  **stderr**, so redirecting (`> file.txt`) captures a clean report.
- Errors are printed to stderr as `error: ...` and the exit status is `1`.
- `--media` takes an optional value. Only the exact words `images` and `all` are read as its value;
  anything else after it is parsed as the next option (or as the database path).

## Shared CLI with messages-exporter

`whatsapp-exporter` and its sibling `messages-exporter` (Apple Messages / iMessage) accept
**the same options**, with the same meaning and the same help text (apart from the program
name, the source database and the default output directory). Commands therefore transfer 1:1:

```bash
whatsapp-exporter --stats --party "Ana" --utc
messages-exporter --stats --party "+39 333 123 4567" --utc
```

> **Exception:** `--media` and `--media-root` currently exist **only in `whatsapp-exporter`**.
> `messages-exporter` does not accept them yet, so the two CLIs are not identical until the same
> change is made there (see [Adding a new mode](#adding-a-new-mode)).

Differences that come from the data, not from the options:

| | whatsapp-exporter | messages-exporter |
| --- | --- | --- |
| Source database | `ChatStorage.sqlite` | `chat.db` |
| Chat names | contact names from WhatsApp | numbers, e-mails and group names only (no Contacts lookup) |
| `--include-status` | includes status pseudo-chats | accepted, no effect |
| `--media`, `--media-root` | copy media files | not available yet |
| Transcript layout | header with `JID`/`Range`, day separators, one line per message | header with participants, blank-line-separated messages |
| `--party` ID | JID / phone number | chat identifier / phone number / e-mail |

## Selecting a chat with `--party`

`--party NAME` always resolves to **exactly one** chat:

1. Matching ignores case, accents and width differences (`ana lopez` matches `Ana López`).
2. A chat matches if `NAME` equals (or, in the fallback step, is contained in) its **title**, its
   **JID** (e.g. `34600111222@s.whatsapp.net`, or a group's `120363...@g.us`) or the **phone
   number** part of the JID. Phone numbers can be typed with spaces, `+`, dashes or parentheses:
   `"+34 600 11 22 33"` works.
3. An **exact** match wins. If there is none, a **partial** match is accepted only if it is unique.
4. If several chats match, the tool lists them (with their JIDs) and asks you to be more specific:

   ```
   error: 'Ana' matches 2 chats:
     - Ana López  [34600111222@s.whatsapp.net]
     - Ana Ruiz  [34600333444@s.whatsapp.net]
   Use a longer name, the phone number, or the full JID to pick one.
   ```

Two chats with the same title can always be told apart by JID or phone number.

## Export mode

Run with no mode flag to write one UTF-8 text file per chat:

```bash
whatsapp-exporter                       # auto-detect DB, write to ./whatsapp_export, newest first
whatsapp-exporter ~/ChatStorage.sqlite -o ~/Desktop/chats --utc
whatsapp-exporter --party "Family"      # export just one chat
whatsapp-exporter --oldest-first        # chronological transcripts
whatsapp-exporter --party "Family" --media   # transcript plus the chat's photos
```

Console output lists each file with its message count, then a summary:

```
   1234 msgs  Ana López [34600111222].txt
    876 msgs  Family [120363111].txt

Done: 2 chats, 2110 messages -> /Users/you/whatsapp_export
```

With `--media`, one more line follows the summary (see [Media export](#media-export---media)).

### File naming

`<chat title> [<JID user part>].txt`. Characters illegal in filenames are replaced with `_`,
names are capped in length, and a numeric suffix (`(2)`, `(3)`, ...) resolves any collision.
With `--media`, the copied files go into a sibling folder with the same name plus `_media`.

### Transcript format

```
Chat:      Ana López
JID:       34600111222@s.whatsapp.net
Type:      individual
Messages:  1234
Range:     2025-01-03 09:12:44 -> 2026-11-08 08:01:10 (CET)
Order:     newest first
Exported:  2026-11-08 12:00:00
========================================================================

--- 2025-01-04 ---
[2025-01-04 08:02:11] Ana López: Good morning!

--- 2025-01-03 ---
[2025-01-03 09:14:00] [System message] Messages and calls are end-to-end encrypted.
[2025-01-03 09:13:40] Me: [Image: 1.2 MB] Look at this (file: Media/...jpg) *
[2025-01-03 09:13:02] Ana López: Hi, how are you?
[2025-01-03 09:12:44] Me: Hello!
```

- Messages are listed **newest first** by default (as in the sample above); `--oldest-first`
  reverses this. The `Order:` header line says which one was used.
- A date separator is written whenever the day changes.
- A trailing ` *` marks a **starred** message.
- Multi-line messages are indented under their first line.
- System events (group changes, notices) are written without a sender, prefixed by their type label.
- Media is shown as a placeholder with details, followed by any caption and the local file path.
  Without `--media` that path is WhatsApp's own relative path (`Media/...`); with `--media` it is
  the path of the copy next to the transcript (see [Media export](#media-export---media)).

Media type labels: Image, Video (with duration), Audio (with duration), Contact (with name),
Location (as a Google Maps link), Document, Link, GIF, Sticker, Deleted message, System message,
System/group event. Unknown types appear as `[Type N]`.

Sender names are resolved in this order: the saved contact / partner name, the message's push
name (the name the person set for themselves), the profile push-name table, and finally the phone
number (`+34...`). Your own messages are labelled `Me`, or whatever you pass to `--me`.

## Media export (`--media`)

By default the transcript only mentions where WhatsApp keeps a media file. With `--media` the tool
also **copies** those files out of WhatsApp's container, so the export is self-contained.

```bash
whatsapp-exporter --party "Family" --media            # photos only
whatsapp-exporter --party "Family" --media images     # same, spelled out
whatsapp-exporter --media all -o ~/Desktop/chats      # everything, every chat
whatsapp-exporter ~/backup/ChatStorage.sqlite --media --media-root ~/backup/Message
```

### What is copied

| Mode | Message types copied |
| --- | --- |
| `--media` / `--media images` | Image |
| `--media all` | Image, Video, Audio, Document, GIF, Sticker |

Contacts, locations, links and system events have no file, so they are never copied. Each file is
copied once per message that references it.

### Where the files are found

WhatsApp stores a relative path for every media item, such as
`Media/14933668405282@lid/9/1/91163d17-2a1c-4556-8901-a3ec67c66df8.jpg`. The tool resolves it
against these folders, in order, and uses the first match:

1. `--media-root DIR`, if given. `DIR` is the folder that **contains** `Media/`.
2. Otherwise `Message/` next to the database, e.g.
   `~/Library/Group Containers/group.net.whatsapp.WhatsApp.shared/Message`.
3. Otherwise the database's own folder.

The lookup is based on the **original** database location, not on the temporary snapshot the tool
reads from. If you pass a copy of `ChatStorage.sqlite` taken from somewhere else, the media is
usually not beside it, so add `--media-root` pointing at the matching copy of the `Message` folder.
If none of the folders contains a `Media` directory, the tool warns on stderr and every file is
reported as missing.

### Output layout

```
whatsapp_export/
├── Ana López [34600111222].txt
├── Ana López [34600111222]_media/
│   ├── 2025-01-03_091340_48213.jpg
│   └── 2025-01-17_203015_49977.jpg
├── Family [120363111].txt
└── Family [120363111]_media/
    └── ...
```

- The folder name is the transcript's file name without `.txt`, plus `_media`. It is created only
  when the first file is actually copied.
- Files are named `<date>_<time>_<message id>.<extension>`. The timestamp is the message's, in local
  time (or UTC with `--utc`), so a directory listing is chronological. The message id keeps names
  unique. Messages without a valid date use `undated`.
- Each copy's creation and modification dates are set to the message's date.
- Re-running the export reuses files that are already there instead of copying them again. The
  output folder is not cleaned; delete it first if you want a fresh export.
- Originals are only read, never moved or changed.

### What the transcript shows

The `(file: ...)` text of a media message is rewritten to point at the copy, relative to the
transcript:

```
[2025-01-03 09:13:40] Me: [Image: 1.2 MB] Look at this (file: Ana López [34600111222]_media/2025-01-03_091340_48213.jpg) *
```

When there is nothing to copy, the transcript says why instead:

| Transcript text | Meaning |
| --- | --- |
| `(file not downloaded)` | The database has no local path: the media was never downloaded to this Mac. |
| `(file not on disk: Media/...)` | The path is known but the file isn't in any of the folders searched. |
| `(file copy failed: Media/...)` | The file exists but could not be copied (permissions, disk full, ...). |

### Summary line

After the usual `Done:` line:

```
Media: 312 copied, 0 already present, 41 not on disk
```

`not on disk` counts every wanted file that could not be found, including media that was never
downloaded. A `, N failed` part is added only when some copies failed.

### Things to know

- **Not everything is on disk.** WhatsApp Desktop doesn't download all media, and disappearing,
  expired or deleted media is gone. The tool never tries to re-download anything: that would
  need the network and WhatsApp's encryption keys, and it is deliberately out of scope.
- **Videos are big.** `--media all` can need a lot of space. Copies on the same APFS volume are
  usually cheap clones; copies to an external drive are full copies.
- **Formats are kept as they are.** Nothing is converted, so stickers stay `.webp`, voice notes
  stay in their original audio format, and so on.
- **The media folders are as sensitive as the transcripts.** See
  [Privacy and safety](#privacy-and-safety).

## Statistics mode (`--stats`)

Counts how many messages each sender wrote per **day**, per **ISO week** (Monday to Sunday,
labelled like `2026-W41 (2026-10-05)` with the Monday date) and per **month**.

```bash
whatsapp-exporter --stats --party "Family"
```

Illustrative output (names and numbers are made up):

```
Chat:      Family
JID:       120363-111@g.us
Type:      group
Messages:  412 from 4 senders (system events excluded)
Range:     2026-09-01 07:55:10 -> 2026-11-07 22:03:31 (CET)
========================================================================

Total per sender
----------------
Me          190   46.1%
Marta       122   29.6%
Paolo        70   17.0%
Luca         30    7.3%

Messages per month
------------------
Month    Me  Marta  Paolo  Luca  Total
2026-09  80     55     30    12    177
2026-10  95     60     32    15    202
2026-11  15      7      8     3     33
```

Behaviour worth knowing:

- Each section is a **table** (one row per period, one column per sender, `-` for zero) when the
  chat has up to **6 senders**. Larger groups would make the table too wide, so each period is
  printed as a short **list** of senders instead.
- Only periods with at least one message are listed.
- **Not counted:** system/group events (message types 6 and 10, which have no sender) and messages
  with no valid date (their number is reported in a `Note:` line).
- Deleted messages **are** counted (they were sent by someone).
- Without `--party`, every chat gets its own report, separated by blank lines. For long-lived chats
  the daily section can be long; redirect to a file or pipe through `less`.

## Topic mode (`--topics`)

Lists the topics most discussed in **one** chat, found entirely on-device.

```bash
whatsapp-exporter --topics --party "Ana"
whatsapp-exporter --topics 30 --party "Ana" --lang it --ignore cosa,volta,giorno,roba
```

### How topics are found

1. Only plain **text messages** are used (media, stickers, link-only messages and system events
   have no usable text). URLs are stripped and newlines collapsed.
2. The chat language is auto-detected from a sample of the messages (override with `--lang`).
3. Apple's `NLTagger` marks the **nouns** in every message and reduces them to their **base form**
   (lemma), so singular/plural or inflected forms count together.
4. Words shorter than 3 letters, words containing digits and anything in `--ignore` are dropped.
5. A noun becomes a topic if it appears in at least **5 messages**; a message counts **once** per
   noun. Topics are ranked by the number of messages that mention them.

### What each topic shows

Illustrative output:

```
Topics:    NaturalLanguage noun extraction, on-device | language: Italian (auto-detected)
Messages:  1180 text messages analysed (media, link-only and system messages skipped)
Range:     2025-01-03 -> 2026-11-07 (CET)
========================================================================
Top 15 topics: nouns found in the most messages (a message counts once per topic)

 1. lavoro  -  87 messages  |  2025-02-11 -> 2026-10-28  |  peak 2026-05 (14)
      Ana López 47 (54%), Me 40 (46%)
      e.g. [2026-05-12] Me: "Domani riunione con il cliente, devo preparare la presentazione e..."

 2. vacanza  -  41 messages  |  2025-06-02 -> 2026-08-20  |  peak 2025-07 (12)
      ...
```

- **Messages:** how many messages mention the topic.
- **Dates:** first and last mention.
- **Peak:** the month with the most mentions (count in brackets).
- **Parties:** who mentions it, with counts and share. Big groups show the top 5 senders and `+N more`.
- **Example:** the longest message mentioning the topic, truncated, so you can sanity-check it.

### Tuning the results

- **Generic words** ("cosa", "volta", "thing", "time") are the main source of noise. Hide them with
  `--ignore word1,word2,...`.
- **Length:** `--topics 40` for more, `--topics 8` for fewer.
- **Language:** if auto-detection picks the wrong language (chats mixing two languages are
  common), force it with `--lang`.
- The thresholds (minimum 5 messages per topic, 5 parties shown, 110-character examples) are
  constants in `TopicSettings` in `main.swift`.

## Time zones

By default all timestamps and day/week/month boundaries use your **local time zone**; the zone
abbreviation is printed in each report header. `--utc` switches everything to UTC, which is useful
for reproducible results across machines or when comparing chats from people in other zones.
Weeks follow the **ISO 8601** calendar (Monday-Sunday, week 1 contains the first Thursday), so a
week can belong to a different ISO year than its calendar year near January 1.

With `--media`, the same setting decides the timestamp in the copied files' names.

## Privacy and safety

- **Read-only.** The tool copies `ChatStorage.sqlite` (plus its `-wal` and `-shm` side files, if
  present, so recent messages are included) into a temporary directory, opens the **copy**
  read-only, and deletes the temporary directory when it exits. Your original database is only
  ever read by the file copy.
- **Media is copied, never moved.** With `--media`, files in WhatsApp's `Message/Media` folder are
  only read; the copies are written to the output directory.
- **Local only.** No network access is used anywhere. `--topics` uses on-device NaturalLanguage
  models, and `--media` never downloads anything.
- **Sensitive output.** Transcripts, stats and topic reports contain private conversations
  (including other people's messages), and the `_media` folders contain their photos, videos and
  voice notes. Store and share them accordingly.
- **Close WhatsApp for the most consistent snapshot** if you are exporting while it is syncing,
  although the WAL-aware copy normally handles an open app fine.

## Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| `Operation not permitted` | Grant your terminal **Full Disk Access** and restart it. |
| `could not auto-detect ChatStorage.sqlite` | Pass the database path explicitly as the first argument. |
| `table ZWACHATSESSION not found - is this a WhatsApp ChatStorage.sqlite?` | The file isn't a WhatsApp database, or the schema differs from the one this tool targets. |
| `no chat matches '...'` | Check the spelling, or try the phone number. A plain export (no `--party`) prints every chat title on the console. |
| `'...' matches N chats` | Be more specific: use the full name, the phone number or the JID. |
| `--topics works on a single chat: add --party NAME` | `--topics` needs exactly one chat. |
| `--media-root needs --media` | `--media-root` only makes sense together with `--media`. |
| `warning: no 'Media' folder found under ...` | The media isn't where the tool looked. Pass `--media-root` with the folder that contains `Media/` (by default `.../group.net.whatsapp.WhatsApp.shared/Message`). |
| Many `(file not on disk: ...)` lines | The files were never downloaded, were deleted, or live somewhere else (e.g. when exporting a copied database). Check one path by hand: `ls "<media root>/Media/..."`. |
| `(file not downloaded)` | The database has no local path for that media: it was never downloaded to this Mac. |
| `(file copy failed: ...)` | The copy itself failed: check free disk space and that the output folder is writable. |
| `could not detect the chat language` | Pass `--lang`, e.g. `--lang it`. |
| `warning: no part-of-speech model for 'xx'` | macOS has no noun tagger for that language. The tool falls back to all words of 5+ letters, which gives weak topics. Try another `--lang` or add many `--ignore` words. |
| `no analysable text messages in this chat` | The chat has no plain text messages with a valid date. |
| Many generic topics | Use `--ignore`. |
| Counts differ from the WhatsApp app | System events, undated messages and (for `--topics`) all non-text messages are excluded. |

## Project layout and internals

```
WhatsApp/
├── Package.swift                     Swift package manifest (macOS 13+)
├── README.md                         this file
└── Sources/
    ├── CSQLite/                      system-library target exposing sqlite3 to Swift
    │   ├── module.modulemap
    │   └── shim.h
    └── WhatsAppExporter/
        └── main.swift                the whole CLI
```

`main.swift` is organised in these parts:

| Part | Purpose |
| --- | --- |
| `SQLiteDatabase`, `SQLiteRow`, `SQLiteValue` | Thin read-only wrapper over the C sqlite3 API. |
| `Options`, `MediaMode`, `parseArguments`, `usage` | Command-line parsing. |
| `resolveDatabase`, `makeSnapshot` | Locating and safely copying the database. |
| `chatTitle`, `senderName` | Shared naming logic used by export, stats and topics. |
| `messageBody` | One message's text, with a placeholder for media. Takes an optional replacement for the file reference (used by `--media`). |
| `MediaExport`, `resolveMedia`, `exportMedia` | `--media`: locating a media file and copying it, with running totals for the summary line. |
| `exportChat` | Transcript writer. |
| `selectChat` | `--party` matching. |
| `computeStats`, `renderSection`, `statsReport` | `--stats`. |
| `extractTopics`, `topicsReport` | `--topics`. |
| `WhatsAppExporter.main` | Entry point that wires the modes together. |

### Database tables and fields used

| Table | Used for |
| --- | --- |
| `ZWACHATSESSION` | Chats: JID, partner name, type (0 individual, 1 group, 2 broadcast, 3 status, 4 community), archived flag. |
| `ZWAMESSAGE` | Messages: date, sender flag, type, text, push name, starred flag, links to media/group member. |
| `ZWAGROUPMEMBER` | Sender JID and contact name of a group message. |
| `ZWAMEDIAITEM` | Media path (`ZMEDIALOCALPATH`, relative to the `Message` folder), title, vCard name, coordinates, file size, duration. |
| `ZWAPROFILEPUSHNAME` | JID to push-name fallback (optional table). |

Dates are Core Data timestamps: seconds since **2001-01-01 UTC**.

### Adding a new mode

1. Add a flag to `Options` and parse it in `parseArguments`.
2. Add a line to `usage()`.
3. In `WhatsAppExporter.main`, add the mode next to the `--stats` / `--topics` branch (the chats
   have already been filtered and, if requested, narrowed down by `--party` at that point).
4. Reuse `senderName` / `chatTitle` so every mode names people the same way.
5. Make the same change in `messages-exporter` (options, help text and parser are meant to stay identical).
   `--media` / `--media-root` are the one place where this has not been done yet.

## Known limitations

- **Text only for topics.** Voice notes, images and other media are invisible to `--topics`.
- **Single-word topics.** Topics are single nouns; multi-word concepts are split, and near-synonyms
  ("job", "office") are separate topics.
- **Generic nouns** rank high in some languages until you add them to `--ignore`.
- **Language mixing.** Chats that mix languages are analysed with one language model.
- **Sender names can collide.** Two group members with the same display name are counted as one
  sender, and a contact literally named "Me" would merge with your own messages.
- **Schema dependence.** The tool targets the Core Data schema used by current WhatsApp versions.
  A future schema change may require updating the SQL.
- **Media is only copied if it is on disk.** Deleted/expired media is exported as a placeholder
  only, and media that was never downloaded is not fetched (see [Media export](#media-export---media)).
- **No media in `--stats` / `--topics`.** `--media` only applies to the export mode.

## Ideas for future work

- Rank topics by **distinctiveness** against all other chats, so generic words drop out
  automatically instead of needing `--ignore`.
- Merge near-duplicate topics with word embeddings (`NLEmbedding`).
- Support multi-word (noun-phrase) topics.
- Topic **timelines** (topic mentions per month per sender).
- Optional local-LLM backend (for example through a local server) for richer topic and tone
  analysis, kept strictly opt-in and on-device.
- CSV/JSON output for `--stats` and `--topics`.
- `--media` / `--media-root` for `messages-exporter`, to restore the identical CLI.
- An HTML export that shows the copied images inline next to the messages.
