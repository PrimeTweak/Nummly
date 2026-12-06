// Drawn as a Shape so it takes the theme colour at any size with no asset, no
// @2x/@3x, and no drift between light and dark. Mark.swift

import SwiftUI
import UIKit

/// The bitten n of the app icon, in the brand colour on whatever sits behind.
struct NummlyMark: View, Animatable {
    var size: CGFloat = 32

    /// How much of the bite is taken, 0 to 1. Animatable: the launch screen
    /// springs it from nothing so the letter is bitten rather than drawn.
    var bite: CGFloat = 1

    var animatableData: CGFloat {
        get { bite }
        set { bite = newValue }
    }

    var body: some View {
        Canvas { context, canvasSize in
            context.scaleBy(x: canvasSize.width / 100, y: canvasSize.height / 100)

            var letter = Path()
            letter.move(to: CGPoint(x: 30, y: 80))
            letter.addLine(to: CGPoint(x: 30, y: 24))
            letter.move(to: CGPoint(x: 30, y: 49))
            letter.addCurve(to: CGPoint(x: 51, y: 29),
                            control1: CGPoint(x: 30, y: 36), control2: CGPoint(x: 40, y: 29))
            letter.addCurve(to: CGPoint(x: 70, y: 50),
                            control1: CGPoint(x: 62, y: 29), control2: CGPoint(x: 70, y: 37))
            letter.addLine(to: CGPoint(x: 70, y: 80))
            var ink = letter.strokedPath(StrokeStyle(lineWidth: 17, lineCap: .round))

            /* The bite and its crumbs grow together from their own centres. */
            let taken = max(0, min(1, bite))
            if taken > 0 {
                var marks = Path()
                for (x, y, r) in Self.biteMarks {
                    marks.addEllipse(in: Self.circle(x, y, r * taken))
                }
                ink = ink.subtracting(marks)
                for (x, y, r) in Self.crumbs {
                    ink.addEllipse(in: Self.circle(x, y, r * taken))
                }
            }
            context.fill(ink, with: .color(Tone.brand))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static let biteMarks: [(CGFloat, CGFloat, CGFloat)] = [(66, 18.5, 6.8), (73.5, 23, 7.2), (78.5, 31, 6.8)]
    private static let crumbs: [(CGFloat, CGFloat, CGFloat)] = [(84, 16, 2.6), (88.5, 23.5, 1.7)]

    private static func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGRect {
        CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
    }
}


/// What shows while the engine loads its tables: the n is bitten, Miette
/// tumbles out of the bite, lands beside it and waves, then the name.
struct LaunchView: View {
    @State private var settled = false
    @State private var bitten = false
    /// 0 inside the bite, 1 popped out above it, 2 landed beside the letter.
    @State private var stage = 0
    @State private var named = false
    @State private var slow = false

    var body: some View {
        ZStack {
            Tone.canvas.ignoresSafeArea()

            VStack(spacing: 14) {
                ZStack {
                    NummlyMark(size: 116, bite: bitten ? 1 : 0)
                        .scaleEffect(settled ? 1 : 0.82)
                        .opacity(settled ? 1 : 0)

                    /* Offsets from the letter's centre: the bite, a hop above
                     * it, then the ground at the foot of the right stem. */
                    Miette(pose: stage == 2 ? .hello : .happy, size: 60)
                        .scaleEffect(stage == 0 ? 0.2 : (stage == 1 ? 0.75 : 1))
                        .offset(x: stage == 0 ? 27 : (stage == 1 ? 42 : 58),
                                y: stage == 0 ? -30 : (stage == 1 ? -52 : 23))
                        .opacity(stage == 0 ? 0 : 1)
                }
                /* The pair is centred, not the letter alone. */
                .offset(x: -20)

                Text(verbatim: "Nummly")
                    .scaledFont(Type.display, weight: .bold)
                    .kerning(-0.6)
                    .foregroundStyle(Tone.text)
                    .offset(y: named ? 0 : 7)
                    .opacity(named ? 1 : 0)
            }

            VStack {
                Spacer(minLength: 0)
                VStack(spacing: 8) {
                    Text("Getting this week ready")
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                    ProgressDots()
                }
                .opacity(slow ? 1 : 0)
                .padding(.bottom, 44)
            }
        }
        .task { await run() }
    }

    private func run() async {
        /* With less motion asked for, the end state at once: no fall. */
        guard !UIAccessibility.isReduceMotionEnabled else {
            settled = true; bitten = true; stage = 2; named = true; slow = true
            return
        }
        /* A settle, not a bounce: 0.82 up past 1 and back. The overshoot is
         * what makes it feel like an object landing rather than a fade. */
        withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { settled = true }

        try? await Task.sleep(for: .milliseconds(150))
        withAnimation(.spring(response: 0.34, dampingFraction: 0.5)) { bitten = true }

        try? await Task.sleep(for: .milliseconds(110))
        withAnimation(.easeOut(duration: 0.2)) { stage = 1 }

        /* The landing spring is loose on purpose: its overshoot is the bounce. */
        try? await Task.sleep(for: .milliseconds(200))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.5)) { stage = 2 }

        try? await Task.sleep(for: .milliseconds(380))
        withAnimation(.soft(0.3)) { named = true }

        try? await Task.sleep(for: .milliseconds(160))
        withAnimation(.easeOut(duration: 0.35)) { slow = true }
    }
}

/// Three dots that step forward with the real stages, not a spinner. A spinner
/// claims motion it does not have.
private struct ProgressDots: View {
    @State private var lit = 0
    private let tick = Timer.publish(every: 0.42, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(i < lit ? Tone.brand : Tone.text.opacity(0.14))
                    .frame(width: 5, height: 5)
            }
        }
        .onReceive(tick) { _ in
            withAnimation(.soft(0.2)) {
                lit = lit >= 3 ? 1 : lit + 1
            }
        }
    }
}
