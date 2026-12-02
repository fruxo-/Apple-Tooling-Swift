# VoiceMemosUtils

A small macOS command-line tool, `voice-memos-utils`, that finds Voice Memos recordings by **date**, **date range** and a **boolean search over the title**. It can:

1. **List** the paths of the matching audio files, one per line, which makes it easy to script.
2. **Describe** each match with its title and path (`--describe`).
3. **Report statistics** on the time of day at which the matching recordings were started: earliest, mean, P75, P95 and latest (`--stats`).
4. **Plot a histogram** of those start times (`--histogram`).

```console
$ voice-memos-utils --from 2026-10-01 --search 'meeting and (budget or roadmap)'
/Users/me/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings/20261003 091500-A1B2C3D4.m4a
/Users/me/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings/20261017 140200-E5F6A7B8.m4a
```

Add `--describe` to see each recording's description (the title you see, and can edit, in Voice Memos) before its path:

```console
$ voice-memos-utils --from 2026-10-01 --search 'meeting and (budget or roadmap)' --describe
Description: Q4 budget meeting
Path: /Users/me/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings/20261003 091500-A1B2C3D4.m4a

Description: Roadmap meeting
Path: /Users/me/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings/20261017 140200-E5F6A7B8.m4a
```

Add `--stats` and/or `--histogram` to learn *when in the day* those recordings were started:

```console
$ voice-memos-utils --search 'meeting' --stats --histogram
Recordings:  137
Day starts:  00:00 (CET)

earliest     06:42
mean         13:17
P75          17:05
P95          21:48
latest       23:12

Start times, 30-minute bins (n=137)
06:30   3 | ██████
07:00   0 |
07:30   9 | ████████████████████
08:00  18 | ████████████████████████████████████████
...
```

Voice Memos stores recordings under opaque, timestamp-based file names, and the titles you see in the app live in a separate SQLite database. `voice-memos-utils` queries that database for you.

## Contents

