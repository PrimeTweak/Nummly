// CookingMode.swift One step at a time, with its drawing, the swaps it
// uses, a timer, and the rating at the end.

import SwiftUI
import UIKit
/* The system sound at the end of a timer. */
import AudioToolbox
import UserNotifications

struct CookingMode: View {
    let recipe: Recipe
    let result: AdaptedRecipe
    let firstName: String

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @State private var step = 0
    @State private var secondsLeft: Int?
    /// While the timer runs: when it reaches zero. A date rather than a
    /// count, so time spent with the phone locked still counts.
    @State private var endsAt: Date?
    @State private var askingForRating = false
    @State private var showIngredients = false

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var steps: [String] { result.steps.isEmpty ? recipe.steps : result.steps }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    stepLabel
                    stage
                    stepText
                    stepNotes
                    stepIngredients
                }
                .padding(.horizontal, Layout.gutter)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            timerCard
                .padding(.horizontal, Layout.gutter)
            controls
                .padding(.horizontal, Layout.gutter)
        }
        .background(Tone.canvas.ignoresSafeArea())
        /* The screen stays awake while a step is followed, on this screen
         * only. */
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            StepTimerAlert.cancel()
        }
        .onReceive(tick) { _ in advanceTimer() }
        .sheet(isPresented: $showIngredients) {
            IngredientsSheet(ingredients: result.ingredients)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $askingForRating, onDismiss: { dismiss() }) {
            HowWasIt(recipe: recipe, firstName: app.activeProfile.firstName)
                .presentationDetents([.height(420)])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Pieces

    /// Close, the steps as bars, and the full ingredient list.
    private var header: some View {
        HStack(spacing: 14) {
            Button(role: .close) { dismiss() } label: {
                Image(systemName: "xmark")
                    .scaledFont(Type.secondary, weight: .bold)
                    .foregroundStyle(Tone.text)
                    .frame(width: 40, height: 40)
                    .tapArea(40)
            }
            .buttonStyle(.plain)
            .glass(Circle())
            .accessibilityLabel(Text("Close"))
            HStack(spacing: 4) {
                ForEach(0..<steps.count, id: \.self) { i in
                    Capsule()
                        .fill(i <= step ? Tone.brand : Tone.text.opacity(0.13))
                        .frame(height: 4)
                }
            }
            .animation(.soft(0.25), value: step)
            .accessibilityHidden(true)
            Button { showIngredients = true } label: {
                Image(systemName: "list.bullet")
                    .scaledFont(Type.secondary, weight: .bold)
                    .foregroundStyle(Tone.text)
                    .frame(width: 40, height: 40)
                    .tapArea(40)
            }
            .buttonStyle(.plain)
            .glass(Circle())
            .accessibilityLabel(Text("Ingredients"))
        }
    }

    private var stepLabel: some View {
        Text(String(format: String(localized: "Step %lld of %lld · for %@"),
                    step + 1, steps.count, firstName))
            .eyebrow(Tone.brand)
            .padding(.top, 18)
    }

    /// The step's drawing on a warm stage; a verb in no family shows the photo.
    private var stage: some View {
        ZStack {
            LinearGradient(colors: [Tone.brand.opacity(0.05), Tone.brand.opacity(0.13)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if steps.indices.contains(step), StepVerbs.family(for: steps[step]) != nil {
                StepVerbView(step: steps[step])
                    .id(step)
                    .transition(.opacity)
            } else {
                RecipeVisual(recipe: recipe, result: result)
            }
        }
        .frame(height: 250)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.top, 10)
    }

    private var stepText: some View {
        Text(steps.indices.contains(step) ? steps[step] : "")
            .scaledFont(Type.title, weight: .semibold)
            .lineSpacing(4)
            .foregroundStyle(Tone.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 18)
            .contentTransition(.opacity)
            .id(step)
    }

    /// The engine's safety and caution notes: all of them on the first step,
    /// then each on the steps that use the ingredient it names.
    private var stepAlerts: [Alert] {
        let notes = result.alerts.filter { $0.level == .safety || $0.level == .caution }
        guard step > 0 else { return notes }
        let names = ingredientsInStep.map { ($0.toName ?? $0.name).lowercased() }
        return notes.filter { a in names.contains { a.message.lowercased().contains($0) } }
    }

    @ViewBuilder
    private var stepNotes: some View {
        let notes = stepAlerts
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(notes) { a in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: a.level.symbol)
                            .scaledFont(Type.secondary, weight: .semibold)
                            .foregroundStyle(a.level.color)
                            .frame(width: 18)
                            .padding(.top, 1)
                        Text(a.message)
                            .scaledFont(Type.secondary)
                            .foregroundStyle(Tone.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(a.level.color.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 16)
        }
    }

    /// The ingredients this step names, with their quantities; a swap in
    /// amber, with what it replaces and its ratio.
    @ViewBuilder
    private var stepIngredients: some View {
        let used = ingredientsInStep
        if !used.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Text("In this step").eyebrow()
                WrappingRow(spacing: 7, lineSpacing: 7) {
                    ForEach(used, id: \.listID) { i in IngredientChip(item: i) }
                }
                ForEach(used.filter { $0.status == .swapped }, id: \.listID) { i in
                    Text(String(format: String(localized: "%@ replaces %@."), i.toName ?? "", i.name)
                         + (i.ratio.map { " " + $0 } ?? ""))
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.swapInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 18)
        }
    }

    /// The step's minutes as a ring: full until started, emptying as it runs.
    @ViewBuilder
    private var timerCard: some View {
        if let minutes = minutesInStep(step) {
            let total = Double(minutes * 60)
            let left = Double(secondsLeft ?? minutes * 60)
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Tone.brand.opacity(0.14), lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: total > 0 ? left / total : 0)
                        .stroke(Tone.brand, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: left)
                    Image(systemName: "timer")
                        .scaledFont(Type.secondary, weight: .bold)
                        .foregroundStyle(Tone.brand)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 1) {
                    Text(clock)
                        .scaledFont(Type.title, weight: .bold)
                        .monospacedDigit()
                        .foregroundStyle(Tone.text)
                        .contentTransition(.numericText(countsDown: true))
                    Text(String(format: running ? String(localized: "of %lld min") : String(localized: "%lld min timer"), minutes))
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                }
                Spacer(minLength: 8)
                Button {
                    /* A finished timer starts over at the step's duration. */
                    let rest = secondsLeft ?? 0
                    if running { pauseTimer() } else { startTimer(seconds: rest > 0 ? rest : minutes * 60) }
                } label: {
                    Image(systemName: running ? "pause.fill" : "play.fill")
                        .scaledFont(Type.body, weight: .bold)
                        .foregroundStyle(Tone.canvas)
                        .frame(width: 46, height: 46)
                        .background(Tone.text, in: Circle())
                        .tapArea(46)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(running ? Text("Pause timer") : Text("Start timer"))
            }
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .padding(.vertical, 12)
            .card(24)
            .shadow(color: .black.opacity(0.06), radius: 14, y: 6)
            .padding(.top, 8)
        }
    }

    private var controls: some View {
        HStack(spacing: 11) {
            Button {
                withAnimation(.soft(0.25)) { back() }
            } label: {
                Image(systemName: "chevron.left")
                    .scaledFont(Type.heading, weight: .semibold)
                    .foregroundStyle(Tone.text2)
                    .frame(width: 72, height: 56)
                    .background(Tone.text.opacity(0.055), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(step == 0)
            .opacity(step == 0 ? 0.4 : 1)
            .accessibilityLabel(Text("Back"))

            Button {
                withAnimation(.soft(0.25)) { forward() }
            } label: {
                Text(step == steps.count - 1 ? "Done" : "Next step")
            }
            .buttonStyle(PrimaryButton(height: 56))
        }
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    // MARK: - Logic

    /// The ingredients this step names: the name as listed, or its last word
    /// ("pasta" for "wheat pasta") unless that word is too common to tell.
    private var ingredientsInStep: [AdaptedIngredient] {
        guard steps.indices.contains(step) else { return [] }
        let text = steps[step]
        return result.ingredients.filter { i in
            guard i.status != .omitted else { return false }
            let name = (i.toName ?? i.name).replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
            if Self.names(name, in: text) { return true }
            guard let head = name.lowercased().split(separator: " ").last.map(String.init),
                  head.count > 2, !Self.common.contains(head) else { return false }
            return Self.names(head, in: text)
        }
    }

    private static let common: Set<String> = ["oil", "water", "salt", "sugar", "powder", "milk", "butter", "flour"]

    /// The word or words as a whole, plural allowed, any case.
    private static func names(_ word: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: word)
        return text.range(of: "\\b" + escaped + "s?\\b", options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The duration written in the step, so the timer offers what the recipe
    /// asks for.
    private func minutesInStep(_ i: Int) -> Int? {
        guard steps.indices.contains(i) else { return nil }
        let t = steps[i]
        guard let m = t.range(of: #"(\d+)\s*(?:to\s*\d+\s*)?min"#,
                              options: .regularExpression) else { return nil }
        let digits = t[m].prefix { $0.isNumber }
        return Int(digits)
    }

    private var clock: String {
        let s = secondsLeft ?? (minutesInStep(step).map { $0 * 60 } ?? 0)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    private var running: Bool { endsAt != nil }

    /// At zero: a haptic and the system alert sound, since the parent is
    /// looking at the pan rather than the screen. Not again on coming back,
    /// once the notification has already rung.
    private func advanceTimer() {
        guard let end = endsAt else { return }
        let left = max(0, Int(end.timeIntervalSinceNow.rounded(.up)))
        secondsLeft = left
        guard left == 0 else { return }
        endsAt = nil
        StepTimerAlert.cancel()
        if end.timeIntervalSinceNow > -2 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            AudioServicesPlaySystemSound(1005)
        }
    }

    private func startTimer(seconds: Int) {
        guard seconds > 0 else { return }
        secondsLeft = seconds
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        endsAt = end
        StepTimerAlert.schedule(at: end, title: recipe.name)
    }

    private func pauseTimer() {
        advanceTimer()
        endsAt = nil
        StepTimerAlert.cancel()
    }

    private func stopTimer() {
        secondsLeft = nil
        endsAt = nil
        StepTimerAlert.cancel()
    }

    private func forward() {
        if step < steps.count - 1 {
            step += 1
            stopTimer()
        } else {
            /* After the last step: marked cooked whatever the rating, then
             * the rating is asked. */
            app.markCooked(recipe.id)
            askingForRating = true
        }
    }

    private func back() {
        if step > 0 {
            step -= 1
            stopTimer()
        } else {
            dismiss()
        }
    }
}

/// The timer's end as a local notification, heard with the phone locked or
/// the app in the background. In the foreground it stays silent: the screen
/// rings itself.
@MainActor
private enum StepTimerAlert {
    static let identifier = "nummly.timer"
    /// Bumped by every start and cancel, so a permission prompt answered
    /// after a pause schedules nothing.
    private static var generation = 0

    static func schedule(at end: Date, title: String) {
        generation += 1
        let mine = generation
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true,
                  mine == generation, end.timeIntervalSinceNow > 0 else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = String(localized: "The timer is done.")
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: end.timeIntervalSinceNow, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }

    static func cancel() {
        generation += 1
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

/// After the last step: five stars and a skip. Miette's face follows the
/// stars.
private struct HowWasIt: View {
    let recipe: Recipe
    let firstName: String
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Miette(pose: .rating(app.ratings[recipe.id]?.myRating), size: 84)
                .padding(.top, 18)
            Text("How was it?")
                .scaledFont(Type.title, weight: .bold)
                .foregroundStyle(Tone.text)
                .padding(.top, 2)
            Text(firstName.isEmpty ? recipe.name
                 : String(format: String(localized: "%@, for %@"), recipe.name, firstName))
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text2)
                .padding(.top, 5)

            RatingBlock(recipe: recipe, offersSignIn: false)
                .padding(.top, 22)
                .padding(.horizontal, Layout.gutter)

            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .scaledFont(Type.micro, weight: .bold)
                    .foregroundStyle(Tone.yes)
                Text("Cooked")
                    .scaledFont(Type.label, weight: .semibold)
                    .foregroundStyle(Tone.text)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Tone.yes.opacity(0.08), in: Capsule())
            .padding(.top, 20)

            Button { dismiss() } label: {
                Text("Skip")
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.text3)
                    .frame(height: Layout.tapTarget)
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .background(Tone.canvas.ignoresSafeArea())
    }
}

/// One ingredient of the step: its quantity and name; a swap in amber.
private struct IngredientChip: View {
    let item: AdaptedIngredient

    private var swapped: Bool { item.status == .swapped }

    var body: some View {
        HStack(spacing: 6) {
            if swapped {
                Image(systemName: "arrow.left.arrow.right")
                    .scaledFont(Type.micro, weight: .bold)
            }
            Text(item.displayQuantity)
                .scaledFont(Type.secondary, weight: .bold)
                .monospacedDigit()
            Text((item.toName ?? item.name).lowercased())
                .scaledFont(Type.secondary)
        }
        .foregroundStyle(swapped ? Tone.swapInk : Tone.text)
        .padding(.horizontal, 13)
        .frame(height: 34)
        .background(swapped ? Tone.swap.opacity(0.11) : Tone.surface, in: Capsule())
        .overlay { Capsule().strokeBorder(swapped ? Tone.swap.opacity(0.3) : Tone.hairline, lineWidth: 1) }
    }
}

/// The adapted ingredients, read-only, for a glance mid-step.
private struct IngredientsSheet: View {
    let ingredients: [AdaptedIngredient]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ingredients").eyebrow().padding(.bottom, 6)
                let shown = ingredients.filter { $0.status != .omitted }
                ForEach(shown) { i in
                    IngredientLine(item: i)
                    if i.id != shown.last?.id {
                        Divider().overlay(Tone.hairline).padding(.leading, 78)
                    }
                }
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 26)
            .padding(.bottom, 30)
        }
        .background(Tone.canvas.ignoresSafeArea())
    }
}
