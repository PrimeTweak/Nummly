// ScannerScreen.swift The barcode scanner. The verdict comes from the engine,
// never from the product database's own allergen tags.

import SwiftUI
import AVFoundation
import UIKit

// MARK: - The number that leaves the phone

/// The product number a scanned or typed payload carries, read as the server
/// reads it (engine/barcode.js): only these digits leave the phone.
enum BarcodePayload {
    static func digits(_ payload: String) -> String? {
        var p = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !p.isEmpty else { return nil }
        /* A symbology identifier some readers prepend: three characters. */
        if p.range(of: #"^\][A-Za-z][0-9]"#, options: .regularExpression) != nil { p = String(p.dropFirst(3)) }
        /* GS1 Digital Link: the fourteen digits after /01/. */
        if let r = p.range(of: #"/01/[0-9]{14}(?=[/?#]|$)"#, options: .regularExpression) {
            return String(p[r].dropFirst(4))
        }
        /* GS1 element string, FNC1 or brackets removed: the GTIN after AI 01. */
        let bare = p.replacingOccurrences(of: "\u{1D}", with: "")
            .replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
        if bare.range(of: #"^01[0-9]{14}"#, options: .regularExpression) != nil,
           p.range(of: #"^[0-9]{8}$|^[0-9]{12,14}$"#, options: .regularExpression) == nil {
            return String(bare.dropFirst(2).prefix(14))
        }
        /* A plain barcode, possibly with spaces or dashes. */
        let plain = String(p.filter { $0.isASCII && $0.isNumber })
        return (6...14).contains(plain.count) ? plain : nil
    }
}

// MARK: - Capture

@MainActor
final class BarcodeSession: NSObject, ObservableObject,
                            AVCaptureMetadataOutputObjectsDelegate {
    @Published var code: String?
    @Published var error: String?

    let session = AVCaptureSession()
    private var configured = false
    private var lastCode: String?

    func start() {
        guard !session.isRunning else { return }
        if !configured { configure() }
        guard configured else { return }
        let s = session
        Task.detached(priority: .userInitiated) { s.startRunning() }
    }

    func stop() {
        guard session.isRunning else { return }
        let s = session
        Task.detached(priority: .userInitiated) { s.stopRunning() }
    }

    func rearm() {
        lastCode = nil
        code = nil
        start()
    }

    private func configure() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        guard let camera = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            error = String(localized: "The camera is not available on this device.")
            return
        }
        session.addInput(input)

        /* Near focus: a barcode is read at arm's length or closer, and the
         * default range hunts between the package and the shelf behind it. */
        if (try? camera.lockForConfiguration()) != nil {
            if camera.isAutoFocusRangeRestrictionSupported {
                camera.autoFocusRangeRestriction = .near
            }
            if camera.isFocusModeSupported(.continuousAutoFocus) {
                camera.focusMode = .continuousAutoFocus
            }
            camera.unlockForConfiguration()
        }

        let out = AVCaptureMetadataOutput()
        guard session.canAddOutput(out) else {
            error = String(localized: "Barcode reading could not start.")
            return
        }
        session.addOutput(out)
        out.setMetadataObjectsDelegate(self, queue: .main)
        /* Every code a grocery item can carry. A UPC-A is read as an EAN-13
         * with a leading zero, the form Open Food Facts indexes; GS1 DataBar
         * covers produce, meat and bakery labels. */
        out.metadataObjectTypes = [.ean8, .ean13, .upce, .code128,
                                   .code39, .itf14, .dataMatrix, .qr,
                                   .gs1DataBar, .gs1DataBarExpanded, .gs1DataBarLimited]
        configured = true
    }

