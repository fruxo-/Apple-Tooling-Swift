import ArgumentParser
import Foundation
import VoiceMemosKit

/// A calendar day given on the command line as `YYYY-MM-DD` (local time zone).
struct CalendarDay: ExpressibleByArgument {
    let date: Date

    init?(argument: String) {
        guard let parsed = DayParser.parse(argument) else { return nil }
        date = parsed
    }
}

/// A time of day given on the command line as `HH:MM` (24-hour).
struct ClockTime: ExpressibleByArgument {
    /// Minutes since midnight, 0..<1440.
    let minutes: Int

    init(minutes: Int) {
        self.minutes = minutes
    }

    init?(argument: String) {
        let parts = argument.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
            let hour = Int(parts[0]), let minute = Int(parts[1]),
            (0..<24).contains(hour), (0..<60).contains(minute)
        else { return nil }
        minutes = hour * 60 + minute
    }

    var defaultValueDescription: String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

/// Keeps a description on a single line so the `Description:` / `Path:` layout stays intact.
private func singleLine(_ text: String) -> String {
    String(text.map { $0.isNewline ? " " : $0 })
}

/// The `--stats` report.
private func statsReport(_ result: StartTimeStats) -> String {
    let zone = Calendar.current.timeZone
    return [
        "Recordings:  \(result.count)",
        "Day starts:  \(result.clock(0)) (\(zone.abbreviation() ?? zone.identifier))",
        "",
        "earliest     \(result.clock(result.earliest))",
        "mean         \(result.clock(result.mean))",
        "P75          \(result.clock(result.p75))",
        "P95          \(result.clock(result.p95))",
        "latest       \(result.clock(result.latest))",
    ].joined(separator: "\n")
}

@main
struct VoiceMemosUtils: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "voice-memos-utils",
        abstract:
            "Find Voice Memos recordings by date, date range and title keywords, and report when in the day they were started.",
        discussion: """
            Prints the path of each matching audio file, one per line, oldest first, \
            which is ideal for scripting. With --describe, each match is printed as a \
            "Description:" line (the recording's title, as shown and editable in Voice \
            Memos) followed by a "Path:" line, with a blank line between recordings.

            --search matches the recording title against a boolean expression. Terms are \
            case- and accent-insensitive substrings; combine them with and / or and group \
            them with parentheses. "and" binds tighter than "or", so use parentheses when \
            mixing them. Put phrases that contain spaces in double quotes ("team meeting"); \
            a quoted "and" or "or" is an ordinary term. Adjacent terms need an explicit \
            operator. Wrap the whole expression in single quotes so your shell leaves it alone.

            --stats prints, instead of paths, the earliest, mean, P75, P95 and latest time \
            of day at which the matching recordings were started (local time zone, whole \
            minutes). --histogram prints a text histogram of those start times; \
            --bin-minutes sets the bin width. If you record around midnight, use \
            --day-start (for example 04:00) so that late-evening and after-midnight \
            recordings are not averaged into a meaningless midday. Statistics also count \
            recordings whose audio file is not on disk.

            Examples:
              voice-memos-utils --date 2026-10-23
              voice-memos-utils --from 2026-10-01 --to 2026-10-31
              voice-memos-utils --search 'meeting and budget'
              voice-memos-utils --search 'idea or lyrics or melody'
              voice-memos-utils --search '(foo and bar) or (alice and bob)'
              voice-memos-utils --from 2026-01-01 --search '"team meeting" and (budget or roadmap)'
              voice-memos-utils --search meeting --stats
              voice-memos-utils --search meeting --stats --histogram --bin-minutes 15
              voice-memos-utils --search idea --stats --day-start 04:00
            """
    )

    // MARK: Date filters

    @Option(help: ArgumentHelp("Recordings made on exactly this day.", valueName: "YYYY-MM-DD"))
    var date: CalendarDay?

    @Option(help: ArgumentHelp("Recordings made on or after this day.", valueName: "YYYY-MM-DD"))
    var from: CalendarDay?

    @Option(help: ArgumentHelp("Recordings made on or before this day.", valueName: "YYYY-MM-DD"))
    var to: CalendarDay?

    // MARK: Title filter

    @Option(
        name: [.customLong("search"), .customShort("s")],
        help: ArgumentHelp(
            "Boolean expression matched against the title, e.g. '(foo and bar) or (alice and bob)'.",
            valueName: "expression"))
    var search: String?

    // MARK: Start-time statistics

    @Flag(
        help:
            "Instead of paths, print when in the day the matching recordings were started: earliest, mean, P75, P95 and latest time."
    )
    var stats = false

    @Flag(help: "Print a text histogram of the start times of the matching recordings.")
    var histogram = false

    @Option(
        help: ArgumentHelp(
            "Histogram bin width in minutes; must divide 1440 (e.g. 5, 15, 30, 60).",
            valueName: "minutes"))
    var binMinutes: Int = 30

    @Option(
        help: ArgumentHelp(
            "Time at which a day starts for --stats and --histogram. Use e.g. 04:00 if you record around midnight.",
            valueName: "HH:MM"))
    var dayStart = ClockTime(minutes: 0)

    // MARK: Options

    @Option(name: .customLong("db"), help: "Path to CloudRecordings.db.")
    var databasePath: String = VoiceMemosLibrary.defaultDatabaseURL.path

    @Flag(
        name: [.customLong("describe"), .customShort("d")],
        help:
            "Print each match as \"Description: <title>\" followed by \"Path: <path>\" instead of just the path."
    )
    var describe = false

    @Flag(help: "Also list recordings whose audio file isn't on disk (e.g. evicted to iCloud).")
    var includeMissing = false

    // MARK: Run

    mutating func validate() throws {
        if date != nil && (from != nil || to != nil) {
            throw ValidationError("--date cannot be combined with --from or --to.")
        }
        if let from, let to, from.date > to.date {
            throw ValidationError("--from must not be later than --to.")
        }
        if let search {
            do {
                _ = try SearchExpression.parse(search)
            } catch {
                throw ValidationError("Invalid --search expression: \(error.localizedDescription)")
            }
        }
        if (stats || histogram) && describe {
            throw ValidationError("--describe cannot be combined with --stats or --histogram.")
        }
        // Check the lower bound first: `1440 % 0` would trap.
        if binMinutes < 1 || 1440 % binMinutes != 0 {
            throw ValidationError(
                "--bin-minutes must be a positive divisor of 1440 (e.g. 5, 10, 15, 30, 60).")
        }
    }

    mutating func run() throws {
        let dateFilter: DateFilter
        if let date {
            dateFilter = .day(date.date)
        } else if from != nil || to != nil {
            dateFilter = .range(from: from?.date, to: to?.date)
        } else {
            dateFilter = .unrestricted
        }

        let criteria = SearchCriteria(
            date: dateFilter,
            titleExpression: try search.map { try SearchExpression.parse($0) }
        )
        let library = VoiceMemosLibrary(
            databaseURL: URL(fileURLWithPath: (databasePath as NSString).expandingTildeInPath)
        )

        if stats || histogram {
            try runStatistics(library: library, criteria: criteria)
            return
        }

        var skipped = 0
        var printed = 0
        for recording in try library.search(criteria) {
            guard includeMissing || recording.audioFileExists else {
                skipped += 1
                continue
            }
            let path = recording.audioURL.path
            if describe {
                if printed > 0 { print("") }
                print("Description: \(singleLine(recording.displayName))")
                print("Path: \(path)")
            } else {
                print(path)
            }
            printed += 1
        }

        if skipped > 0 {
            let note =
                "voice-memos-utils: skipped \(skipped) matching recording(s) whose audio file isn't on disk "
                + "(possibly evicted to iCloud). Use --include-missing to list them anyway.\n"
            FileHandle.standardError.write(Data(note.utf8))
        }
    }

    /// `--stats` / `--histogram`: report on the start times of every matching recording.
    /// A start time is database metadata, so recordings whose audio isn't on disk still count.
    private func runStatistics(library: VoiceMemosLibrary, criteria: SearchCriteria) throws {
        let recordings = try library.search(criteria)
        guard
            let result = StartTimeStats(
                dates: recordings.map(\.date), dayStartMinute: dayStart.minutes)
        else {
            FileHandle.standardError.write(Data("voice-memos-utils: no recordings match.\n".utf8))
            return
        }

        var sections: [String] = []
        if stats {
            sections.append(statsReport(result))
        }
        if histogram {
            sections.append(result.histogram(binMinutes: binMinutes))
        }
        print(sections.joined(separator: "\n\n"))
    }
}
