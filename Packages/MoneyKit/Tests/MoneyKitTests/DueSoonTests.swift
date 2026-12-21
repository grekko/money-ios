import Foundation
import MoneyKit
import Testing

/// The repository root, for the fixture bin/stub-server serves too.
let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

func widgetFixture() throws -> Data {
    try Data(contentsOf: repo.appending(path: "docs/spec/payloads/widget.json"))
}

let berlin: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}()

/// A moment on a day in Berlin.
func berlinDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    berlin.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

@Suite("Due soon widget: the answer and its words (DW-1 to DW-4, DW-8, DW-9)")
struct DueSoonTests {
    let dueSoon: DueSoon
    let today = berlinDate(2026, 12, 13, 22, 0)

    init() throws { dueSoon = try DueSoon.decode(widgetFixture()) }

    @Test func decodesTheFixture() {
        #expect(dueSoon.days == 90)
        #expect(dueSoon.count == 6)
        #expect(dueSoon.deadlines.count == 5)
        #expect(dueSoon.deadlines[0] == DueSoon.Deadline(date: "2026-12-14", kind: "cancel_by", provider: "Musterversicherung AG", contractID: 12, guess: false))
        #expect(dueSoon.deadlines[3].guess)
    }

    @Test func daysLeftUseTheWebsWords() {
        #expect(DueSoon.daysLeftText(0) == "today")
        #expect(DueSoon.daysLeftText(1) == "tomorrow")
        #expect(DueSoon.daysLeftText(12) == "in 12 days")
        #expect(DueSoon.daysLeftText(-1) == "1 day ago")
        #expect(DueSoon.daysLeftText(-3) == "3 days ago")
    }

    @Test func daysLeftCountFromTheDevicesToday() {
        let first = dueSoon.deadlines[0]
        #expect(first.daysLeft(from: today, calendar: berlin) == 1)
        // DW-9: after midnight the same answer counts one day less.
        #expect(first.daysLeft(from: berlinDate(2026, 12, 14, 0, 1), calendar: berlin) == 0)
        #expect(dueSoon.deadlines[4].daysLeft(from: today, calendar: berlin) == 77)
    }

    @Test func shortKindsAndGuess() {
        #expect(dueSoon.deadlines.map(\.label) == ["Cancel by", "Special cancel ends", "Price guarantee ends",
                                                   "Cancel by · guess", "Contract ends"])
        let unknown = DueSoon.Deadline(date: "2027-01-01", kind: "something_new", provider: "X", contractID: 1, guess: false)
        #expect(unknown?.label == "Deadline")
    }

    @Test func smallWidgetsLineForDW1() {
        let first = dueSoon.deadlines[0]
        #expect(first.dateText(calendar: berlin) == "Mon 14 Dec")
        #expect(DueSoon.daysLeftText(first.daysLeft(from: today, calendar: berlin)) == "tomorrow")
        #expect(dueSoon.moreText == "+5 more")
        #expect(DueSoon.isUrgent(1))
    }

    @Test func aDateThatIsntADayIsNoDeadline() throws {
        // Never "today" for a broken date: no Deadline exists for it, and an answer holding one doesn't decode.
        for bad in ["2026-13-01", "2026-02-30", "2026-12", "14.12.2026", "2026-12-14T00:00", "", "2026-1-5"] {
            #expect(DueSoon.Deadline(date: bad, kind: "ends", provider: "X", contractID: 1, guess: false) == nil, "\(bad)")
        }
        let json = #"{"generated_at":"2026-12-13T21:40:00+01:00","days":90,"count":1,"deadlines":[{"date":"2026-02-30","kind":"ends","provider":"X","contract_id":1,"guess":false}]}"#
        #expect(throws: DecodingError.self) { try DueSoon.decode(Data(json.utf8)) }
        // A real day still counts and reads as before, also the leap day.
        let leap = try #require(DueSoon.Deadline(date: "2028-02-29", kind: "ends", provider: "X", contractID: 1, guess: false))
        #expect(leap.dateText(calendar: berlin) == "Tue 29 Feb")
        #expect(leap.daysLeft(from: berlinDate(2028, 2, 28, 23, 59), calendar: berlin) == 1)
    }

    @Test func noMoreTextForOneDeadline() throws {
        let one = try DueSoon.decode(Data(#"{"generated_at":"2026-12-13T21:40:00+01:00","days":90,"count":1,"deadlines":[]}"#.utf8))
        #expect(one.moreText == nil)
    }

    @Test func urgentWithinSevenDays() {
        // DW-4
        #expect(DueSoon.isUrgent(0))
        #expect(DueSoon.isUrgent(7))
        #expect(!DueSoon.isUrgent(8))
        #expect(DueSoon.isUrgent(-2))
    }

    @Test func footerTexts() {
        #expect(dueSoon.countText == "6 due in 90 days")
        #expect(dueSoon.lockScreenCountText == "6 in 90 days")
        // DW-2: today's time alone; DW-9: yesterday's with its date.
        #expect(dueSoon.timeText(now: today, calendar: berlin) == "21:40")
        #expect(dueSoon.timeText(now: berlinDate(2026, 12, 14, 0, 1), calendar: berlin) == "13 Dec 21:40")
    }

    @Test func nothingDue() throws {
        // DW-8
        let empty = try DueSoon.decode(Data(#"{"generated_at":"2026-12-13T21:40:00+01:00","days":90,"count":0,"deadlines":[]}"#.utf8))
        #expect(empty.deadlines.isEmpty)
        #expect(empty.emptyText == "Nothing due in 90 days")
    }

    @Test func nextMidnightIsTheNextLocalDay() {
        #expect(DueSoon.nextMidnight(after: today, calendar: berlin) == berlinDate(2026, 12, 14, 0, 0))
        // A DST day has 23 hours: still the next calendar day's start.
        #expect(DueSoon.nextMidnight(after: berlinDate(2027, 3, 28, 1, 0), calendar: berlin) == berlinDate(2027, 3, 29, 0, 0))
    }

    @Test func refusesAnAnswerWithoutDeadlines() {
        #expect(throws: (any Error).self) { try DueSoon.decode(Data(#"{"generated_at":"2026-12-13T21:40:00+01:00"}"#.utf8)) }
    }
}
