// AppIconPicker.swift The face on the Home Screen: the classic icon, its
// night version, Miette or a buddy.

import SwiftUI
import UIKit

struct AppIconPicker: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var current = UIApplication.shared.alternateIconName
    @State private var showPaywall = false

    /// The asset names, nil for the main icon.
    private enum Choice: CaseIterable, Identifiable {
        case classic, night, miette, strawberry, broccoli, blueberry

        var id: Self { self }
        var asset: String? {
            switch self {
            case .classic: return nil
            case .night: return "AppIcon-Night"
            case .miette: return "AppIcon-Miette"
            case .strawberry: return "AppIcon-Strawberry"
            case .broccoli: return "AppIcon-Broccoli"
            case .blueberry: return "AppIcon-Blueberry"
            }
        }
        var name: String {
            switch self {
            case .classic: return String(localized: "Classic")
            case .night: return String(localized: "Night")
            case .miette: return Buddy.miette.name
            case .strawberry: return Buddy.strawberry.name
            case .broccoli: return Buddy.broccoli.name
            case .blueberry: return Buddy.blueberry.name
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

                MietteSays(pose: .delighted, line: String(localized: "Ooh, pick me! I’ll wave from your Home Screen."), size: 58)
                    .padding(.top, 30)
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
            preview(c)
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

    @ViewBuilder
    private func preview(_ c: Choice) -> some View {
        switch c {
        case .classic: Image("IconPreviewClassic").resizable()
        case .night: Image("IconPreviewNight").resizable()
        case .miette: art(Buddy.miette, MietteArt.rgb(0xFFF6EE), MietteArt.rgb(0xFFD9C6))
        case .strawberry: art(.strawberry, MietteArt.rgb(0xFFE6EC), MietteArt.rgb(0xF6AFC0))
        case .broccoli: art(.broccoli, MietteArt.rgb(0xEAF7E1), MietteArt.rgb(0xB7DE9C))
        case .blueberry: art(.blueberry, MietteArt.rgb(0xE9ECFF), MietteArt.rgb(0xB3BCF3))
        }
    }

    /// The same drawing and colours as the icon file itself.
    private func art(_ b: Buddy, _ top: Color, _ bottom: Color) -> some View {
        ZStack {
            LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            BuddyView(buddy: b, size: 66).offset(y: 3)
        }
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
