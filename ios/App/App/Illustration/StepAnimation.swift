// StepAnimation.swift The verb table that picks a step's scene, and the view
// that plays that scene on a loop.

import SwiftUI

// MARK: - The verb table

/// Reads data/step-verbs.json: family -> verbs. A step plays the family of
/// the first verb it opens with; a verb in no family plays nothing.
enum StepVerbs {
    private static let table: [String: String] = {
        guard let d = try? Resources.data("step-verbs", "json"),
              let raw = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        for (family, verbs) in raw where !family.hasPrefix("_") {
            for v in (verbs as? [String]) ?? [] { out[v.lowercased()] = family }
        }
        return out
    }()

    /// The family of a step, from its first six words: "In a large bowl,
    /// whisk" opens on the bowl.
    static func family(for step: String) -> String? {
        let words = step.lowercased()
            .split(whereSeparator: { !$0.isLetter })
            .prefix(6)
        for w in words { if let f = table[String(w)] { return f } }
        return nil
    }
}

// MARK: - The view

/// The scene for a step, or nothing when its verb is in no family. The scene
/// keeps its proportions and fills the space it is given. Under Reduce Motion
/// it holds one still frame.
struct StepVerbView: View {
    let step: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    /// When the scene appeared: every loop starts from its first moment.
    @State private var start = Date()

    var body: some View {
        if let scene = StepVerbs.family(for: step).flatMap(StepScene.init(rawValue:)) {
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion)) { timeline in
                let t = reduceMotion ? scene.stillAt : timeline.date.timeIntervalSince(start)
                let breath = CharacterMotion(at: timeline.date, since: .distantPast,
                                             pose: scene.pose, still: reduceMotion)
                Canvas { context, size in
                    let box = StepScene.box
                    let s = min(size.width / box.width, size.height / box.height)
                    context.translateBy(x: (size.width - box.width * s) / 2,
                                        y: (size.height - box.height * s) / 2)
                    context.scaleBy(x: s, y: s)
                    scene.draw(at: t, miette: breath, dark: scheme == .dark, in: context)
                }
            }
            .accessibilityHidden(true)
        }
    }
}