- [Requirements](#requirements)
- [Build and install](#build-and-install)
- [Usage](#usage)
- [Start-time statistics](#start-time-statistics)
- [Permissions](#permissions)
- [How it works](#how-it-works)
- [Limitations](#limitations)
- [Project layout](#project-layout)
- [Testing](#testing)
- [Troubleshooting](#troubleshooting)

## Requirements

- macOS 13 or later
- Swift 6.0 toolchain (Xcode 16 or later)
- **Full Disk Access** for the terminal app you run it from (see [Permissions](#permissions))

## Build and install

```sh
swift build -c release
```

The binary ends up at `.build/release/voice-memos-utils`. To install it, copy it to any directory on your `PATH`:

```sh
cp .build/release/voice-memos-utils ~/.local/bin/
```

During development you can skip the install step:

```sh
swift run voice-memos-utils --help
```

## Usage

```
voice-memos-utils [--date <YYYY-MM-DD>] [--from <YYYY-MM-DD>] [--to <YYYY-MM-DD>]
         [--search <expression>]
         [--stats] [--histogram] [--bin-minutes <minutes>] [--day-start <HH:MM>]
         [--describe] [--db <path>] [--include-missing]
```

### Date filters

Days are written as `YYYY-MM-DD` and interpreted in your **local time zone**.

| Option | Meaning |
| --- | --- |
| `--date <day>` | Recordings made on exactly that day. |
| `--from <day>` | Recordings made on or after that day (inclusive). |
| `--to <day>` | Recordings made on or before that day (inclusive). |

- `--from` and `--to` can be used together (a closed range) or alone (an open-ended range).
- `--date` cannot be combined with `--from` or `--to`.
- With no date option, recordings from all dates are considered.

### Title search

`--search` (short form `-s`) takes a boolean expression that is matched against the recording's title:

```sh
voice-memos-utils --search '(foo and bar) or (alice and bob)'
```

| Element | Meaning |
| --- | --- |
| `word` | The title contains this text. Matching is a **case-insensitive and accent-insensitive substring** match, so `cafe` matches `Café notes` and `meet` matches `Team Meeting`. |
| `"two words"` | A phrase in double quotes, for terms that contain spaces. Use `\"` for a literal quote and `\\` for a literal backslash. |
| `and` | Both sides must match. |
| `or` | At least one side must match. |
| `( ... )` | Grouping. |

Rules worth knowing:

- **`and` binds tighter than `or`**, as in most query languages: `a or b and c` means `a or (b and c)`. Use parentheses whenever you mix them, so the intent is obvious.
- **Operators are explicit.** Two terms side by side (`foo bar`) are an error rather than a guess. Write `foo and bar`, or `"foo bar"` for the phrase.
- Operators are case-insensitive (`AND`, `Or`). To search for the literal word "and" or "or", quote it: `"and"`.
- **Quote the whole expression** with single quotes in your shell, so it isn't split or expanded.
- Mistakes are reported with the column where the problem is, for example `Missing 'and' or 'or' before 'bar' at column 5.`
- Recordings with no title never match a search.

The date filters and the title search select the **population** of recordings. They apply identically to the path listing, to `--describe`, and to `--stats` / `--histogram`.

### Output

By default `voice-memos-utils` prints **only the paths**, one per line, oldest recording first, so the output can be piped straight into other tools.

With `--describe` (short form `-d`), each match is printed as two labelled lines, with a blank line between recordings:

```
Description: <title as shown in Voice Memos>
Path: <path to the audio file>
```

The description is the recording's title. A recording with no title falls back to its audio file's name (without the extension). Use `--describe` for reading results yourself, and the default for scripting.

With `--stats` and/or `--histogram`, the tool prints a **report** instead of paths. See [Start-time statistics](#start-time-statistics).

### Other options

| Option | Meaning |
| --- | --- |
| `--stats` | Print start-time statistics (earliest, mean, P75, P95, latest) instead of paths. See [Start-time statistics](#start-time-statistics). |
| `--histogram` | Print a text histogram of start times. Can be combined with `--stats`. |
| `--bin-minutes <minutes>` | Histogram bin width in minutes. Must divide 1440 (for example 5, 10, 15, 30, 60). Default `30`. |
| `--day-start <HH:MM>` | The time at which a "day" begins for `--stats` / `--histogram`. Default `00:00`. See [Recording around midnight](#recording-around-midnight---day-start). |
| `--describe`, `-d` | Print `Description:` and `Path:` lines for each match instead of just the path. See [Output](#output). Cannot be combined with `--stats` or `--histogram`. |
| `--db <path>` | Path to `CloudRecordings.db`. Defaults to the macOS Sonoma (14) and later location. |
| `--include-missing` | Also list recordings whose audio file isn't on disk (for example, evicted to iCloud). They are skipped by default, with a note on stderr. Has no effect on `--stats` / `--histogram`, which always count them. |
| `-h`, `--help` | Show help. |

### Examples

```sh
# Everything recorded on one day
voice-memos-utils --date 2026-10-23

# October 2026
voice-memos-utils --from 2026-10-01 --to 2026-10-31

# Everything since the start of the year
voice-memos-utils --from 2026-01-01

# Title contains "meeting" AND "budget"
voice-memos-utils --search 'meeting and budget'

# Title contains "idea" OR "lyrics" OR "melody"
voice-memos-utils --search 'idea or lyrics or melody'

# Grouping: (foo AND bar) OR (alice AND bob)
voice-memos-utils --search '(foo and bar) or (alice and bob)'

# Exact phrase combined with alternatives
voice-memos-utils --search '"team meeting" and (budget or roadmap)'

# Date range + search: "project" AND ("kickoff" OR "review")
voice-memos-utils --from 2026-01-01 --to 2026-06-30 --search 'project and (kickoff or review)'

# See each recording's description alongside its path
voice-memos-utils --search meeting --describe

# When in the day do I start recording meetings?
voice-memos-utils --search meeting --stats

# The same, with a histogram in 15-minute bins
voice-memos-utils --search meeting --stats --histogram --bin-minutes 15

# Only the histogram, for the first half of the year
voice-memos-utils --from 2026-01-01 --to 2026-06-30 --search idea --histogram
```

### Using the output

Paths are printed one per line, and the default Voice Memos folder contains a space (`Group Containers`), so quote them when passing them to other commands:

```sh
# Copy all matches to a folder
mkdir -p ~/Desktop/export
voice-memos-utils --search meeting | while IFS= read -r file; do
    cp "$file" ~/Desktop/export/
done

# Or with xargs
voice-memos-utils --search meeting | tr '\n' '\0' | xargs -0 -I{} cp {} ~/Desktop/export/
```

## Start-time statistics

`--stats` and `--histogram` answer the question *"at what time of day do I start recording these?"* for the recordings selected by the date filters and the title search.

```console
$ voice-memos-utils --search 'meeting' --stats
Recordings:  137
Day starts:  00:00 (CET)

earliest     06:42
mean         13:17
P75          17:05
P95          21:48
latest       23:12
```

### What is reported

| Line | Meaning |
| --- | --- |
| `Recordings` | How many recordings were counted. |
| `Day starts` | The `--day-start` value and your local time zone. |
| `earliest` | The earliest **time of day** at which any matching recording was started. |
| `mean` | The arithmetic mean of all start times, rounded to the nearest minute. |
| `P75` | 75% of the recordings were started at or before this time of day. |
| `P95` | 95% of the recordings were started at or before this time of day. |
| `latest` | The latest time of day at which any matching recording was started. |

Details worth knowing:

- **`earliest` and `latest` are times of day, not dates.** They answer "what is the earliest hour I ever start one of these?", regardless of which day it was. If you also want to know on which day, narrow the population with `--date` or `--from` / `--to`, or list the recordings with `--describe`.
- **Percentiles use the nearest-rank method.** P75 and P95 are always a time at which a real recording was started, never an interpolated value. With 20 recordings, P95 is the 19th earliest start time.
- **Resolution is one minute.** Seconds are discarded (floored), and everything is reported as `HH:MM`, 24-hour.
- **The population is every match,** including recordings whose audio file isn't on disk (for example, evicted to iCloud). A start time is database metadata, so it is still known. `--include-missing` has no effect here, and the "skipped N recordings" note is not printed.
- **No matches:** the tool prints `no recordings match.` on stderr and exits with status 0.

### Time zone

Start times come from `ZDATE`, an absolute point in time, and are converted to your Mac's **current local time zone**, which is printed in the report (`CET` in the example above). A recording made while travelling is therefore shown in your current zone, not the zone you were in. Daylight-saving changes are handled by the system calendar.

### Recording around midnight (`--day-start`)

Time of day is circular, and that matters if you ever record close to midnight. Take two recordings, one at 23:30 and one at 00:30. Measured from midnight, their mean is a meaningless 12:00, and "earliest" and "latest" point at the wrong ends of your evening.

`--day-start HH:MM` moves the point at which a "day" begins. Every start time is measured from that point, and results are printed back as normal wall-clock times:

```console
$ voice-memos-utils --search idea --stats
earliest     00:30
mean         12:00
...
latest       23:30

$ voice-memos-utils --search idea --stats --day-start 04:00
earliest     23:30
mean         00:00
...
latest       00:30
```

Pick a time at which you are reliably *not* recording, such as 04:00 for night owls. With the default of `00:00` nothing changes. The header line `Day starts:` always reminds you which value was used, and `earliest` / `latest` mean "first / last in the day that starts at that time".

### Histogram

`--histogram` prints one row per time-of-day bin, with the number of recordings and a bar:

```console
$ voice-memos-utils --search meeting --histogram --bin-minutes 60
Start times, 60-minute bins (n=137)
07:00   9 | █████████████
08:00  26 | ████████████████████████████████████████
09:00  22 | █████████████████████████████████
10:00  11 | ████████████████
11:00   0 |
12:00   4 | ██████
```

- `--bin-minutes` sets the bin width (default 30). It must divide 1440 evenly, so 5, 10, 15, 20, 30, 60, 120 and so on are fine, while 25 is rejected. Narrow bins give detail, wide bins give a clearer shape. One-minute bins are rarely useful, since most days have far fewer than 1440 recordings.
- The label is the bin's **start time**; the 08:00 row covers 08:00 to 08:59 above.
- Leading and trailing empty bins are trimmed. Empty bins *inside* the range are kept, so gaps stay visible.
- Bars are scaled so the busiest bin is 40 characters wide. Any non-empty bin gets at least one block, so a single outlier never disappears.
- With `--day-start`, bins run from the day start onwards and wrap around midnight, so the rows stay in chronological order of the "day".
- The histogram is plain text, so it can be piped, saved or pasted anywhere.

`--stats` and `--histogram` can be combined. The statistics come first, then a blank line, then the histogram.

### Rules

- `--stats` and `--histogram` replace the path listing. Output goes to **stdout**; messages go to **stderr**.
- `--describe` cannot be combined with either of them.
- `--bin-minutes` and `--day-start` only matter with `--stats` / `--histogram`.

## Permissions

The Voice Memos data lives in a protected location, so the terminal app running `voice-memos-utils` needs access:

1. Open **System Settings > Privacy & Security > Full Disk Access**.
2. Enable your terminal app (Terminal, iTerm2, Ghostty, and so on).
3. Restart the terminal.

Without it, `voice-memos-utils` exits with an error that points here.

## How it works

- **Where the data is:** Titles, dates and file paths are in the `ZCLOUDRECORDING` table of `CloudRecordings.db`:
  - `ZENCRYPTEDTITLE` is the title on macOS Sonoma and later. Despite the name, it holds the plaintext title in the local database ("encrypted" refers to how it's stored in iCloud).
  - `ZCUSTOMLABEL` is the older title column, used as a fallback when `ZENCRYPTEDTITLE` is empty.
  - `ZDATE` is the recording date **and time**: the moment the recording was started.
  - `ZPATH` is the audio file.
- **Dates:** `ZDATE` is a Core Data timestamp, in seconds since 2001-01-01 00:00:00 UTC. Date filters become a half-open interval `[start of first day, start of the day after the last day)` in local time, so DST changes are handled by `Calendar`.
- **Read-only access:** The database and its `-wal` / `-shm` sidecar files are copied to a temporary directory and queried there. The live Voice Memos database is never opened, modified or locked, and recent recordings still sitting in the write-ahead log are visible. The copy is deleted afterwards.
- **Search:** The `--search` expression is parsed into a small tree (a recursive-descent parser, `and` above `or`) and evaluated in Swift rather than SQL, because SQLite's `LIKE` is only case-insensitive for ASCII and ignores diacritics. Date filters are applied in SQL; the title expression is applied to the rows that remain.
- **Start-time statistics:** `ZDATE` is converted to local hour and minute, shifted by `--day-start` and reduced modulo 24 hours, which gives each recording an offset in minutes from the start of the "day". Earliest, latest, mean and the nearest-rank percentiles are computed on those offsets, then converted back to wall-clock time for display. The same offsets feed the histogram. This runs on the recordings that survive the date filters and the title search, whether or not their audio is on disk. The audio file's own metadata is never read, so nothing needs to be downloaded from iCloud.
- **Paths:** `ZPATH` is normally absolute. If it is relative, it's resolved against the folder containing the database.

## Limitations

- Only the title is searched; transcripts are not.
- Recordings whose audio isn't downloaded locally are skipped in the path listing unless you pass `--include-missing`. Statistics always include them.
- Start times are shown in your current time zone, not the zone in which a recording was made, and there is no `--utc` option for the statistics.
- Statistics describe the time of day only; there is no breakdown by weekday or month.
- The histogram is text only. For other charting tools, list the recordings with `--describe` or feed the paths into your own script.
- The schema is private to Apple and can change between macOS releases. This tool was written against the schema of the `ZCLOUDRECORDING` table as found on macOS Sonoma and later.
- On macOS versions before Sonoma, the database is in a different place. Pass it explicitly:

  ```sh
  voice-memos-utils --db ~/Library/Application\ Support/com.apple.voicememos/Recordings/CloudRecordings.db --date 2026-10-23
  ```

## Project layout

```
Package.swift
Sources/
├── VoiceMemosKit/                Library: database access, filters, search, statistics
│   ├── SearchCriteria.swift          DateFilter, SearchCriteria, DayParser
│   ├── SearchExpression.swift        Boolean title expressions: lexer, parser, matcher, errors
│   ├── StartTimeStats.swift          Start-time statistics and text histogram
│   └── VoiceMemosLibrary.swift       Recording, VoiceMemosLibrary, VoiceMemosError
└── VoiceMemosUtils/              Executable: the `voice-memos-utils` command (swift-argument-parser)
    └── VoiceMemosUtils.swift
Tests/
└── VoiceMemosUtilsTests/         Swift Testing suites
    └── VoiceMemosUtilsTests.swift
```

`VoiceMemosKit` has no command-line concerns, so it can be reused from other tools or tests. `StartTimeStats` takes plain `Date` values and an explicit `Calendar`, so it doesn't touch the database at all.

## Testing

```sh
swift test
```

The tests cover search-expression parsing (precedence, grouping, quoting, error positions) and matching, day and range boundaries, date parsing, and end-to-end searches against a small fixture SQLite database created on the fly. The `StartTimeStats` tests cover empty input, nearest-rank percentiles, rounding of the mean, discarding of seconds, `--day-start` handling around midnight, and histogram trimming. They use an explicit UTC calendar, so they give the same result on any machine. The tests never touch your real Voice Memos data.

## Troubleshooting

| Symptom | Likely cause |
| --- | --- |
| "Couldn't read the Voice Memos database … Operation not permitted" | The terminal lacks Full Disk Access. See [Permissions](#permissions). |
| "Database not found at …" | Wrong macOS version path. Use `--db`. |
| No output, but a note about skipped recordings | The audio files aren't on disk. Open them in Voice Memos to download them, or use `--include-missing` to list them. |
| Descriptions are empty, look like dates, or don't match the app | The title column differs on your macOS version. Inspect the raw columns (see below) and open an issue or adjust the query in `VoiceMemosLibrary.swift`. |
| A recording you expect isn't listed | Check its description with `--describe` (searching without `--search`), and remember that the date is in your local time zone. |
| `--stats` prints only "no recordings match." | The date filters and search select nothing. Run the same command without `--stats` to check the selection. |
| The mean is around midday although I record late at night | Your recordings straddle midnight. Use `--day-start`, for example `--day-start 04:00`. See [Recording around midnight](#recording-around-midnight---day-start). |
| Start times are off by some hours | Times are shown in the Mac's current time zone. Check the zone printed in the `Day starts:` line. |
| "--bin-minutes must be a positive divisor of 1440" | Choose a bin width that divides a day evenly, such as 5, 10, 15, 30 or 60. |
| "--describe cannot be combined with --stats or --histogram" | Run the commands separately: the report and the description listing are different outputs. |

To inspect the raw title columns for your most recent recordings:

```sh
sqlite3 ~/Library/Group\ Containers/group.com.apple.VoiceMemos.shared/Recordings/CloudRecordings.db \
  "SELECT ZCUSTOMLABEL, ZCUSTOMLABELFORSORTING, ZENCRYPTEDTITLE, ZPATH FROM ZCLOUDRECORDING ORDER BY ZDATE DESC LIMIT 5;"
```