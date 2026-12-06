// FirstTastes.swift A log of the first time a child tried each allergen
// family, in the parent's words: a record for them and their doctor, never
// advice. The families the child avoids are left out.

import SwiftUI

struct FirstTastesScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let profileID: String
    @State private var logging: Allergen?
    @State private var showPaywall = false

    private var profile: ChildProfile { app.profiles.first { $0.id == profileID } ?? .fallback }

    var body: some View {
        let child = profile
        let open = app.knownAllergens.filter { !child.allergens.contains($0.id) }
        let avoided = app.knownAllergens.filter { child.allergens.contains($0.id) }
        let log = app.keepsakes.tastes(for: child.id)
        let tried = open.filter { a in log.contains { $0.family == a.id } }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton { dismiss() }
                    .padding(.bottom, 12)
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("First tastes")
                            .scaledFont(Type.display)
                            .foregroundStyle(Tone.text)
                        Text(String(format: String(localized: "%@’s log · kept on this phone"), child.firstName))
                            .scaledFont(Type.secondary)
                            .foregroundStyle(Tone.text2)
                    }
                    Spacer(minLength: 8)
                    ProgressRing(done: tried, of: open.count)
                }

                (Text("A record for you and your doctor. Nummly gives no medical advice. ")
                    + Text("Signs of a severe reaction: call 911.").fontWeight(.bold).foregroundStyle(Tone.text))
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Tone.text.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.top, 14)

                if app.subscribed {
                    ForEach(open) { a in
                        row(a, last: log.first { $0.family == a.id })
                        Divider().overlay(Tone.hairline).padding(.leading, 52)
                    }
                    if !avoided.isEmpty {
                        HStack(spacing: 12) {
                            Image(systemName: "lock.fill")
                                .scaledFont(Type.secondary)
                                .foregroundStyle(Tone.text3)
                                .frame(width: 40, height: 40)
                                .background(Tone.text.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Format.list(avoided.map { app.allergenName($0.id) }))
                                    .scaledFont(Type.body, weight: .semibold)
                                Text(String(format: String(localized: "Avoided in %@’s profile — not logged here"), child.firstName))
                                    .scaledFont(Type.caption)
                            }
                            .foregroundStyle(Tone.text3)
                        }
                        .padding(.vertical, 10)
                    }
                } else {
                    PremiumNudge(title: String(localized: "A log of first tastes"),
                                 line: String(localized: "When each family was tried, and what you noticed, in your words."),
                                 open: { showPaywall = true })
                        .padding(.top, 18)
                }
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $logging) { a in
            LogTasteSheet(family: a, name: app.allergenName(a.id)) { taste in
                app.keepsakes.log(taste, for: child.id)
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
    }

    private func row(_ a: Allergen, last: Taste?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            AllergenGlyph(identifier: a.id, size: 22)
                .foregroundStyle(Tone.upsellText)
                .frame(width: 40, height: 40)
                .background(Tone.text.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(app.allergenName(a.id))
                    .scaledFont(Type.body, weight: .semibold)
                    .foregroundStyle(Tone.text)
                HStack(spacing: 6) {
                    Circle()
                        .fill(last == nil ? Tone.text.opacity(0.2) : (last?.noticed == true ? Tone.swap : Tone.yes))
                        .frame(width: 8, height: 8)
                    Text(status(last))
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                }
                if let note = last?.note, !note.isEmpty {
                    Text(verbatim: "“" + note + "”")
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.upsellText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Tone.swap.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            Spacer(minLength: 6)
            Button { logging = a } label: {
                Text(last == nil ? LocalizedStringKey("Log a taste") : LocalizedStringKey("Log again"))
                    .scaledFont(Type.caption, weight: .bold)
                    .foregroundStyle(Tone.brand)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Tone.brand.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
    }

    private func status(_ t: Taste?) -> String {
        guard let t else { return String(localized: "Not yet") }
        let day = t.at.formatted(.dateTime.day().month(.abbreviated))
        return String(format: t.noticed ? String(localized: "Tried %@ · something noted") : String(localized: "Tried %@ · nothing noted"), day)
    }
}

/// How many families have a first taste, as a ring.
private struct ProgressRing: View {
    let done: Int
    let of: Int

    var body: some View {
        ZStack {
            Circle().stroke(Tone.text.opacity(0.08), lineWidth: 7)
            Circle()
                .trim(from: 0, to: of > 0 ? CGFloat(done) / CGFloat(of) : 0)
                .stroke(Tone.yes, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(verbatim: "\(done)/\(of)")
                .scaledFont(Type.secondary, weight: .heavy)
                .foregroundStyle(Tone.text)
        }
        .frame(width: 62, height: 62)
        .accessibilityElement()
        .accessibilityLabel(Text(String(format: String(localized: "%lld of %lld tried"), done, of)))
    }
}

/// One taste, in the parent's words.
private struct LogTasteSheet: View {
    @Environment(\.dismiss) private var dismiss
    let family: Allergen
    let name: String
    let save: (Taste) -> Void
    @State private var at = Date()
    @State private var noticed = false
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button("Cancel") { dismiss() }
                Spacer(minLength: 8)
                Text(name)
                    .scaledFont(Type.heading, weight: .semibold)
                    .foregroundStyle(Tone.text)
                Spacer(minLength: 8)
                Button("Save") {
                    save(Taste(id: UUID().uuidString, family: family.id, at: at, noticed: noticed,
                               note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
                    dismiss()
                }
                .fontWeight(.semibold)
            }
            .scaledFont(Type.body)
            .tint(Tone.brand)

            DatePicker("Tried on", selection: $at, in: ...Date(), displayedComponents: .date)
                .scaledFont(Type.body)
                .tint(Tone.brand)

            Picker("What you noticed", selection: $noticed) {
                Text("Nothing noted").tag(false)
                Text("Something noted").tag(true)
            }
            .pickerStyle(.segmented)

            TextField("In your words (optional)", text: $note, axis: .vertical)
                .lineLimit(3...6)
                .scaledFont(Type.body)
                .padding(12)
                .background(Tone.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text("Signs of a severe reaction: call 911.")
                .scaledFont(Type.caption, weight: .semibold)
                .foregroundStyle(Tone.no)
            Spacer(minLength: 0)
        }
        .padding(Layout.gutter)
        .background(Tone.canvas.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
