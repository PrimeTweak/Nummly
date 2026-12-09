// ShareWeek.swift The week on one page, for daycare, family or the fridge
// door: an image or a PDF, made on the phone.

import SwiftUI
import UIKit

struct ShareWeekSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var kind: Kind = .image
    @State private var photos: [String: UIImage] = [:]
    @State private var file: URL?

    enum Kind: CaseIterable { case image, pdf }

    /// The week on screen: one child's, or everyone's in family mode.
    private var child: ChildProfile { app.activeProfile }

    private var poster: WeekPoster {
        let today = Calendar.current.startOfDay(for: Date())
        let monday = Calendar.current.date(byAdding: .day, value: -WeekDay.today, to: today) ?? today
        let days = (0..<7).map { Array(app.recipes(on: $0).prefix(2)) }
        /* The poster says every dish is adapted only when the engine says so. */
        let adapted = days.joined().allSatisfy { r in
            let s = app.resultFor(r)?.status
            return s == .asIs || s == .adapted
        }
        return WeekPoster(child: child,
                          everyone: app.familyMode && app.profiles.count > 1,
                          avoided: app.activeProfile.allergens.map { app.allergenName($0) },
                          monday: monday,
                          days: days,
                          photos: photos,
                          allAdapted: adapted)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Share the week")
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
                Text("For daycare, family, or the fridge door.")
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.text2)
                    .padding(.top, 4)

                poster
                    .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
                    .padding(.top, 16)

                Picker("Format", selection: $kind) {
                    Text("Image").tag(Kind.image)
                    Text("PDF to print").tag(Kind.pdf)
                }
                .pickerStyle(.segmented)
                .padding(.top, 18)

                Group {
                    if let file {
                        ShareLink(item: file) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .scaledFont(Type.heading, weight: .semibold)
                                .frame(maxWidth: .infinity)
                                .frame(height: Layout.tapTarget + 6)
                        }
                        .buttonStyle(PrimaryButton())
                    } else {
                        ProgressView().frame(maxWidth: .infinity).frame(height: Layout.tapTarget + 6)
                    }
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .task {
            await loadPhotos()
            render()
        }
        .onChange(of: kind) { _, _ in render() }
        /* The poster carries a first name: it does not stay in the temporary folder. */
        .onDisappear { if let file { try? FileManager.default.removeItem(at: file) } }
    }

    /// The thumbnails first: a picture drawn off screen cannot wait for one.
    private func loadPhotos() async {
        for recipe in (0..<7).flatMap({ app.recipes(on: $0).prefix(2) }) {
            guard let fileName = recipe.thumb ?? recipe.image, photos[recipe.id] == nil else { continue }
            if let img = await PhotoCache.shared.image(fileName) { photos[recipe.id] = img }
        }
    }

    /// Draws the page in light mode, three times its size, into a file.
    private func render() {
        let renderer = ImageRenderer(content: poster.frame(width: 390).environment(\.colorScheme, .light))
        renderer.scale = 3
        let name = String(format: String(localized: "%@’s week"), child.firstName)
        let dir = FileManager.default.temporaryDirectory
        switch kind {
        case .image:
            guard let data = renderer.uiImage?.pngData() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            try? data.write(to: url)
            file = url
        case .pdf:
            let url = dir.appendingPathComponent(name + ".pdf")
            renderer.render { size, draw in
                var box = CGRect(origin: .zero, size: size)
                guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
                pdf.closePDF()
            }
            file = url
        }
    }
}

/// The page itself: the child, what they avoid, and seven days of a meal
/// and a snack.
struct WeekPoster: View {
    let child: ChildProfile
    let everyone: Bool
    let avoided: [String]
    let monday: Date
    let days: [[Recipe]]
    let photos: [String: UIImage]
    var allAdapted = false

    private var range: String {
        let sunday = Calendar.current.date(byAdding: .day, value: 6, to: monday) ?? monday
        return monday.formatted(.dateTime.month(.abbreviated).day()) + " – " + sunday.formatted(.dateTime.month(.abbreviated).day())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                ProfileAvatar(profile: child, familyMode: everyone, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(String(format: String(localized: "%@’s week"), child.firstName))
                        .scaledFont(Type.heading, weight: .heavy)
                    Text(range)
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 4) {
                    ForEach(avoided.prefix(3), id: \.self) { a in
                        Text(String(format: String(localized: "No %@"), a.lowercased()))
                            .scaledFont(Type.micro, weight: .bold)
                            .foregroundStyle(Tone.no)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Tone.no.opacity(0.09), in: Capsule())
                    }
                }
            }
            HStack(spacing: 8) {
                Color.clear.frame(width: 30)
                Text("Meal").frame(maxWidth: .infinity, alignment: .leading)
                Text("Snack").frame(maxWidth: .infinity, alignment: .leading)
            }
            .eyebrow()
            .padding(.top, 12)
            .padding(.bottom, 4)
            ForEach(0..<7, id: \.self) { d in
                HStack(spacing: 8) {
                    Text(WeekDay.short[d])
                        .scaledFont(Type.label, weight: .heavy)
                        .foregroundStyle(Tone.brand)
                        .frame(width: 30, alignment: .leading)
                    cell(days.indices.contains(d) ? days[d].first : nil)
                    cell(days.indices.contains(d) && days[d].count > 1 ? days[d][1] : nil)
                }
                .padding(.vertical, 5)
                .overlay(alignment: .top) {
                    if d > 0 { Rectangle().fill(Tone.hairline).frame(height: 1) }
                }
            }
            HStack {
                if allAdapted {
                    Text(String(format: String(localized: "Every recipe adapted to %@’s allergies."), child.firstName))
                        .scaledFont(Type.micro)
                        .foregroundStyle(Tone.text3)
                }
                Spacer(minLength: 6)
                Text(verbatim: "Nummly")
                    .scaledFont(Type.micro, weight: .bold)
                    .foregroundStyle(Tone.brand)
            }
            .padding(.top, 8)
        }
        .foregroundStyle(Tone.text)
        .padding(14)
        .background(Tone.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Tone.hairline, lineWidth: 1)
        }
    }

    private func cell(_ recipe: Recipe?) -> some View {
        HStack(spacing: 6) {
            Group {
                if let recipe, let img = photos[recipe.id] {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Tone.text.opacity(0.06)
                }
            }
            .frame(width: 28, height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(recipe?.name ?? "—")
                .scaledFont(Type.micro, weight: .semibold)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
