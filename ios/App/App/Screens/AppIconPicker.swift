// AppIconPicker.swift The face on the Home Screen: the classic icon, free, and
// ten Premium colourways of the same bitten n.

import SwiftUI
import UIKit

struct AppIconPicker: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var current = UIApplication.shared.alternateIconName
    @State private var showPaywall = false

    /// The raw value names the icon set and its preview image.
    private enum Choice: String, CaseIterable, Identifiable {
        case classic = "Classic", night = "Night", cream = "Cream", sage = "Sage", honey = "Honey",
             berry = "Berry", ocean = "Ocean", mono = "Mono", sunset = "Sunset", gold = "Gold", retro = "Retro"

        var id: Self { self }
        /// The asset names, nil for the main icon.
        var asset: String? { self == .classic ? nil : "AppIcon-" + rawValue }
        var preview: String { "IconPreview" + rawValue }
        var name: String {
            switch self {
            case .classic: return String(localized: "Classic")
            case .night: return String(localized: "Night")
            case .cream: return String(localized: "Cream")
            case .sage: return String(localized: "Sage")
            case .honey: return String(localized: "Honey")
            case .berry: return String(localized: "Berry")
            case .ocean: return String(localized: "Ocean")
            case .mono: return String(localized: "Mono")
            case .sunset: return String(localized: "Sunset")
            case .gold: return String(localized: "Gold")
            case .retro: return String(localized: "Retro")
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("App icon")
                        .scaledFont(Type.title)
                        .foregroundStyle(Tone.text)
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
                Text("Pick the face on your Home Screen.")
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.text2)
                    .padding(.top, 4)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 24) {
                    ForEach(Choice.allCases) { c in
                        Button { pick(c) } label: { tile(c) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.top, 22)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
        .presentationDragIndicator(.visible)
    }

    private func tile(_ c: Choice) -> some View {
        let chosen = current == c.asset
        return VStack(spacing: 8) {
            Image(c.preview)
                .resizable()
                .frame(width: 84, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(chosen ? Tone.text : .clear, lineWidth: 2.5)
                        .padding(-5)
                }
                .overlay(alignment: .bottomTrailing) {
                    if c.asset != nil && !app.subscribed { LockDot().offset(x: 4, y: 4) }
                }
                .shadow(color: .black.opacity(0.14), radius: 7, y: 4)
            Text(c.name)
                .scaledFont(Type.caption, weight: chosen ? .bold : .medium)
                .foregroundStyle(chosen ? Tone.text : Tone.text2)
        }
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }

    /// Without the subscription only the classic icon changes.
    private func pick(_ c: Choice) {
        guard c.asset == nil || app.subscribed else {
            showPaywall = true
            return
        }
        guard UIApplication.shared.supportsAlternateIcons, current != c.asset else { return }
        UIApplication.shared.setAlternateIconName(c.asset) { error in
            if error == nil { Task { @MainActor in current = c.asset } }
        }
    }
}
