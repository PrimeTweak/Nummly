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
        VStack(alignment: .leading, spacing: 0) {
            progress
            stepLabel
            stepText
            stepPhoto
            swapReminder
            Spacer(minLength: 16)
            timerCard
            ingredientsButton
                .frame(maxWidth: .infinity)
            controls
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .background(Tone.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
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

    private var progress: some View {
        HStack(spacing: 5) {
            ForEach(0..<steps.count, id: \.self) { i in
                Capsule()
                    .fill(i <= step ? Tone.brand : Tone.text.opacity(0.13))
                    .frame(height: 4)
            }
        }
        .animation(.soft(0.25), value: step)
    }

    private var stepLabel: some View {
        Text(String(format: String(localized: "Step %lld of %lld · for %@"),
                    step + 1, steps.count, firstName))
            .eyebrow(Tone.brand)
            .padding(.top, 24)
    }

    private var stepText: some View {
        Text(steps.indices.contains(step) ? steps[step] : "")
            .scaledFont(Type.display, weight: .semibold)
            .lineSpacing(5)
            .foregroundStyle(Tone.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 15)
            .contentTransition(.opacity)
            .id(step)
    }

    /// The drawing of the step's verb; a verb in no family shows the photo.
    @ViewBuilder
    private var stepPhoto: some View {
        if StepVerbs.family(for: steps[step]) != nil {
            StepVerbView(step: steps[step])
                .frame(width: 220, height: 220)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                .id(step)
                .transition(.opacity)
        } else {
            RecipeVisual(recipe: recipe, result: result)
                .frame(height: 130)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
                .padding(.top, 24)
        }
    }

    /// The swaps this step uses, with their ratios: "flax instead of egg"
    /// needs "15 ml plus 45 ml of water".
    @ViewBuilder
    private var swapReminder: some View {
        let relevant = swapsForCurrentStep
        if !relevant.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                Text("→")
                    .scaledFont(Type.body, weight: .bold)
                    .foregroundStyle(Tone.swap)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(relevant, id: \.listID) { i in
                        VStack(alignment: .leading, spacing: 2) {
                            /* Ink on the wash; the arrow carries the amber. */
                            Text(String(format: String(localized: "%@ replaces %@."),
                                        i.toName ?? "", i.name))
                                .scaledFont(Type.secondary, weight: .semibold)
                                .foregroundStyle(Tone.text)
                            if let ratio = i.ratio {
                                Text(ratio)
                                    .scaledFont(Type.secondary)
                                    .foregroundStyle(Tone.text2)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(17)
            .background {
                RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
                    .fill(LinearGradient(colors: [Tone.swap.opacity(0.13), Tone.swap.opacity(0.045)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
                            .strokeBorder(Tone.swap.opacity(0.24), lineWidth: 1)
                    }
            }
            .padding(.top, 24)
        }
    }

    @ViewBuilder
    private var timerCard: some View {
        if let minutes = minutesInStep(step) {
            HStack(spacing: 15) {
                Text(clock)
                    .scaledFont(Type.display, weight: .bold, design: .monospaced)
                    .foregroundStyle(Tone.text)
                    .monospacedDigit()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Timer")
                        .scaledFont(Type.secondary, weight: .semibold)
                        .foregroundStyle(Tone.text)
                    Text(running ? String(localized: "Running") : String(format: String(localized: "%lld minutes"), minutes))
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                }
                Spacer(minLength: 8)
                Button {
                    /* A finished timer starts over at the step's duration. */
                    let left = secondsLeft ?? 0
                    if running { pauseTimer() } else { startTimer(seconds: left > 0 ? left : minutes * 60) }
                } label: {
                    Image(systemName: running ? "pause.fill" : "play.fill")
                        .scaledFont(Type.body, weight: .bold)
                        .foregroundStyle(Tone.canvas)
                        .frame(width: 42, height: 42)
                        .background(Tone.text, in: Circle())
                        .tapArea(42)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(running ? Text("Pause timer") : Text("Start timer"))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .card()
        }
    }

    private var controls: some View {
        HStack(spacing: 11) {
            Button {
                withAnimation(.soft(0.25)) { back() }
            } label: {
                Image(systemName: step == 0 ? "xmark" : "chevron.left")
                    .scaledFont(Type.heading, weight: .semibold)
                    .foregroundStyle(Tone.text2)
                    .frame(width: 74, height: 58)
                    .background(Tone.text.opacity(0.055), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Back"))

            Button {
                withAnimation(.soft(0.25)) { forward() }
            } label: {
                Text(step == steps.count - 1 ? "Done" : "Next step")
            }
            .buttonStyle(PrimaryButton(height: 58))
        }
        .padding(.top, 15)
        .padding(.bottom, 30)
    }

    /// The ingredient list in a sheet, without leaving the step.
    private var ingredientsButton: some View {
        Button { showIngredients = true } label: {
            HStack(spacing: 5) {
                Image(systemName: "list.bullet")
                Text("Ingredients")
            }
            .scaledFont(Type.caption, weight: .semibold)
            .foregroundStyle(Tone.text2)
            .frame(height: Layout.tapTarget)
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Logic

    /// Only the swaps whose replacement is named in this step.
    private var swapsForCurrentStep: [AdaptedIngredient] {
        guard steps.indices.contains(step) else { return [] }
        let t = steps[step].lowercased()
        return result.ingredients.filter { i in
            i.status == .swapped && (i.toName.map { t.contains($0.lowercased()) } ?? false)
        }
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

/// The adapted ingredients, read-only, for a glance mid-step.
private struct IngredientsSheet: View {
    let ingredients: [AdaptedIngredient]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ingredients").eyebrow().padding(.bottom, 10)
                ForEach(ingredients.filter { $0.status != .omitted }) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(i.displayQuantity)
                            .scaledFont(Type.caption, weight: .regular, design: .monospaced)
                            .foregroundStyle(Tone.text2)
                            .frame(width: 66, alignment: .leading)
                        Text(i.status == .swapped ? (i.toName ?? i.name) : i.name)
                            .scaledFont(Type.body)
                            .foregroundStyle(Tone.text)
                        if i.status == .swapped {
                            Text(String(format: String(localized: "replaces %@"), i.name))
                                .scaledFont(Type.note, weight: .semibold)
                                .foregroundStyle(Tone.swap)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                    Divider().overlay(Tone.hairline)
                }
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 26)
            .padding(.bottom, 30)
        }
        .background(Tone.canvas.ignoresSafeArea())
    }
}