    /* Which code to trust when a frame holds several: a carton shows its
     * ITF-14 next to the retail EAN-13; a box carries a QR beside its UPC. */
    nonisolated private static let preference: [AVMetadataObject.ObjectType] = [
        .ean13, .upce, .ean8, .gs1DataBar, .gs1DataBarLimited,
        .gs1DataBarExpanded, .itf14, .dataMatrix, .qr, .code128, .code39
    ]

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput,
                                    didOutput objects: [AVMetadataObject],
                                    from connection: AVCaptureConnection) {
        let readable = objects.compactMap { $0 as? AVMetadataMachineReadableCodeObject }
        let chosen = readable.min { a, b in
            let ia = Self.preference.firstIndex(of: a.type) ?? Int.max
            let ib = Self.preference.firstIndex(of: b.type) ?? Int.max
            return ia < ib
        }
        guard let object = chosen, let value = object.stringValue else { return }
        Task { @MainActor in
            guard self.lastCode != value else { return }
            self.lastCode = value
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            self.code = value
            self.stop()
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        /// Not named `layer`: UIView already owns that name.
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

// MARK: - Screen

struct ScannerScreen: View {
    @Environment(AppState.self) private var app
    @StateObject private var scanner = BarcodeSession()

    @State private var authorization = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var isWorking = false
    @State private var product: GroceryProduct?
    @State private var verdict: ProductVerdict?
    @State private var errorMessage: String?
    /// Where an absent product can be added to Open Food Facts.
    @State private var addPage: URL?

    /// The product sheet, when the parent asks for the reasoning.
    @State private var showDetails = false
    /// The products kept for this child.
    @State private var showKept = false
    /* The first-run note, shown once: what the scanner does not check. */
    @AppStorage("scanner.firstRunSeen") private var firstRunSeen = false
    /// The code typed by hand, for a package without the camera.
    @State private var typing = false
    @State private var typed = ""

    var body: some View {
        Group {
            switch authorization {
            case .authorized: content
            case .restricted: restricted
            case .denied: denied
            default: prompt
            }
        }
        /* All four states fill the screen. */
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        /* No navigation bar, like Recipes and Shopping. */
        .toolbar(.hidden, for: .navigationBar)
        /* The verdict shows in every state: a typed code needs no camera. */
        .sheet(isPresented: $showDetails) {
            if let p = product, let v = verdict {
                ProductDetailSheet(product: p, verdict: v)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isWorking || product != nil || errorMessage != nil {
                ProductSheet(product: product, verdict: verdict,
                             isWorking: isWorking, error: errorMessage,
                             onDismiss: { reset() },
                             onDetails: { showDetails = true },
                             firstName: app.activeProfile.firstName,
                             addPage: addPage)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.soft(0.22), value: product?.code)
        .alert("Enter the code", isPresented: $typing) {
            TextField("Barcode number", text: $typed)
                .keyboardType(.numberPad)
            Button("Look up") { submitTyped() }
            Button("Cancel", role: .cancel) { typed = "" }
        } message: {
            Text("The number printed under the barcode, 8 to 14 digits.")
        }
        .onDisappear { scanner.stop() }
    }

    /// The way to a verdict without the camera.
    private var enterCodeButton: some View {
        Button { typing = true } label: {
            Label("Enter the code", systemImage: "keyboard")
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.text)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glass(Capsule())
    }

    private func submitTyped() {
        let code = typed
        typed = ""
        scanner.stop()
        Task { await lookUp(code) }
    }

    /// Shown once over the camera before the first scan: what the scanner
    /// reads, and what it cannot see.
    private var firstLaunch: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What the scanner reads")
                .scaledFont(Type.heading, weight: .semibold)
                .foregroundStyle(Tone.text)
            Text(Self.markdown(String(format: String(localized: "**The printed ingredient list.** It looks for the allergens %@ avoids, under the names it knows — casein, whey, albumin."), app.activeProfile.firstName)))
                .scaledFont(Type.secondary)
                .foregroundStyle(Tone.text2)
            Text("**What it cannot see:** cross-contamination. A \"may contain\" line is shown to you, not decided for you. That call is yours.")
                .scaledFont(Type.secondary)
                .foregroundStyle(Tone.text2)
                .padding(.top, 2)
            Button { withAnimation(.soft(0.25)) { firstRunSeen = true } } label: {
                Text("Got it")
                    .scaledFont(Type.body, weight: .semibold)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.tapTarget)
            }
            .buttonStyle(PrimaryButton())
            .padding(.top, 6)
        }
        .padding(16)
        .background(Tone.canvas, in: RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
        .padding(.horizontal, Layout.gutter)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 24)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var content: some View {
        /* The verdict is a bottom safe-area inset, not a ZStack layer, so it
         * stays above the tab bar. */
        ZStack {
            CameraPreview(session: scanner.session)
                .ignoresSafeArea()

            ViewfinderFrame()
                .allowsHitTesting(false)

            /* The camera could not start: said, never a blank viewfinder. */
            if let e = scanner.error {
                Text(e)
                    .scaledFont(Type.body, weight: .medium)
                    .foregroundStyle(Tone.text)
                    .multilineTextAlignment(.center)
                    .padding(16)
                    .background(Tone.canvas, in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
                    .padding(.horizontal, Layout.gutter)
            }

            if !firstRunSeen {
                firstLaunch
            } else if !isWorking && product == nil && errorMessage == nil {
                enterCodeButton
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 24)
            }
        }
        /* The child pill: the verdict depends on the child. */
        .softTopBar { ScannerTopBar(showKept: { showKept = true }) }
        .sheet(isPresented: $showKept) { ChildProductsSheet() }
        .onAppear { scanner.start() }
        .onChange(of: scanner.code) { _, newCode in
            guard let code = newCode else { return }
            Task { await lookUp(code) }
        }
    }

    private var prompt: some View {
        VStack(spacing: 0) {
            EmptyState(symbol: "barcode.viewfinder",
                     title: "Scan a product",
                     /* What the scanner does, and what it does not do, before
                      * camera access is asked. */
                     message: "Point at a barcode: Nummly reads the ingredient list and runs it through the same engine as your recipes. Only the barcode number leaves the phone, to find the product.",
                     actionTitle: "Allow camera access") {
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    Task { @MainActor in
                        authorization = granted ? .authorized : .denied
                    }
                }
            }
            enterCodeButton
        }
    }

    private var denied: some View {
        VStack(spacing: 0) {
            EmptyState(symbol: "camera.fill",
                     title: "Camera access denied",
                     message: "The scanner needs the camera to read barcodes. You can allow it in Settings, or type the code.",
                     pose: .search,
                     actionTitle: "Open Settings") {
                if let u = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(u)
                }
            }
            enterCodeButton
        }
    }

    /// Screen Time or a profile keeps the camera off; Settings cannot change that here.
    private var restricted: some View {
        VStack(spacing: 0) {
            EmptyState(symbol: "camera.fill",
                     title: "Camera unavailable",
                     message: "The camera is restricted on this iPhone, by Screen Time or a profile. You can type the code printed under the barcode.",
                     pose: .search)
            enterCodeButton
        }
    }

    // MARK: - Consultation

    private func lookUp(_ code: String) async {
        isWorking = true
        product = nil
        verdict = nil
        errorMessage = nil
        addPage = nil
        defer { isWorking = false }

        /* Only the product number leaves the phone, never the rest of a QR code. */
        guard let number = BarcodePayload.digits(code) else {
            errorMessage = String(localized:
                "That code is not a product barcode. Look for the striped one on the package.")
            return
        }
        let found: GroceryProduct
        do {
            found = try await app.lookUpProduct(code: number)
        } catch RepositoryError.productMissing(let page) {
            /* Every form of the code was tried on Open Food Facts and in the
             * server's copy: the message gives the next step. */
            errorMessage = String(localized:
                "Not in any open database yet. Read the label — and you can add this product so the next parent finds it.")
            addPage = page
            return
        } catch RepositoryError.network(400) {
            /* The code holds no product number: a website QR, a serial or a
             * coupon. */
            errorMessage = String(localized:
                "That code is not a product barcode. Look for the striped one on the package.")
            return
        } catch {
            /* No answer from the server, or not now: the copy shipped in the app. */
            guard let offline = OfflinePack.product(for: number) else {
                errorMessage = Self.unanswered(error)
                return
            }
            found = offline
        }
        product = found
        guard let ingredients = found.ingredientsText, !ingredients.isEmpty else {
            errorMessage = String(localized:
                "The database doesn’t have this product’s ingredient list. We can’t make a call — read the label.")
            return
        }
        guard let v = try? app.evaluateLabel(ingredients) else {
            errorMessage = String(localized:
                "Lookup failed. Check your connection — and when in doubt, read the label.")
            return
        }
        verdict = v
        app.keepsakes.keep(found, verdict: v, for: app.activeProfile.id)
    }

    /// Why the server gave no product, when the shipped copy has none either.
    private static func unanswered(_ error: Error) -> String {
        if case .network(let status)? = error as? RepositoryError {
            /* This phone looked up many new products in a minute. */
            if status == 429 {
                return String(localized:
                    "That was a lot of new products in one minute. Wait a moment, then scan again — and when in doubt, read the label.")
            }
            /* The server is out of lookups for this minute, or the database refuses it. */
            if status == 503 {
                return String(localized:
                    "The product database is busy. Try again in a moment — and when in doubt, read the label.")
            }
        }
        return String(localized:
            "Lookup failed. Check your connection — and when in doubt, read the label.")
    }

    /// A formatted string keeps its bold run: Text renders Markdown only from a literal.
    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s)) ?? AttributedString(s)
    }

    private func reset() {
        product = nil
        verdict = nil
        errorMessage = nil
        addPage = nil
        if authorization == .authorized { scanner.rearm() }
    }
}

