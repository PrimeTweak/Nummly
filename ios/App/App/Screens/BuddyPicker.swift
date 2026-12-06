// BuddyPicker.swift A child's buddy: the sheet that picks one, its tiles,
// and the strip on the Family card that leads to it.

import SwiftUI

extension AppState {
    /// A buddy this child can keep: every one with the subscription, and the
    /// one already saved once it has ended.
    func buddyIsOpen(_ buddy: Buddy, for profileID: String) -> Bool {
        subscribed || profiles.first { $0.id == profileID }?.buddy == buddy
    }

    /// The child a buddy shortcut opens: the one selected, even in family mode.
    var buddyChild: ChildProfile? {
        profiles.first { $0.id == activeProfileID } ?? profiles.first
    }
}

/// The initial and the eleven buddies, a large preview that says hi, and the
/// button that keeps the choice. Without the subscription a buddy is tried
/// on, and keeping it opens the subscription.
struct BuddyPicker: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let profile: ChildProfile
    /// Saved at once from the Family card; written into the draft from the editor.
    let keep: (Buddy?) -> Void

    /// The look last tapped; until a tap, the one saved.
    @State private var tapped: Buddy?? = nil
    @State private var showPaywall = false

    private var choice: Buddy? { tapped ?? profile.buddy }

    private var locked: Bool {
        guard let choice else { return false }
        return !app.buddyIsOpen(choice, for: profile.id)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                preview
                    .padding(.top, 18)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 18) {
                    BuddyTile(buddy: nil, firstName: profile.firstName, chosen: choice == nil, locked: false) {
                        tapped = .some(nil)
                    }
                    ForEach(Buddy.allCases) { b in
                        BuddyTile(buddy: b, firstName: profile.firstName, chosen: choice == b,
                                  locked: !app.buddyIsOpen(b, for: profile.id)) { tapped = .some(b) }
                    }
                }
                .padding(.top, 26)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { footer }
        .sensoryFeedback(.selection, trigger: choice)
        .animation(.soft(0.22), value: choice)
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
        .task { if !app.subscribed { await app.subscription.load() } }
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack {
            Text(String(format: String(localized: "%@’s buddy"), profile.firstName))
                .scaledFont(Type.title)
                .foregroundStyle(Tone.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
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
    }

    /// The choice, large, and its first words. A buddy hops when tapped.
    private var preview: some View {
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                if let choice {
                    BuddyBadge(buddy: choice, size: 118, lively: true, pokes: true)
                        .shadow(color: choice.tint.opacity(0.3), radius: 16, y: 8)
                    SayHi(line: String(format: String(localized: "Hi %@! I’ll be on your recipes."), profile.firstName))
                } else {
                    InitialBadge(name: profile.firstName, size: 118)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 132)
            Text(choice?.name ?? String(localized: "Initial"))
                .scaledFont(Type.heading, weight: .bold)
                .foregroundStyle(Tone.text)
                .padding(.top, 6)
            if choice != nil {
                Text("Tap it to say hi")
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text3)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                if locked {
                    showPaywall = true
                } else {
                    keep(choice)
                    dismiss()
                }
            } label: {
                Text(cta)
                    .scaledFont(Type.heading, weight: .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.tapTarget + 6)
            }
            .buttonStyle(PrimaryButton())
            if !app.subscribed {
                Text("Try them all on. Premium keeps the one you pick.")
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.text3)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .softFooter()
    }

    private var cta: String {
        let name = choice?.name ?? String(localized: "the initial")
        if locked {
            if let days = app.subscription.trialDays {
                return String(format: String(localized: "Keep %@ · %lld days free"), name, days)
            }
            return String(format: String(localized: "Keep %@ · Subscribe"), name)
        }
        if choice == profile.buddy { return String(localized: "Done") }
        return String(format: String(localized: "Keep %@"), name)
    }
}

/// The buddy's first words, in a bubble that points at it.
private struct SayHi: View {
    let line: String

    var body: some View {
        Text(line)
            .scaledFont(Type.secondary, weight: .medium)
            .foregroundStyle(Tone.text)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 150, alignment: .leading)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(alignment: .leading) {
                Rectangle()
                    .fill(Tone.surface)
                    .frame(width: 12, height: 12)
                    .rotationEffect(.degrees(45))
                    .offset(x: -5)
            }
            .background(Tone.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Tone.text.opacity(0.07), radius: 10, y: 3)
            .transition(.scale(scale: 0.9, anchor: .leading).combined(with: .opacity))
    }
}

/// One look to pick: a ring on the chosen one, a padlock on one the
/// subscription holds.
struct BuddyTile: View {
    let buddy: Buddy?
    let firstName: String
    let chosen: Bool
    let locked: Bool
    let pick: () -> Void

    var body: some View {
        let name = buddy?.name ?? String(localized: "Initial")
        Button(action: pick) {
            VStack(spacing: 7) {
                Group {
                    if let buddy {
                        BuddyBadge(buddy: buddy, size: 60)
                    } else {
                        InitialBadge(name: firstName, size: 60)
                    }
                }
                .overlay {
                    Circle()
                        .strokeBorder(chosen ? Tone.text : Color.clear, lineWidth: 3)
                        .padding(-6)
                }
                .overlay(alignment: .bottomTrailing) {
                    if locked { LockDot().offset(x: 3, y: 3) }
                }
                .scaleEffect(chosen ? 1.06 : 1)
                Text(name)
                    .scaledFont(Type.caption, weight: chosen ? .bold : .medium)
                    .foregroundStyle(chosen ? Tone.text : Tone.text2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.soft(0.2), value: chosen)
        .accessibilityLabel(locked ? String(format: String(localized: "%@, with Premium"), name) : name)
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }
}

/// The padlock on a look the subscription holds.
struct LockDot: View {
    var size: CGFloat = 21
    var ring: Color = Tone.canvas

    var body: some View {
        Image(systemName: "lock.fill")
            .scaledFont(size * 0.45, weight: .bold)
            .foregroundStyle(Tone.onFill)
            .frame(width: size, height: size)
            .background(Tone.brandFill, in: Circle())
            .overlay { Circle().strokeBorder(ring, lineWidth: 2.5) }
            .accessibilityHidden(true)
    }
}

/// On a child's card until a buddy is chosen. Without the subscription it
/// stays, padlocked, and leads to the try-on.
struct BuddyStrip: View {
    let firstName: String
    let open: Bool
    let action: () -> Void

    private static let faces: [Buddy] = [.miette, .strawberry, .broccoli]

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                HStack(spacing: -10) {
                    ForEach(Array(Self.faces.enumerated()), id: \.element) { i, b in
                        BuddyBadge(buddy: b, size: 32)
                            .zIndex(Double(Self.faces.count - i))
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !open { LockDot(size: 18, ring: Tone.surface).offset(x: 4, y: 4) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: String(localized: "Give %@ a buddy"), firstName))
                        .scaledFont(Type.secondary, weight: .bold)
                        .foregroundStyle(Tone.upsellText)
                    if open {
                        Text(String(format: String(localized: "%lld friends to choose from"), Buddy.allCases.count))
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.upsellText2)
                    } else {
                        Label("Premium · try them on", systemImage: "lock.fill")
                            .labelStyle(TightLabel())
                            .scaledFont(Type.caption, weight: .semibold)
                            .foregroundStyle(Tone.brand)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                Spacer(minLength: 6)
                Group {
                    if open { Text("Choose ›") } else { Text("Try ›") }
                }
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.brand)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Tone.upsellField, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// A small icon tight against its text.
private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}
