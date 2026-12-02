import Foundation
import Testing

@testable import VoiceMemosKit

@Suite("StartTimeStats")
struct StartTimeStatsTests {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    private func date(_ hour: Int, _ minute: Int, day: Int = 5) -> Date {
        utc.date(
            from: DateComponents(
                year: 2026, month: 10, day: day, hour: hour, minute: minute, second: 42))!
    }

    @Test func emptyInputYieldsNil() {
        #expect(StartTimeStats(dates: [], calendar: utc) == nil)
    }

    @Test func basicStatsUseNearestRankAndDropSeconds() throws {
        // 20 recordings: 09:00, 09:01, ... 09:19 (offsets 540...559)
        let dates = (0..<20).map { date(9, $0) }
        let stats = try #require(StartTimeStats(dates: dates, calendar: utc))
        #expect(stats.clock(stats.earliest) == "09:00")
        #expect(stats.clock(stats.latest) == "09:19")
        #expect(stats.clock(stats.p75) == "09:14")  // rank 15
        #expect(stats.clock(stats.p95) == "09:18")  // rank 19
        #expect(stats.clock(stats.mean) == "09:10")  // 9:09.5 rounds up
    }

    @Test func dayStartKeepsMidnightRecordingsTogether() throws {
        let dates = [date(23, 30), date(0, 30, day: 6)]

        let naive = try #require(StartTimeStats(dates: dates, calendar: utc))
        #expect(naive.clock(naive.mean) == "12:00")  // the misleading answer

        let shifted = try #require(
            StartTimeStats(dates: dates, calendar: utc, dayStartMinute: 4 * 60))
        #expect(shifted.clock(shifted.earliest) == "23:30")
        #expect(shifted.clock(shifted.latest) == "00:30")
        #expect(shifted.clock(shifted.mean) == "00:00")
    }

    @Test func histogramTrimsEdgesButKeepsInnerGaps() throws {
        let stats = try #require(
            StartTimeStats(
                dates: [date(7, 40), date(7, 50), date(9, 10)], calendar: utc))
        let lines = stats.histogram(binMinutes: 60, barWidth: 10).split(separator: "\n").map(
            String.init)
        #expect(lines.count == 4)  // header + 07:00, 08:00, 09:00
        #expect(lines[1] == "07:00 2 | ██████████")  // peak bin fills the bar
        #expect(lines[2] == "08:00 0 |")  // empty inner bin, no trailing space
        #expect(lines[3] == "09:00 1 | █████")  // 1 * 10 / 2 = 5
    }
}
