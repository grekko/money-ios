import MoneyKit
import SwiftUI
import WidgetKit

@main
struct DueSoonBundle: WidgetBundle {
    var body: some Widget { DueSoonWidget() }
}

/// The Due soon widget (docs/spec/widget.md): Money's next deadlines on the Home Screen and the Lock Screen.
struct DueSoonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DueSoon", provider: Provider()) { entry in
            DueSoonView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName(String(localized: "Due soon"))
        .description(String(localized: "The next deadlines from Money."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct Entry: TimelineEntry {
    enum Problem { case accessMissing, stale }
    var date = Date.now
    var dueSoon: DueSoon?
    var problem: Problem?
}

struct Provider: TimelineProvider {
    /// Release always asks money.grekko.de; Debug reads `MoneyBaseURL` from Info.plist (build setting
    /// `MONEY_BASE_URL`), so a simulator build can point at bin/stub-server. The widget can't read the app's defaults.
    static let api: WidgetAPI = {
        #if DEBUG
        if let value = Bundle.main.object(forInfoDictionaryKey: "MoneyBaseURL") as? String, let url = URL(string: value) {
            return WidgetAPI(base: url)
        }
        #endif
        return WidgetAPI(base: URL(string: "https://money.grekko.de")!)
    }()

    /// The last good answer, in the extension's own defaults: WidgetKit never hands back the previous entry.
    static let lastKey = "lastAnswer"

    func placeholder(in context: Context) -> Entry { Entry(dueSoon: .sample) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) {
        if context.isPreview { return completion(Entry(dueSoon: .sample)) }
        Task { completion(await entry()) }
    }

    /// A second entry at the next local midnight, so the days left count down without a request (DW-9).
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        Task {
            let entry = await entry()
            var midnight = entry
            midnight.date = DueSoon.nextMidnight(after: entry.date)
            completion(Timeline(entries: [entry, midnight], policy: .after(.now.addingTimeInterval(30 * 60))))
        }
    }

    func entry() async -> Entry {
        let api = Self.api
        guard let request = api.request(token: WidgetKeychain.token()) else { return Entry(problem: .accessMissing) }
        // NoRedirects: a 3xx reaches `outcome` as "access missing", and no header follows it.
        let answer = try? await URLSession.shared.data(for: request, delegate: NoRedirects())
        switch api.outcome(data: answer?.0, response: answer?.1) {
        case .dueSoon(let dueSoon):
            UserDefaults.standard.set(answer?.0, forKey: Self.lastKey)
            return Entry(dueSoon: dueSoon)
        case .accessMissing:
            return Entry(problem: .accessMissing)
        case .keepLast:
            let last = UserDefaults.standard.data(forKey: Self.lastKey).flatMap { try? DueSoon.decode($0) }
            return Entry(dueSoon: last, problem: .stale)
        }
    }
}

extension DueSoon {
    /// The widget gallery's preview: made-up deadlines, never real ones.
    static let sample = try? DueSoon.decode(Data("""
        {"generated_at":"2026-12-13T09:00:00+01:00","days":90,"count":3,"deadlines":[
        {"date":"\(Self.day(in: 2))","kind":"cancel_by","provider":"Musterversicherung AG","contract_id":1,"guess":false},
        {"date":"\(Self.day(in: 12))","kind":"fixed_price_ends","provider":"Stadtwerke Musterstadt","contract_id":2,"guess":false},
        {"date":"\(Self.day(in: 40))","kind":"ends","provider":"Mustermobil","contract_id":3,"guess":false}]}
        """.utf8))

    private static func day(in days: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: days, to: .now)!
        return date.formatted(.iso8601.year().month().day())
    }
}

struct DueSoonView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if entry.problem == .accessMissing {
            Message(title: String(localized: "Widget access missing"), detail: String(localized: "Open Money › key button"))
                .widgetURL(AppLink.widgetAccess)
        } else if let dueSoon = entry.dueSoon {
            Group {
                switch family {
                case .accessoryRectangular: LockScreen(dueSoon: dueSoon, now: entry.date)
                case .systemMedium: Medium(dueSoon: dueSoon, stale: entry.problem == .stale, now: entry.date)
                default: Small(dueSoon: dueSoon, stale: entry.problem == .stale, now: entry.date)
                }
            }
            .widgetURL(AppLink.url(path: "/"))
        } else {
            Message(title: String(localized: "Money not reachable"), detail: "")
                .widgetURL(AppLink.url(path: "/"))
        }
    }
}

/// Days left, orange with a symbol within a week (decision 7): never green or red, and the words carry it too.
struct DaysLeft: View {
    let days: Int
    var font: Font = .caption.weight(.semibold)

    var body: some View {
        let urgent = DueSoon.isUrgent(days)
        HStack(spacing: 2) {
            if urgent { Image(systemName: "exclamationmark.circle.fill") }
            Text(DueSoon.daysLeftText(days)).monospacedDigit()
        }
        .font(font)
        .foregroundStyle(urgent ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
        .lineLimit(1)
    }
}

/// The soonest deadline (DW-1).
struct Small: View {
    let dueSoon: DueSoon
    let stale: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let first = dueSoon.deadlines.first {
                DaysLeft(days: first.daysLeft(from: now), font: .title3.weight(.bold))
                    .minimumScaleFactor(0.7)
                Text(first.provider)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .privacySensitive()
                Text("\(first.label) · \(first.dateText())")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 0)
                if let more = dueSoon.moreText { Text(more).font(.caption2).foregroundStyle(.secondary) }
            } else {
                Text(dueSoon.emptyText).font(.subheadline)
                Spacer(minLength: 0)
            }
            if stale { StaleLine(dueSoon: dueSoon, now: now) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Up to four deadlines, each opening its Contract (DW-2, DW-10).
struct Medium: View {
    let dueSoon: DueSoon
    let stale: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if dueSoon.deadlines.isEmpty {
                Text(dueSoon.emptyText).font(.subheadline)
            }
            ForEach(Array(dueSoon.deadlines.prefix(4).enumerated()), id: \.offset) { _, deadline in
                Link(destination: AppLink.url(path: "/contracts/\(deadline.contractID)")) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(deadline.provider).font(.caption.weight(.semibold)).privacySensitive()
                            Text(deadline.label).font(.caption2).foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 4)
                        DaysLeft(days: deadline.daysLeft(from: now))
                    }
                }
            }
            Spacer(minLength: 0)
            Text(([dueSoon.countText, dueSoon.timeText(now: now)] + (stale ? ["not updated"] : [])).joined(separator: " · "))
                .font(.caption2).foregroundStyle(stale ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// No provider: anyone holding the locked iPhone sees it (DW-3).
struct LockScreen: View {
    let dueSoon: DueSoon
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Due soon").font(.headline)
            if let first = dueSoon.deadlines.first {
                let next = "Next: \(DueSoon.daysLeftText(first.daysLeft(from: now)))"
                // The short kind after the days left when it fits (spec "Lock Screen, rectangular").
                ViewThatFits(in: .horizontal) {
                    Text("\(next) · \(first.label)")
                    Text(next)
                }
                .lineLimit(1)
                Text(dueSoon.lockScreenCountText).foregroundStyle(.secondary)
            } else {
                Text(dueSoon.emptyText).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StaleLine: View {
    let dueSoon: DueSoon
    let now: Date

    var body: some View {
        Text("\(dueSoon.timeText(now: now)) · not updated").font(.caption2).foregroundStyle(.orange).lineLimit(1)
    }
}

struct Message: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.bold())
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
