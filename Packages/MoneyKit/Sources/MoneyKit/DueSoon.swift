import Foundation

/// The widget endpoint's answer (`GET /api/v1/widget`, docs/spec/widget.md "Data") and the words the Due soon widget
/// shows for it. Days left are counted on the iPhone, so they stay right after midnight without a request.
public struct DueSoon: Decodable, Equatable, Sendable {
    public struct Deadline: Decodable, Equatable, Sendable {
        /// ISO 8601 day, as Money sends it.
        public let date: String
        public let kind: String
        public let provider: String
        public let contractID: Int
        public let guess: Bool

        /// Nil when `date` isn't a real day (`YYYY-MM-DD`): a broken date must never read as "today".
        public init?(date: String, kind: String, provider: String, contractID: Int, guess: Bool) {
            guard Self.day(date, in: .current) != nil else { return nil }
            (self.date, self.kind, self.provider, self.contractID, self.guess) = (date, kind, provider, contractID, guess)
        }

        /// An answer with a broken date doesn't decode, so the widget keeps the last good one ("not updated").
        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            let date = try values.decode(String.self, forKey: .date)
            guard let deadline = Self(date: date, kind: try values.decode(String.self, forKey: .kind),
                                      provider: try values.decode(String.self, forKey: .provider),
                                      contractID: try values.decode(Int.self, forKey: .contractID),
                                      guess: try values.decode(Bool.self, forKey: .guess)) else {
                throw DecodingError.dataCorruptedError(forKey: .date, in: values, debugDescription: "not a day: \(date)")
            }
            self = deadline
        }

        enum CodingKeys: String, CodingKey {
            case date, kind, provider, guess
            case contractID = "contract_id"
        }

        /// The start of an ISO 8601 day in `calendar`'s time zone; nil unless it is `YYYY-MM-DD` and a real day.
        static func day(_ iso: String, in calendar: Calendar) -> Date? {
            let parts = iso.split(separator: "-", omittingEmptySubsequences: false)
            guard parts.map(\.count) == [4, 2, 2], let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
            else { return nil }
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = calendar.timeZone
            guard let date = gregorian.date(from: DateComponents(year: year, month: month, day: day)),
                  gregorian.dateComponents([.year, .month, .day], from: date) == DateComponents(year: year, month: month, day: day)
            else { return nil }
            return date
        }

        /// The deadline's day; the initializers let no other date in.
        private func day(in calendar: Calendar) -> Date { Self.day(date, in: calendar)! }

        /// Days from `now`'s day to the deadline's day in `calendar`'s time zone.
        public func daysLeft(from now: Date, calendar: Calendar = .current) -> Int {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: day(in: calendar)).day ?? 0
        }

        /// The short kind (spec "Short kinds"), with " · guess" as Due soon marks it.
        public var label: String {
            let short = switch kind {
            case "cancel_by": "Cancel by"
            case "special_cancellation_until": "Special cancel ends"
            case "fixed_price_ends": "Price guarantee ends"
            case "ends": "Contract ends"
            default: "Deadline"
            }
            return guess ? "\(short) · guess" : short
        }

        /// "Mon 14 Dec", as Money's `day` helper without the year.
        public func dateText(calendar: Calendar = .current) -> String {
            Self.format("EEE d MMM", day(in: calendar), calendar)
        }

        static func format(_ pattern: String, _ date: Date, _ calendar: Calendar) -> String {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_GB")
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = pattern
            return formatter.string(from: date)
        }
    }

    public let generatedAt: Date
    public let days: Int
    /// How many deadlines Due soon shows in `days`; `deadlines` holds only the first few.
    public let count: Int
    public let deadlines: [Deadline]

    enum CodingKeys: String, CodingKey {
        case days, count, deadlines
        case generatedAt = "generated_at"
    }

    public static func decode(_ data: Data) throws -> DueSoon {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(DueSoon.self, from: data)
    }

    /// Money's `days_left` words (ApplicationHelper).
    public static func daysLeftText(_ days: Int) -> String {
        switch days {
        case 0: "today"
        case 1: "tomorrow"
        case -1: "1 day ago"
        case ..<0: "\(-days) days ago"
        default: "in \(days) days"
        }
    }

    /// Within a week (or past): orange with a symbol (decision 7).
    public static func isUrgent(_ days: Int) -> Bool { days <= 7 }

    /// The small widget's "+5 more": the deadlines after the one it shows.
    public var moreText: String? { count > 1 ? "+\(count - 1) more" : nil }
    public var countText: String { "\(count) due in \(days) days" }
    public var lockScreenCountText: String { "\(count) in \(days) days" }
    public var emptyText: String { "Nothing due in \(days) days" }

    /// "21:40" when the answer is from today, else "13 Dec 21:40" (DW-9).
    public func timeText(now: Date, calendar: Calendar = .current) -> String {
        let sameDay = calendar.isDate(generatedAt, inSameDayAs: now)
        return Deadline.format(sameDay ? "HH:mm" : "d MMM HH:mm", generatedAt, calendar)
    }

    /// The start of the next calendar day, for the timeline's midnight entry.
    public static func nextMidnight(after date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))!
    }
}
