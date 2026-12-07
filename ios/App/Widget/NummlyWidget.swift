// NummlyWidget.swift Today's dishes on the Home Screen, for the child on
// screen in the app: the meal alone (small) or the meal and the snack (medium).

import SwiftUI
import UIKit
import WidgetKit

@main
struct NummlyWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: TodayProvider()) { entry in
            TodayView(entry: entry)
                .containerBackground(Palette.canvas, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Today’s dishes, adapted for your child.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let day: WidgetSnapshot.Day?
}

/// One entry per day left in the week: the widget turns the page at
/// midnight without the app.
struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, snapshot: nil, day: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let snap = WidgetSnapshot.load()
        completion(TodayEntry(date: .now, snapshot: snap, day: Self.day(.now, in: snap)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let snap = WidgetSnapshot.load()
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        let entries = (0..<7).compactMap { k -> TodayEntry? in
            guard let d = cal.date(byAdding: .day, value: k, to: start) else { return nil }
            return TodayEntry(date: k == 0 ? .now : d, snapshot: snap, day: Self.day(d, in: snap))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private static func day(_ date: Date, in snap: WidgetSnapshot?) -> WidgetSnapshot.Day? {
        snap?.days.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }
}

/// The app's colours, fixed: a widget has no access to the app's palette.
enum Palette {
    static let canvas = Color(red: 0.984, green: 0.976, blue: 0.965)
    static let ink = Color(red: 0.09, green: 0.078, blue: 0.059)
    static let ink2 = Color(red: 0.42, green: 0.388, blue: 0.353)
    static let brand = Color(red: 0.753, green: 0.227, blue: 0.125)
    static let yes = Color(red: 0.094, green: 0.459, blue: 0.251)
    static let swap = Color(red: 0.584, green: 0.341, blue: 0)
}

struct TodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    var body: some View {
        if let snap = entry.snapshot, !snap.premium {
            locked
        } else if let snap = entry.snapshot, let day = entry.day, let meal = day.items.first {
            if family == .systemSmall {
                small(meal, snap: snap)
            } else {
                medium(day, snap: snap)
            }
        } else {
            empty
        }
    }

    private func photo(_ item: WidgetSnapshot.Item) -> some View {
        ZStack {
            Palette.ink2.opacity(0.15)
            if let file = item.image, let dir = WidgetSnapshot.directory,
               let img = UIImage(contentsOfFile: dir.appendingPathComponent(file).path) {
                Image(uiImage: img).resizable().scaledToFill()
            }
        }
    }

    private var badge: some View {
        Group {
            if let dir = WidgetSnapshot.directory,
               let img = UIImage(contentsOfFile: dir.appendingPathComponent("badge.png").path) {
                Image(uiImage: img).resizable().scaledToFit()
            } else {
                Circle().fill(Palette.brand)
            }
        }
    }

    private func small(_ meal: WidgetSnapshot.Item, snap: WidgetSnapshot) -> some View {
        ZStack(alignment: .bottomLeading) {
            photo(meal)
            LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.62)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Text("Today")
                    .font(.system(size: 10, weight: .heavy))
                    .textCase(.uppercase)
                    .kerning(1)
                    .opacity(0.9)
                Text(meal.name)
                    .font(.system(size: 15, weight: .heavy))
                    .lineLimit(2)
            }
            .foregroundStyle(.white)
            .padding(12)
        }
        .overlay(alignment: .topLeading) {
            badge.frame(width: 30, height: 30).padding(9)
        }
    }

    private func medium(_ day: WidgetSnapshot.Day, snap: WidgetSnapshot) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    badge.frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 0) {
                        /* Redacted on a locked screen and in StandBy. */
                        Text(verbatim: snap.childName)
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(Palette.ink)
                            .privacySensitive()
                        Text(day.date, format: .dateTime.weekday(.wide))
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.ink2)
                    }
                }
                Spacer(minLength: 0)
                Text("Today")
                    .font(.system(size: 10, weight: .heavy))
                    .textCase(.uppercase)
                    .kerning(1)
                    .foregroundStyle(Palette.brand)
                Text(summary(day))
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
            .frame(width: 104, alignment: .leading)
            VStack(spacing: 8) {
                ForEach(Array(day.items.prefix(2).enumerated()), id: \.offset) { _, item in
                    ZStack(alignment: .leading) {
                        photo(item)
                        LinearGradient(colors: [.black.opacity(0.58), .clear], startPoint: .leading, endPoint: .trailing)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.meal ? LocalizedStringKey("Meal") : LocalizedStringKey("Snack"))
                                .font(.system(size: 9, weight: .heavy))
                                .textCase(.uppercase)
                                .opacity(0.85)
                            Text(item.name)
                                .font(.system(size: 12, weight: .heavy))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .padding(12)
    }

    /// "2 recipes, both ready", "1 swap to make".
    private func summary(_ day: WidgetSnapshot.Day) -> String {
        let ready = day.items.filter(\.ready).count
        if ready == day.items.count {
            return String(format: String(localized: "%lld recipes, all ready"), day.items.count)
        }
        return day.items.first { !$0.ready && !$0.verdict.isEmpty }?.verdict
            ?? String(format: String(localized: "%lld recipes"), day.items.count)
    }

    private var locked: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "lock.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.brand)
            Spacer(minLength: 0)
            Text("Nummly Premium")
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(Palette.ink)
            Text("Today’s dishes on your Home Screen.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.ink2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Text("Nummly")
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(Palette.brand)
            Text("Open the app to fill this widget.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.ink2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
    }
}
