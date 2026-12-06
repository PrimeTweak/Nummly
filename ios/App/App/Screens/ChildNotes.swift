// ChildNotes.swift A child's own word on a recipe: how they took it and a
// note in the parent's words. Kept on this phone.

import SwiftUI

/// Under a recipe: the selected child's reaction and note.
struct ChildNoteCard: View {
    @Environment(AppState.self) private var app
    let recipe: Recipe
    @State private var editing = false
    @State private var showPaywall = false

    var body: some View {
        if let child = app.buddyChild {
            let note = app.keepsakes.note(recipe.id, for: child.id)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    ProfileAvatar(profile: child, size: 30)
                    Text(String(format: String(localized: "%@’s note"), child.firstName))
                        .scaledFont(Type.body, weight: .bold)
                        .foregroundStyle(Tone.text)
                    Spacer(minLength: 6)
                    if !app.subscribed {
                        Label("Premium", systemImage: "lock.fill")
                            .scaledFont(Type.caption, weight: .semibold)
                            .foregroundStyle(Tone.brand)
                    } else if let note {
                        Text(note.updated.formatted(.dateTime.day().month(.abbreviated)))
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.text3)
                    }
                }
                HStack(spacing: 6) {
                    ForEach(Reaction.allCases) { r in
                        reactionButton(r, chosen: note?.reaction == r, child: child, note: note)
                    }
                }
                if let text = note?.text, !text.isEmpty {
                    Text(text)
                        .scaledFont(Type.body)
                        .foregroundStyle(Tone.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    if app.subscribed { editing = true } else { showPaywall = true }
                } label: {
                    Text((note?.text.isEmpty ?? true) ? LocalizedStringKey("Add a note") : LocalizedStringKey("Edit note"))
                        .scaledFont(Type.secondary, weight: .bold)
                        .foregroundStyle(Tone.brand)
                        .tapArea(18, .vertical)
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .card()
            .padding(.top, 22)
            .sensoryFeedback(.selection, trigger: note?.reaction)
            .sheet(isPresented: $editing) {
                NoteEditor(firstName: child.firstName, text: note?.text ?? "") { text in
                    var kept = note ?? RecipeNote(reaction: nil, text: "", updated: Date())
                    kept.text = text
                    kept.updated = Date()
                    app.keepsakes.setNote(kept, recipe: recipe.id, for: child.id)
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallScreen() }
        }
    }

    /// A second tap on the chosen reaction takes it back.
    private func reactionButton(_ r: Reaction, chosen: Bool, child: ChildProfile, note: RecipeNote?) -> some View {
        Button {
            guard app.subscribed else { showPaywall = true; return }
            var kept = note ?? RecipeNote(reaction: nil, text: "", updated: Date())
            kept.reaction = chosen ? nil : r
            kept.updated = Date()
            withAnimation(.soft(0.2)) { app.keepsakes.setNote(kept, recipe: recipe.id, for: child.id) }
        } label: {
            Label(r.label, systemImage: r.symbol)
                .scaledFont(Type.caption, weight: .bold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(chosen ? Tone.onFill : Tone.text2)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(chosen ? AnyShapeStyle(Tone.brandGradient) : AnyShapeStyle(Tone.text.opacity(0.05)),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }
}

/// The note in the parent's words.
private struct NoteEditor: View {
    @Environment(\.dismiss) private var dismiss
    let firstName: String
    @State var text: String
    let save: (String) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button("Cancel") { dismiss() }
                Spacer(minLength: 8)
                Text(String(format: String(localized: "%@’s note"), firstName))
                    .scaledFont(Type.heading, weight: .semibold)
                    .foregroundStyle(Tone.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Save") {
                    save(text.trimmingCharacters(in: .whitespacesAndNewlines))
                    dismiss()
                }
                .fontWeight(.semibold)
            }
            .scaledFont(Type.body)
            .tint(Tone.brand)
            TextEditor(text: $text)
                .scaledFont(Type.body)
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(12)
                .background(Tone.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(Layout.gutter)
        .background(Tone.canvas.ignoresSafeArea())
        .onAppear { focused = true }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
