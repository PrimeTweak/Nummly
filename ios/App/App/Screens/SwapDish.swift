// SwapDish.swift Another dish in a recipe's place this week, three times a
// week at most, among the ones that fit the child.

import SwiftUI

/// Under a recipe of this week: the way to swap it, and how many swaps are left.
struct SwapDishRow: View {
    @Environment(AppState.self) private var app
    let recipe: Recipe
    let swapped: () -> Void
    @State private var open = false
    @State private var showPaywall = false

    var body: some View {
        VStack(spacing: 0) { button }
            .padding(.top, 22)
            .sheet(isPresented: $open) { SwapDishSheet(recipe: recipe, swapped: swapped) }
            .sheet(isPresented: $showPaywall) { PaywallScreen() }
    }

    private var button: some View {
        Button {
            if app.subscribed { open = true } else { showPaywall = true }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "arrow.left.arrow.right")
                    .scaledFont(Type.secondary, weight: .bold)
                    .foregroundStyle(Tone.brand)
                    .frame(width: 34, height: 34)
                    .background(Tone.brand.opacity(0.1), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("Not this one? Swap this dish")
                        .scaledFont(Type.body, weight: .semibold)
                        .foregroundStyle(Tone.text)
                    Text(app.subscribed
                         ? String(format: String(localized: "%lld of %lld swaps left this week"), app.swapsLeft, AppState.swapsPerWeek)
                         : String(localized: "With Premium"))
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                }
                Spacer(minLength: 6)
                Image(systemName: app.subscribed ? "chevron.right" : "lock.fill")
                    .scaledFont(Type.caption, weight: .bold)
                    .foregroundStyle(app.subscribed ? Tone.text3 : Tone.brand)
            }
            .padding(14)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct SwapDishSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let recipe: Recipe
    let swapped: () -> Void
    @State private var working: String?

    var body: some View {
        let child = app.activeProfile
        let options = app.swapOptions(for: recipe)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(slot).eyebrow()
                        Text("Swap this dish")
                            .scaledFont(Type.title)
                            .foregroundStyle(Tone.text)
                    }
                    Spacer(minLength: 8)
                    Button(role: .close) { dismiss() } label: {
                        Image(systemName: "xmark")
                            .scaledFont(Type.secondary, weight: .bold)
                            .foregroundStyle(Tone.text)
                            .frame(width: 36, height: 36)
                            .tapArea(36)
                    }
                    .buttonStyle(.plain)
                    .glass(Circle())
                    .accessibilityLabel(Text("Close"))
                }

                HStack(spacing: 12) {
                    thumb(recipe, child: child, size: 52)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Planned")
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.text2)
                        Text(recipe.name)
                            .scaledFont(Type.body, weight: .semibold)
                            .strikethrough()
                            .foregroundStyle(Tone.text2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(Tone.text.opacity(0.04), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.top, 16)

                HStack {
                    Text(String(format: String(localized: "Instead, for %@"), child.firstName)).eyebrow()
                    Spacer(minLength: 8)
                    counter
                }
                .padding(.top, 22)
                .padding(.bottom, 4)

                if app.swapsLeft == 0 {
                    Text("No swaps left this week. They come back on Monday.")
                        .scaledFont(Type.secondary)
                        .foregroundStyle(Tone.text2)
                        .padding(.top, 10)
                } else if options.isEmpty {
                    Text("Nothing else fits this child for this slot right now.")
                        .scaledFont(Type.secondary)
                        .foregroundStyle(Tone.text2)
                        .padding(.top, 10)
                } else {
                    ForEach(options, id: \.id) { r in option(r, child: child) }
                }

                MietteSays(pose: .happy, line: String(localized: "Three swaps a week, so the week stays balanced. They come back on Monday."), size: 46)
                    .padding(.top, 20)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .presentationDragIndicator(.visible)
    }

    /// "Wednesday · Meal".
    private var slot: String {
        let day = app.day(of: recipe.id).map { String(localized: WeekDay.fullValues[$0]) } ?? ""
        let course = recipe.isMeal ? String(localized: "Meal") : String(localized: "Snack")
        return day.isEmpty ? course : day + " · " + course
    }

    /// Three dots, one per swap, filled while it is left.
    private var counter: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                ForEach(0..<AppState.swapsPerWeek, id: \.self) { i in
                    Circle()
                        .fill(i < app.swapsLeft ? Tone.brand : Color.clear)
                        .overlay { Circle().strokeBorder(Tone.brand, lineWidth: 1.5) }
                        .frame(width: 7, height: 7)
                }
            }
            Text(String(format: String(localized: "%lld of %lld left"), app.swapsLeft, AppState.swapsPerWeek))
                .scaledFont(Type.caption, weight: .bold)
        }
        .foregroundStyle(Tone.brand)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Tone.brand.opacity(0.1), in: Capsule())
    }

    private func option(_ r: Recipe, child: ChildProfile) -> some View {
        Button {
            working = r.id
            Task {
                await app.swap(recipe, for: r)
                working = nil
                dismiss()
                swapped()
            }
        } label: {
            HStack(spacing: 12) {
                thumb(r, child: child, size: 64)
                VStack(alignment: .leading, spacing: 6) {
                    Text(r.name)
                        .scaledFont(Type.body, weight: .semibold)
                        .foregroundStyle(Tone.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let res = app.liteResult(for: r, profile: child) {
                        Text(Verdict.token(res))
                            .scaledFont(Type.caption, weight: .bold)
                            .foregroundStyle(Tone.onFill)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(res.status == .asIs ? Tone.yesFill : Tone.swapFill, in: Capsule())
                    }
                }
                Spacer(minLength: 6)
                Group {
                    if working == r.id {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.left.arrow.right")
                            .scaledFont(Type.secondary, weight: .bold)
                            .foregroundStyle(Tone.brand)
                    }
                }
                .frame(width: 34, height: 34)
                .background(Tone.brand.opacity(0.1), in: Circle())
            }
            .padding(10)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(working != nil)
        .padding(.top, 10)
    }

    private func thumb(_ r: Recipe, child: ChildProfile, size: CGFloat) -> some View {
        Group {
            if let res = app.liteResult(for: r, profile: child) {
                RecipeVisual(recipe: r, result: res, compact: true)
            } else {
                Tone.text.opacity(0.06)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
