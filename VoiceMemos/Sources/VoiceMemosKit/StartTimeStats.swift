import Foundation

/// Statistics over the time of day at which recordings were started.
///
/// All values are "offsets": whole minutes since `dayStartMinute` (0..<1440). With the default
/// day start of midnight an offset is simply minutes since 00:00. A later day start (say 04:00)
/// makes times just after midnight sort *after* late-evening ones, which keeps the mean and
/// the extremes meaningful for people who record around midnight.
public struct StartTimeStats: Sendable, Equatable {
    public let count: Int
    /// Wall-clock minute (0..<1440) at which a "day" begins. 0 = midnight.
    public let dayStartMinute: Int
    public let earliest: Int
    public let mean: Int
    public let p75: Int
    public let p95: Int
    public let latest: Int
    /// Every recording's offset, ascending.
    public let offsets: [Int]

    /// Returns `nil` when `dates` is empty. Seconds are discarded (floored to the minute).
    public init?(dates: [Date], calendar: Calendar = .current, dayStartMinute: Int = 0) {
        guard !dates.isEmpty else { return nil }
        let offsets = dates.map { date -> Int in
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            let wall = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            return ((wall - dayStartMinute) % 1440 + 1440) % 1440
        }.sorted()

        self.count = offsets.count
        self.dayStartMinute = dayStartMinute
        self.offsets = offsets
        self.earliest = offsets[0]
        self.latest = offsets[offsets.count - 1]
        self.mean = Int((Double(offsets.reduce(0, +)) / Double(offsets.count)).rounded())
        self.p75 = Self.percentile(75, of: offsets)
        self.p95 = Self.percentile(95, of: offsets)
    }

    /// Nearest-rank percentile of an ascending array: always one of the observed values.
    static func percentile(_ p: Int, of sorted: [Int]) -> Int {
        let rank = (p * sorted.count + 99) / 100  // ceil(p·n / 100), in integers
        return sorted[max(rank, 1) - 1]
    }

    /// Wall-clock "HH:MM" for an offset.
    public func clock(_ offset: Int) -> String {
        let wall = (offset + dayStartMinute) % 1440
        return String(format: "%02d:%02d", wall / 60, wall % 60)
    }

    /// A text histogram of all start times. `binMinutes` must divide 1440.
    ///
    /// Each row is `<bin start> <count> | <bar>`. Leading and trailing empty bins are trimmed,
    /// empty bins in between are kept (without trailing whitespace), and any non-empty bin
    /// gets at least one block.
    public func histogram(binMinutes: Int = 30, barWidth: Int = 40) -> String {
        precondition(binMinutes > 0 && 1440 % binMinutes == 0, "binMinutes must divide 1440")
        var counts = [Int](repeating: 0, count: 1440 / binMinutes)
        for offset in offsets { counts[offset / binMinutes] += 1 }

        guard let first = counts.firstIndex(where: { $0 > 0 }),
            let last = counts.lastIndex(where: { $0 > 0 }),
            let peak = counts.max()
        else { return "" }
        let countWidth = String(peak).count

        var lines = ["Start times, \(binMinutes)-minute bins (n=\(count))"]
        for bin in first...last {
            let n = counts[bin]
            let length = n == 0 ? 0 : max(1, n * barWidth / peak)
            let paddedCount =
                String(repeating: " ", count: countWidth - String(n).count) + String(n)
            let line = "\(clock(bin * binMinutes)) \(paddedCount) |"
            lines.append(length == 0 ? line : line + " " + String(repeating: "█", count: length))
        }
        return lines.joined(separator: "\n")
    }
}
