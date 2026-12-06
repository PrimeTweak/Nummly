// WidgetFeed.swift Hands the week to the Home Screen widget: the seven days,
// their thumbnails and the child's badge, then asks the widget to redraw.

import SwiftUI
import UIKit
import WidgetKit

@MainActor
enum WidgetFeed {
    /// Written after each adaptation; a thumbnail already there is kept.
    static func publish(_ app: AppState) async {
        guard let dir = WidgetSnapshot.directory else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let monday = cal.date(byAdding: .day, value: -WeekDay.today, to: today) ?? today

        var days: [WidgetSnapshot.Day] = []
        for d in 0..<7 {
            var items: [WidgetSnapshot.Item] = []
            for r in app.recipes(on: d).prefix(2) {
                let pair = app.pairFor(for: r.id)
                let file = await thumbnail(r, in: dir)
                items.append(WidgetSnapshot.Item(name: r.name, meal: r.isMeal,
                                                 verdict: pair.map { Verdict.token($0.result) } ?? "",
                                                 ready: pair?.result.status == .asIs, image: file))
            }
            days.append(WidgetSnapshot.Day(date: cal.date(byAdding: .day, value: d, to: monday) ?? monday, items: items))
        }

        let child = app.activeProfile
        let renderer = ImageRenderer(content: ProfileAvatar(profile: child,
                                                            familyMode: app.familyMode && app.profiles.count > 1,
                                                            size: 64))
        renderer.scale = 3
        try? renderer.uiImage?.pngData()?.write(to: dir.appendingPathComponent("badge.png"), options: .atomic)

        WidgetSnapshot(childName: child.firstName, premium: app.subscribed, days: days).write()
        WidgetCenter.shared.reloadAllTimelines()

        /* Thumbnails of dishes no longer in the week go. */
        let used = Set(days.flatMap { $0.items.compactMap(\.image) })
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        for f in files where f.hasSuffix(".jpg") && !used.contains(f) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(f))
        }
    }

    /// A small copy of the recipe's photo, made once.
    private static func thumbnail(_ r: Recipe, in dir: URL) async -> String? {
        guard let source = r.thumb ?? r.image else { return nil }
        let name = r.id + ".jpg"
        let url = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: url.path) { return name }
        guard let img = await PhotoCache.shared.image(source) else { return nil }
        let side: CGFloat = 360
        let scale = side / max(1, min(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let data = small.jpegData(compressionQuality: 0.8) else { return nil }
        try? data.write(to: url, options: .atomic)
        return name
    }
}
