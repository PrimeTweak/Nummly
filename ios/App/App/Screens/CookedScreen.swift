// CookedScreen.swift What was cooked, week by week, with the recipes the
// child loved on top and a way back to each one.

import SwiftUI

struct CookedScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.navigate) private var navigate
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false

    var body: some View {
        let child = app.buddyChild ?? app.activeProfile
        let history = app.cookedHistory().filter { !$0.ids.isEmpty }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton { dismiss() }
                    .padding(.bottom, 12)
                Text(String(format: String(localized: "Cooked for %@"), child.firstName))
                    .scaledFont(Type.display)
                    .foregroundStyle(Tone.text)

                if !app.subscribed {
                    PremiumNudge(title: String(localized: "Every dish, week after week"),
                                 line: String(format: String(localized: "What %@ ate and loved, and a way to make it again."), child.firstName),
                                 open: { showPaywall = true })
                        .padding(.top, 18)
                } else if history.isEmpty {
                    EmptyState(symbol: "fork.knife",
                               title: "Nothing cooked yet",
                               message: "Swipe a recipe on the week to mark it cooked. It lands here.",
                               pose: .happy)
                        .padding(.top, 30)
                } else {
                    favourites(child: child, history: history)
                    ForEach(history, id: \.offset) { week in
                        Text(weekTitle(week.offset))
                            .eyebrow()
                            .padding(.top, 22)
                            .padding(.bottom, 2)
                        ForEach(week.ids.compactMap { app.recipeByID($0) }, id: \.id) { r in
                            row(r, child: child)
                        }
                    }
                }
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
    }

    private func weekTitle(_ offset: Int) -> String {
        switch offset {
        case 0: return String(localized: "This week")
        case 1: return String(localized: "Last week")
        default: return String(format: String(localized: "%lld weeks ago"), offset)
        }
    }

    /// The loved ones, large, with how often they were made.
    @ViewBuilder
    private func favourites(child: ChildProfile, history: [(offset: Int, ids: [String])]) -> some View {
        let loved = app.keepsakes.loved(by: child.id).compactMap { app.recipeByID($0) }
        if !loved.isEmpty {
            Text("Favourites")
                .eyebrow()
                .padding(.top, 18)
                .padding(.bottom, 9)
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(loved, id: \.id) { r in
                        let made = history.filter { $0.ids.contains(r.id) }.count
                        Button { navigate(.recipe(r.id)) } label: { favourite(r, child: child, made: made) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Layout.gutter)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Layout.gutter)
        }
    }

    private func favourite(_ r: Recipe, child: ChildProfile, made: Int) -> some View {
        ZStack(alignment: .bottomLeading) {
            if let res = app.liteResult(for: r, profile: child) {
                RecipeVisual(recipe: r, result: res, compact: true)
            } else {
                Tone.text.opacity(0.06)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name)
                    .scaledFont(Type.secondary, weight: .bold)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if made > 0 {
                    Text(String(format: String(localized: "Made %lld×"), made))
                        .scaledFont(Type.caption)
                        .opacity(0.85)
                }
            }
            .foregroundStyle(.white)
            .padding(10)
        }
        .frame(width: 132, height: 150)
        .overlay(alignment: .topTrailing) {
            Image(systemName: "heart.fill")
                .scaledFont(Type.caption, weight: .bold)
                .foregroundStyle(Tone.brand)
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.92), in: Circle())
                .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
    }

    private func row(_ r: Recipe, child: ChildProfile) -> some View {
        let reaction = app.keepsakes.note(r.id, for: child.id)?.reaction
        return HStack(spacing: 12) {
            Group {
                if let res = app.liteResult(for: r, profile: child) {
                    RecipeVisual(recipe: r, result: res, compact: true)
                } else {
                    Tone.text.opacity(0.06)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name)
                    .scaledFont(Type.body, weight: .semibold)
                    .foregroundStyle(Tone.text)
                    .lineLimit(2)
                if let reaction {
                    Label(reaction.label, systemImage: reaction.symbol)
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                }
            }
            Spacer(minLength: 8)
            if reaction == .notAFan {
                Text("Skip next time")
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text3)
            } else {
                Button { navigate(.recipe(r.id)) } label: {
                    Text("Make again")
                        .scaledFont(Type.secondary, weight: .bold)
                        .foregroundStyle(Tone.brand)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Tone.brand.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
    }
}