struct ViewfinderFrame: View {
    /// A label needs a taller window than a barcode strip.
    var wide: Bool = false

    /// Four corner brackets: a target that does not box in the product.
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width * (wide ? 0.84 : 0.72)
            let h = wide ? w * 1.05 : w / 1.4
            ZStack {
                ForEach(0..<4, id: \.self) { i in
                    Corner()
                        .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 34, height: 34)
                        .rotationEffect(.degrees(Double(i) * 90))
                        .offset(x: (i == 0 || i == 3) ? -w/2 + 17 : w/2 - 17,
                                y: (i == 0 || i == 1) ? -h/2 + 17 : h/2 - 17)
                }
            }
            .frame(width: w, height: h)
            .position(x: geo.size.width / 2, y: geo.size.height * 0.38)
        }
    }
}

private struct Corner: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + 10))
        p.addQuadCurve(to: CGPoint(x: r.minX + 10, y: r.minY),
                       control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}

/// The verdict card over the camera: solid colour, readable at arm's length.
struct ProductSheet: View {
    let product: GroceryProduct?
    let verdict: ProductVerdict?
    let isWorking: Bool
    let error: String?
    let onDismiss: () -> Void

    /// Opens the reasoning behind the verdict.
    var onDetails: () -> Void = {}
    var firstName: String = ""
    /// Open Food Facts' page for a product it does not have yet.
    var addPage: URL? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isWorking {
                HStack(spacing: 11) {
                    ProgressView().tint(Tone.onFill)
                    Text("Reading the label…")
                        .scaledFont(Type.body, weight: .medium)
                        .foregroundStyle(Tone.onFill)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let error {
                Text(error)
                    .scaledFont(Type.body)
                    .foregroundStyle(Tone.onFill)
            } else if let v = verdict, let p = product {
                /* VoiceOver reads the verdict first, as one announcement:
                 * the product, the answer, and the child it is for. */
                Text(headline(v))
                    .scaledFont(Type.display, weight: .bold)
                    .foregroundStyle(Tone.onFill)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .accessibilityLabel(Text("\(p.name ?? String(localized: "This product")). \(headline(v)). \(subline(v, p))"))
                    .accessibilityAddTraits(.isHeader)

                Text(subline(v, p))
                    .scaledFont(Type.body)
                    .foregroundStyle(Tone.onFill2)
                    .padding(.top, 7)

                /* What the verdict is made of, in one line. */
                Text("From the printed ingredient list. Always check the package.")
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.onFill2)
                    .padding(.top, 5)

                /* The offending fragments come first, solid white; the rest
                 * are outlined. The culprit is seen before anything is read. */
                let flagged = v.flaggedIngredients ?? []
                let names = Self.splitIngredients(p.ingredientsText)
                let ordered = names.filter { FlowTags.isFlagged($0, by: flagged) }
                    + names.filter { !FlowTags.isFlagged($0, by: flagged) }
                if !ordered.isEmpty {
                    FlowTags(names: Array(ordered.prefix(9)), flagged: flagged)
                        .padding(.top, 15)
                }

                if let attribution = p.attribution {
                    Text(attribution)
                        .scaledFont(Type.note)
                        .foregroundStyle(Tone.onFill2)
                        .padding(.top, 12)
                }
            }

            /* Two actions side by side: why, or add the missing product;
             * then scan the next one. */
            HStack(spacing: 8) {
                if product == nil, let page = addPage {
                    Link(destination: page) {
                        Text("Add this product")
                            .scaledFont(Type.body, weight: .semibold)
                            .foregroundStyle(background)
                            .frame(maxWidth: .infinity)
                            .frame(height: Layout.tapTarget)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if product != nil && verdict != nil {
                    Button { onDetails() } label: {
                        Text("See details")
                            .scaledFont(Type.body, weight: .semibold)
                            .foregroundStyle(background)
                            .frame(maxWidth: .infinity)
                            .frame(height: Layout.tapTarget)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                /* Outlined, not tinted: a white wash over the fill would take
                 * the white text under 4.5:1. */
                Button(action: onDismiss) {
                    Text("Scan another")
                        .scaledFont(Type.body, weight: .medium)
                        .foregroundStyle(Tone.onFill)
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.tapTarget)
                        .overlay {
                            Capsule()
                                .strokeBorder(Tone.onFill2, lineWidth: 1)
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 15)
            .padding(.top, 9)
        }
        .padding(.horizontal, 22)
        .padding(.top, 24)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        /* Opaque: a fill that lets the camera through can fall under 4.5:1
         * behind white text over a bright shelf. */
        .background {
            Layout.edgeCard
                .fill(background)
                .overlay {
                    Layout.edgeCard
                        .stroke(.white.opacity(0.28), lineWidth: 0.75)
                }
        }
        .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    /// The label arrives as one string. Split on the usual separators so the
    /// offending ingredient can be highlighted on its own.
    static func splitIngredients(_ text: String?) -> [String] {
        guard let text, !text.isEmpty else { return [] }
        return text
            .components(separatedBy: CharacterSet(charactersIn: ",;()[]"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count > 1 && $0.count < 30 }
    }

    /// The card's solid colour, from the verdict.
    private var background: Color {
        switch verdict?.status {
        case .safe: return Tone.yesFill
        case .avoid: return Tone.noFill
        /* Caution shares the amber of uncertain; the words tell them apart.
         * Both mean "stop and read". */
        case .uncertain, .caution, .unreadable: return Tone.swapFill
        case nil: return Tone.brandFill
        }
    }

    private func headline(_ v: ProductVerdict) -> String {
        let who = firstName.isEmpty ? String(localized: "your child") : firstName
        switch v.status {
        /* Read from a shared database that can lag the package: never a promise. */
        case .safe: return String(localized: "Nothing to avoid listed")
        case .avoid: return String(format: String(localized: "Not for %@"), who)
        case .uncertain: return String(localized: "Check the label")
        case .unreadable: return String(localized: "Nothing to read")
        case .caution: return String(localized: "Made near it")
        }
    }

    private func subline(_ v: ProductVerdict, _ p: GroceryProduct) -> String {
        switch v.status {
        case .safe:
            return p.name ?? String(localized: "This product")
        case .avoid:
            let allergenNames = v.allergensFound.map(Format.translated).joined(separator: ", ")
            let label = p.name ?? String(localized: "This product")
            return label + " — " + String(format: String(localized: "contains %@"), allergenNames)
        case .uncertain:
            return String(localized: "Something on the label was not recognised. Check the package.")
        case .unreadable:
            return String(localized: "No ingredient list came back for this product. Read the label on the package.")
        case .caution:
            /* The list is clean but the label warns of the factory: the
             * parent decides. */
            let allergenNames = v.mayContain.map(Format.translated).joined(separator: ", ")
            let label = p.name ?? String(localized: "This product")
            return label + " — " + String(format: String(localized: "may contain %@"), allergenNames)
        }
    }
}

/// Tags that wrap: the culprit is opaque white; the rest are outlined.
private struct FlowTags: View {
    let names: [String]
    let flagged: [String]

    /// A tag is flagged when it holds, or sits inside, a fragment the engine
    /// flagged: the two split the label slightly differently.
    static func isFlagged(_ name: String, by flagged: [String]) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return flagged.contains { f in
            name.range(of: f, options: options) != nil || f.range(of: name, options: options) != nil
        }
    }

    var body: some View {
        WrappingRow(spacing: 6, lineSpacing: 6) {
            ForEach(names, id: \.self) { name in
                tag(name)
            }
        }
    }

    private func tag(_ name: String) -> some View {
        let isOn = Self.isFlagged(name, by: flagged)
        return Text(name)
            .scaledFont(Type.label, weight: isOn ? .bold : .regular)
            .foregroundStyle(isOn ? Color.black.opacity(0.82) : Tone.onFill)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isOn ? Tone.onFill : Color.clear, in: Capsule())
            .overlay { Capsule().strokeBorder(Tone.onFill2, lineWidth: isOn ? 0 : 1) }
    }
}

/// Lays subviews out left to right, wrapping when the line is full, with no
/// GeometryReader or state, so it cannot loop. `SwiftUI.Layout` in full: the
/// project's own `enum Layout` would win the name lookup.
struct WrappingRow: SwiftUI.Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize,
                      subviews: LayoutSubviews,
                      cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth,
                      height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect,
                       proposal: ProposedViewSize,
                       subviews: LayoutSubviews,
                       cache: inout Void) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                      proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}



// MARK: - Product details

/// Why the verdict says what it says: the allergens found, what is fine, the
/// marked ingredient list and a recipe to make instead.
struct ProductDetailSheet: View {
    let product: GroceryProduct
    let verdict: ProductVerdict
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navigate) private var navigate

    @State private var showFullList = false

    private var profile: ChildProfile { app.activeProfile }

    /// The allergens that are a problem, and the ones that are not. The reader
    /// names a family ("peanuts"), the profile holds its id ("peanut"): both match.
    private var blocking: [String] {
        let found = Set(verdict.allergensFound.map { $0.lowercased() })
        return profile.allergens.filter { a in
            let name = app.knownAllergens.first { $0.id == a }?.name ?? a
            return found.contains(a.lowercased()) || found.contains(name.lowercased())
        }
    }
    /// Said clear only on a clean verdict: never beside a factory warning, an
    /// unread word or a label with nothing to read.
    private var fine: [String] {
        guard verdict.status == .safe else { return [] }
        return profile.allergens.filter { !blocking.contains($0) }
    }

    /// The measured height of the content, so the sheet stops where it ends.
    @State private var measuredHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            /* One spacing between all blocks. */
            VStack(alignment: .leading, spacing: 22) {
                head
                reason
                clearLine
                ingredientCard
                alternatives
                attribution
            }
            .padding(.top, 26)
            .padding(.bottom, 30)
            .background {
                GeometryReader { geo in
                    Color.clear.onAppear { measuredHeight = geo.size.height }
                        .onChange(of: geo.size.height) { _, h in measuredHeight = h }
                }
            }
        }
        .background(Tone.canvas.ignoresSafeArea())
        /* The sheet stops where its content ends. */
        .presentationDetents(measuredHeight > 0
            ? [.height(min(max(measuredHeight, 260), UIScreen.main.bounds.height * 0.75)), .large]
            /* Before the first measurement: medium, close to a typical
             * product. */
            : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var head: some View {
        HStack(alignment: .top, spacing: 13) {
            PackageThumb()
            VStack(alignment: .leading, spacing: 3) {
                Text(product.name ?? String(localized: "Unnamed product"))
                    .scaledFont(Type.heading, weight: .bold)
                    .kerning(-0.35)
                    .foregroundStyle(Tone.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let brand = product.brand {
                    Text(brand)
                        .scaledFont(Type.label)
                        .foregroundStyle(Tone.text2)
                }
                Text(product.code)
                    .scaledFont(Type.micro, design: .monospaced)
                    .foregroundStyle(Tone.text3)

                VerdictBadge(status: verdict.status, firstName: profile.firstName)
                    .padding(.top, 8)
                Text("From the printed ingredient list. Always check the package.")
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.text3)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, Layout.gutter)
    }

    /// The reason: what blocks takes a card, what is fine takes a line.
    @ViewBuilder
    private var reason: some View {
        if !blocking.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text("The reason")
                    .eyebrow(Tone.no)

                Text(String(format: String(localized: "Contains %@"),
                            app.allergenNames(blocking).joined(separator: ", ")))
                    .scaledFont(Type.body, weight: .bold)
                    .kerning(-0.3)
                    .foregroundStyle(Tone.text)

                Text("Read from the ingredient list, not from a database tag.")
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(15)
            .background(
                LinearGradient(colors: [Tone.no.opacity(0.09), Tone.no.opacity(0.04)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                    .strokeBorder(Tone.no.opacity(0.18), lineWidth: 1)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 16)
        }
    }

    /// Everything that is fine, on one line.
    @ViewBuilder
    private var clearLine: some View {
        if !fine.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .scaledFont(Type.micro, weight: .bold)
                    .foregroundStyle(Tone.onFill)
                    .frame(width: 20, height: 20)
                    .background(Tone.yesFill, in: Circle())

                Text(String(format: String(localized: "%@ — none listed, no trace warning."),
                            app.allergenNames(fine).joined(separator: ", ")))
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Tone.yes.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                    .strokeBorder(Tone.yes.opacity(0.14), lineWidth: 1)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 11)
        }
    }

    /// The full ingredient list, folded, with the offending words marked.
    private var ingredientCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.soft(0.22)) { showFullList.toggle() }
            } label: {
                HStack(spacing: 11) {
                    Text("Full ingredient list")
                        .scaledFont(Type.label, weight: .semibold)
                        .foregroundStyle(Tone.text)
                    Spacer(minLength: 0)
                    Text(String(format: String(localized: "%lld read · %lld recognised"),
                                readCount, max(0, readCount - verdict.unknownIngredients.count)))
                        .scaledFont(Type.micro)
                        .foregroundStyle(Tone.text3)
                    Image(systemName: showFullList ? "chevron.up" : "chevron.down")
                        .scaledFont(Type.micro, weight: .semibold)
                        .foregroundStyle(Tone.text3)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .background(Tone.text.opacity(0.025))

            if showFullList, let ingredients = product.ingredientsText {
                marked(ingredients)
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .strokeBorder(Tone.hairline, lineWidth: 1)
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 11)
    }

    /// The words that produced the verdict, highlighted in the list, so the
    /// parent can check the answer.
    private func marked(_ ingredients: String) -> Text {
        let targets = app.allergenNames(blocking).map { $0.lowercased() }
        var out = Text("")
        var rest = Substring(ingredients)

        while let range = rest.range(of: targets.first(where: {
            rest.lowercased().contains($0)
        }) ?? "\u{0}", options: .caseInsensitive) {
            out = out + Text(rest[..<range.lowerBound])
            out = out + Text(rest[range])
                .foregroundColor(Tone.no)
                .fontWeight(.semibold)
            rest = rest[range.upperBound...]
        }
        return out + Text(rest)
    }

    private var readCount: Int {
        (product.ingredientsText ?? "")
            .split(whereSeparator: { ",;()".contains($0) })
            .filter { $0.trimmingCharacters(in: .whitespaces).count > 1 }
            .count
    }

    /// On an avoid verdict: recipes of the week the child can have instead.
    @ViewBuilder
    private var alternatives: some View {
        if verdict.status == .avoid {
            let candidates = app.weekRecipes.compactMap { r in
                app.resultFor(r).map { (recipe: r, result: $0) }
            }
            let pool = Array(candidates.filter { $0.result.status == .asIs || $0.result.status == .adapted }.prefix(2))
            if !pool.isEmpty {
                Text(String(format: String(localized: "Adapted for %@ this week"),
                            profile.firstName))
                    .eyebrow()
                    .padding(.horizontal, Layout.gutter)
                    .padding(.top, 4)
                ForEach(pool, id: \.recipe.id) { pair in
                    Button {
                        dismiss()
                        navigate(.recipe(pair.recipe.id))
                    } label: {
                        RecipeRow(recipe: pair.recipe, result: pair.result)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var attribution: some View {
        VStack(alignment: .leading, spacing: 8) {
            /* The medical disclaimer, where the verdict is read. */
            Text(Settings.medicalDisclaimer)
                .scaledFont(Type.note)
                .foregroundStyle(Tone.text3)
                .fixedSize(horizontal: false, vertical: true)
            Text("From Open Food Facts, ODbL. Nummly re-derives every allergen from the ingredient list rather than trusting the database tags.")
                .scaledFont(Type.note)
                .foregroundStyle(Tone.text3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 4)
    }
}


/// A package, drawn: `GroceryProduct` carries a code, a name, a brand and the
/// ingredient text — no image.
private struct PackageThumb: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .fill(LinearGradient(colors: [Tone.cardTop, Tone.cardBottom],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))

            VStack(spacing: 7) {
                RoundedRectangle(cornerRadius: Layout.smallRadius, style: .continuous)
                    .fill(Tone.text.opacity(0.1))
                    .frame(height: 20)

                /* Barcode bars: what the camera just read. */
                HStack(spacing: 1.5) {
                    ForEach(0..<11, id: \.self) { i in
                        Rectangle()
                            .fill(Tone.text.opacity(i % 3 == 0 ? 0.4 : 0.24))
                            .frame(width: i % 4 == 0 ? 2 : 1.2)
                    }
                }
                .frame(height: 13)
            }
            .padding(.horizontal, 9)
        }
        .frame(width: 58, height: 72)
        .overlay {
            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .strokeBorder(Tone.hairline, lineWidth: 1)
        }
    }
}

/// The products kept for this child, the child pill and, with two profiles,
/// the one-tap "Everyone" beside it.
private struct ScannerTopBar: View {
    @Environment(AppState.self) private var app
    let showKept: () -> Void

    /// The "Everyone" button matches the pill's glass and height.
    var body: some View {
        HStack(spacing: 8) {
            keptButton
            Spacer(minLength: 0)
            if app.profiles.count > 1 {
                Button {
                    withAnimation(.soft(0.22)) { app.toggleFamilyMode() }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: app.familyMode ? "person.fill" : "person.2.fill")
                            .scaledFont(Type.caption, weight: .semibold)
                        Text(app.familyMode ? "One child" : "Everyone")
                            .scaledFont(Type.secondary, weight: .semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(app.familyMode ? Tone.brand : Tone.text)
                    .frame(height: 30)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .contentShape(Capsule())
                }
                .glass(Capsule(), tinted: app.familyMode)
                .buttonStyle(.plain)
                .accessibilityLabel(app.familyMode
                    ? Text("Checking for everyone. Tap to check for one child.")
                    : Text("Checking for one child. Tap to check for everyone."))
            }
            CookingContextHeader(compact: true)
        }
        .padding(.horizontal, Layout.gutter)
    }

    private var keptButton: some View {
        let count = app.keepsakes.products(for: app.activeProfile.id).count
        return Button(action: showKept) {
            Image(systemName: "list.bullet")
                .scaledFont(Type.heading, weight: .semibold)
                .foregroundStyle(Tone.text)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glass(Circle())
        .overlay(alignment: .topTrailing) {
            if count > 0 {
                Text(verbatim: "\(min(count, 99))")
                    .scaledFont(Type.label, weight: .heavy)
                    .foregroundStyle(Tone.onFill)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(Tone.brandFill, in: Capsule())
                    .overlay { Capsule().strokeBorder(.white, lineWidth: 2) }
                    .offset(x: 6, y: -4)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(Text(String(format: String(localized: "%@’s products"), app.activeProfile.firstName)))
        .accessibilityValue(Text(String(format: String(localized: "%lld kept"), count)))
    }
}

/// The verdict, in one line, with the child's name in it.
struct VerdictBadge: View {
    let status: ProductVerdict.Status
    let firstName: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .scaledFont(Type.micro, weight: .bold)
            Text(phrase)
                .scaledFont(Type.label, weight: .bold)
        }
        .foregroundStyle(Tone.onFill)
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .background(tint, in: Capsule())
    }

    private var symbol: String {
        switch status {
        case .safe: return "checkmark"
        case .avoid: return "exclamationmark.triangle.fill"
        case .uncertain: return "questionmark"
        case .unreadable: return "text.viewfinder"
        case .caution: return "exclamationmark.triangle"
        }
    }

    /// Solid, like the card it repeats: a verdict tone on its own wash is
    /// under 4.5:1.
    private var tint: Color {
        switch status {
        case .safe: return Tone.yesFill
        case .avoid: return Tone.noFill
        case .uncertain, .caution, .unreadable: return Tone.swapFill
        }
    }

    private var phrase: String {
        switch status {
        case .safe: return String(localized: "Nothing to avoid listed")
        case .avoid: return String(format: String(localized: "Not for %@"), firstName)
        case .uncertain: return String(localized: "Check the label")
        case .unreadable: return String(localized: "Nothing to read")
        case .caution: return String(localized: "Made near it")
        }
    }
}
