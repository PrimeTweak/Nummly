// ChildProducts.swift The products scanned for one child, kept on this phone
// with the verdict they had on the day of the scan.

import SwiftUI
import UIKit

struct ChildProductsSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var filter: Filter = .all
    @State private var open: ScannedProduct?
    @State private var showPaywall = false
    /// The content's height: the sheet stops where the list does.
    @State private var height: CGFloat = 0

    private enum Filter: CaseIterable {
        case all, good, avoid, check

        func holds(_ status: ProductVerdict.Status) -> Bool {
            switch self {
            case .all: return true
            case .good: return status == .safe
            case .avoid: return status == .avoid
            case .check: return status != .safe && status != .avoid
            }
        }
    }

    private var child: ChildProfile { app.activeProfile }
    private var all: [ScannedProduct] { app.keepsakes.products(for: child.id) }

    var body: some View {
        let shown = all.filter { filter.holds($0.verdict.status) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                Text(String(format: String(localized: "Everything you scanned for %@, newest first."), child.firstName))
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.text2)
                    .padding(.top, 6)

                if all.isEmpty {
                    EmptyState(symbol: "barcode.viewfinder",
                               title: "Nothing scanned yet",
                               message: String(format: String(localized: "Scan a product and it lands here, with its verdict for %@."), child.firstName),
                               pose: .search)
                        .padding(.top, 30)
                } else if app.subscribed {
                    chips.padding(.top, 14)
                    rows(shown)
                    Text("Kept on this phone. Tap one to see why. Products change — read the label before you buy.")
                        .scaledFont(Type.note)
                        .foregroundStyle(Tone.text3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                } else {
                    /* The list is there, kept; the subscription opens it. */
                    rows(Array(all.prefix(3)))
                        .blur(radius: 7)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .overlay {
                            PremiumNudge(title: String(format: String(localized: "%lld products kept for %@"), all.count, child.firstName),
                                         line: String(localized: "Every scan stays here with its verdict and its date."),
                                         open: { showPaywall = true })
                        }
                        .padding(.top, 18)
                }
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 24)
            .padding(.bottom, 24)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .background(Tone.canvas.ignoresSafeArea())
        .sheet(item: $open) { e in ProductDetailSheet(product: e.product, verdict: e.verdict) }
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
        /* Up to three quarters of the screen; a longer list pulls up to full. */
        .presentationDetents(height > 0
            ? [.height(min(max(height, 260), UIScreen.main.bounds.height * 0.75)), .large]
            : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ProfileAvatar(profile: child, size: 38)
            Text(String(format: String(localized: "%@’s products"), child.firstName))
                .scaledFont(Type.title)
                .foregroundStyle(Tone.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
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

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(Filter.allCases, id: \.self) { f in
                    Button { withAnimation(.soft(0.2)) { filter = f } } label: {
                        Text(title(f))
                            .scaledFont(Type.secondary, weight: .semibold)
                            .foregroundStyle(filter == f ? Tone.canvas : tint(f))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(filter == f ? Tone.text : tint(f).opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(filter == f ? [.isSelected] : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func title(_ f: Filter) -> String {
        switch f {
        case .all: return String(format: String(localized: "All %lld"), all.count)
        case .good: return String(localized: "Nothing listed")
        case .avoid: return String(format: String(localized: "Not for %@"), child.firstName)
        case .check: return String(localized: "Check")
        }
    }

    private func tint(_ f: Filter) -> Color {
        switch f {
        case .all: return Tone.text
        case .good: return Tone.yes
        case .avoid: return Tone.no
        case .check: return Tone.swapInk
        }
    }

    private func rows(_ list: [ScannedProduct]) -> some View {
        VStack(spacing: 0) {
            ForEach(list) { e in
                Button { open = e } label: { row(e) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Remove", systemImage: "trash", role: .destructive) { app.keepsakes.forget(e) }
                    }
                if e.id != list.last?.id {
                    Divider().overlay(Tone.hairline).padding(.leading, 62)
                }
            }
        }
        .padding(.top, 6)
    }

    private func row(_ e: ScannedProduct) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "shippingbox.fill")
                .scaledFont(Type.heading)
                .foregroundStyle(statusTint(e.verdict.status))
                .frame(width: 50, height: 50)
                .background(statusTint(e.verdict.status).opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(e.product.name ?? String(localized: "Unnamed product"))
                    .scaledFont(Type.body, weight: .semibold)
                    .foregroundStyle(Tone.text)
                    .lineLimit(1)
                Text(detail(e))
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text2)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VerdictBadge(status: e.verdict.status, firstName: child.firstName)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
    }

    /// The day of the scan, then what the label said.
    private func detail(_ e: ScannedProduct) -> String {
        let cal = Calendar.current
        let day = cal.isDateInToday(e.at) ? String(localized: "Today")
            : cal.isDateInYesterday(e.at) ? String(localized: "Yesterday")
            : e.at.formatted(.dateTime.day().month(.abbreviated))
        let names = e.verdict.status == .avoid ? e.verdict.allergensFound : e.verdict.mayContain
        guard !names.isEmpty else { return day }
        return day + " · " + Format.list(names.map { app.allergenName($0) })
    }

    private func statusTint(_ s: ProductVerdict.Status) -> Color {
        switch s {
        case .safe: return Tone.yes
        case .avoid: return Tone.no
        case .uncertain, .caution, .unreadable: return Tone.swapInk
        }
    }
}
