import AppKit
import Photos
import SwiftUI
import WhittleCore

// MARK: - Layout tokens (consistent spacing across all views)
enum Layout {
    // Base grid: multiples of 8 for clean vertical rhythm
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 40

    // Sidebar column widths
    static let sidebarWidth: CGFloat = 260
    static let sidebarActionBarHeight: CGFloat = 56
    static let judgeStripHeight: CGFloat = 72

    // Photo card dimensions
    static let cardAspectRatio: CGFloat = 3 / 4
    static let cardMinWidth: CGFloat = 240
    static let cardMaxWidth: CGFloat = 400

    // Amber accent (muted, <80% saturation per taste-design rules)
    static let accent = Color(red: 1, green: 0.75, blue: 0.20)
    static let accentDim = Color(red: 1, green: 0.75, blue: 0.20).opacity(0.15)

    // Semantic colors
    static let background = Color(.windowBackgroundColor)
    static let sidebarBackground = Color(.controlBackgroundColor)
    static let secondaryFill = Color(.secondaryLabelColor).opacity(0.12)
    static let tertiaryFill = Color(.tertiaryLabelColor).opacity(0.08)
}

// MARK: - Main Content
struct ContentView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        MainView()
        .frame(minWidth: 1000, minHeight: 640)
        .sheet(isPresented: $model.showSettings) { AISettingsView() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // The user may grant or revoke Photos access in System Settings while we run.
            model.refreshAuthStatus()
        }
    }
}

// MARK: - Onboarding (permission states; no @State macros)
struct WelcomeView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: Layout.s) {
            Image(systemName: "photo.stack")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("Find your best shots")
                .font(.title.bold())
            VStack(alignment: .leading, spacing: Layout.xs) {
                Label("Whittle groups visually similar photos from your library.", systemImage: "rectangle.stack")
                Label("Ask Gemini Decision 2 to score a group and suggest keepers — optional, uses your own API key.", systemImage: "sparkles")
                Label("Nothing is ever deleted without your explicit confirmation.", systemImage: "hand.raised")
            }
            .foregroundStyle(.secondary)
            Button("Grant Photos Access", systemImage: "lock.open") {
                Task { await model.requestAccess() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("Used only on this Mac. You can change this in System Settings › Privacy & Security › Photos.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(Layout.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PermissionDeniedView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ContentUnavailableView {
            Label("Photos access is off", systemImage: "lock.fill")
        } description: {
            Text("Whittle needs access to your photo library to find similar shots. Enable it for Whittle in System Settings › Privacy & Security › Photos, then come back here.")
        } actions: {
            Button("Open Privacy Settings") { model.openPrivacySettings() }
        }
    }
}

// MARK: - Main Interface
struct MainView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            SidebarView().navigationSplitViewColumnWidth(min: 250, ideal: 280)
        } detail: {
            if model.needsPhotoPermission {
                WelcomeView()
            } else if model.isPhotoPermissionDenied {
                PermissionDeniedView()
            } else if let cluster = model.selectedCluster {
                ClusterDetailView(cluster: cluster).id(cluster.items.map(\.id))
            } else {
                ContentUnavailableView(
                    "Review similar photos",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text("Scan a date range, then select a group. Manual review needs no API key."))
            }
        }
        .navigationTitle("Whittle")
        .toolbar {
            ToolbarItem {
                Button("AI settings", systemImage: model.hasAPIKey ? "key.fill" : "key") {
                    model.showSettings = true
                }
                .help(model.hasAPIKey ? "AI settings — API key saved" : "AI settings — no API key")
            }
        }
        .alert("Couldn't delete photos", isPresented: Binding(
            get: { model.deleteError != nil },
            set: { if !$0 { model.deleteError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.deleteError ?? "")
        }
    }
}

// MARK: - Sidebar
struct SidebarView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            // MARK: Action bar — Range + Scan bar (Layout 3)
            HStack(spacing: 6) {
                if model.scanRange == .custom {
                    Picker("From", selection: $model.customStart) {
                        ForEach(ScanRange.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    .labelsHidden()
                    Text("From")
                    Picker("To", selection: $model.customEnd) {
                        ForEach(ScanRange.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    .labelsHidden()
                    Text("To")
                } else {
                    Picker("Range", selection: $model.scanRange) {
                        ForEach(ScanRange.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    .labelsHidden()
                }
                if model.isScanning {
                    Button("Stop scan", systemImage: "stop.fill") { model.cancelScan() }
                        .disabled(model.isDeleting)
                        .help("Stop scanning")
                } else {
                    Button("Scan", systemImage: "magnifyingglass") {
                        if model.decisions.values.contains(where: { $0 != .undecided }) {
                            model.confirmScan = true
                        } else {
                            model.startScan()
                        }
                    }
                    .keyboardShortcut("r")
                    .disabled(model.isDeleting || model.needsPhotoPermission || model.isPhotoPermissionDenied)
                    .help("Scan the selected range for similar shots")
                }
            }
            // macOS 27's glass title bar is ~52pt tall and does not auto-inset
            // plain VStacks in a NavigationSplitView sidebar; pad clear of it.
            .padding(.init(top: 56, leading: 8, bottom: 4, trailing: 8))

            List(selection: $model.selectedClusterID) {
                if model.scanRange == .custom {
                    Section("Custom range") {
                        DatePicker("From", selection: $model.customStart, in: ...model.customEnd, displayedComponents: .date)
                        DatePicker("To", selection: $model.customEnd, in: model.customStart...Date(), displayedComponents: .date)
                    }
                }
                if model.isScanning {
                    Section {
                        scanStatus.font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section {
                    if model.clusters.isEmpty {
                        Text(model.isScanning ? "Finding similar shots…" : "Choose a range and scan.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(model.clusters) { cluster in
                            ClusterRow(cluster: cluster).tag(cluster.id)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .disabled(model.isDeleting)
            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("\(model.reviewedCount) of \(model.clusters.count) groups reviewed")
                    .font(.caption).foregroundStyle(.secondary)
                if !model.discardedIDs.isEmpty {
                    Button("Review \(model.discardedIDs.count) discards…", systemImage: "trash") {
                        model.showReview = true
                    }
                    .disabled(model.isDeleting || model.isScanning)
                    .popover(isPresented: $model.showReview) { StagedReviewView() }
                }
                Text("Scanning stays on this Mac. Suggest sends photo copies to Google.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Layout.m)
        }
        .confirmationDialog("Start a new scan?", isPresented: $model.confirmScan) {
            Button("Clear review decisions and scan", role: .destructive) { model.startScan() }
        } message: {
            Text("This clears the current review decisions and suggestions. It does not delete any photos.")
        }
    }

    @ViewBuilder private var scanStatus: some View {
        switch model.scanState {
        case .scanning(let done, let total):
            ProgressView(value: Double(done), total: Double(max(total, 1))) {
                Text("Comparing photo \(done) of \(total)…")
            }
        case .finished(let count, let photos):
            Text("\(count) groups from \(photos) photos")
        case .failed(let message):
            Text(message)
        case .idle:
            Text("Visually similar shots, regardless of when they were taken.")
        }
    }
}

struct ClusterRow: View {
    @EnvironmentObject var model: AppModel
    let cluster: PhotoCluster

    var body: some View {
        HStack(spacing: Layout.s) {
            AssetThumbnail(assetID: cluster.items[0].id, maxDimension: 48)
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: Layout.xs))
                .contentShape(RoundedRectangle(cornerRadius: Layout.xs))
            VStack(alignment: .leading, spacing: Layout.xs) {
                Text("\(cluster.items.count) photos").font(.headline)
                Text(cluster.dateLabel).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if model.isResolved(cluster) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green).accessibilityLabel("Reviewed")
            } else if case .loading = model.judgeStates[cluster.id] ?? .idle {
                ProgressView().controlSize(.mini)
            } else if let verdict = model.verdicts[cluster.id] {
                Image(systemName: verdict.reviewReason != nil ? "equal.circle" : "sparkles")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(verdict.reviewReason != nil ? "Manual choice needed" : "Keeper set ready")
            }
        }
        .padding(.vertical, Layout.xs)
    }
}

// MARK: - Cluster Detail (state lives in AppModel; no @State/@FocusState macros)
struct ClusterDetailView: View {
    @EnvironmentObject var model: AppModel
    let cluster: PhotoCluster

    var body: some View {
        VStack(spacing: 0) {
            JudgePanel(cluster: cluster)
            Divider()
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                    ForEach(Array(cluster.items.enumerated()), id: \.element.id) { index, item in
                        PhotoCard(
                            item: item, index: index,
                            assessment: model.verdicts[cluster.id]?.photos[index],
                            isSuggested: model.verdicts[cluster.id]?.keepIndices.contains(index) == true,
                            isFocused: model.focusedIndex == index
                        ) {
                            model.focusedIndex = index
                            model.zoomed = true
                        }
                        .frame(height: 300)
                        .onTapGesture { model.focusedIndex = index }
                    }
                }
                .padding(Layout.m)
            }
            .onKeyPress { press in handleKey(press, model: model, cluster: cluster) }
            Divider()
            Text("← → move · Space zoom · A accept · Return keep · Delete discard")
                .font(.caption).foregroundStyle(.secondary).padding(Layout.s)
        }
        .navigationTitle("\(cluster.items.count) photos · \(cluster.dateLabel)")
        .overlay {
            if model.zoomed {
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.95).ignoresSafeArea()
                    let zoomIndex = min(max(model.focusedIndex, 0), cluster.items.count - 1)
                    AssetThumbnail(assetID: cluster.items[zoomIndex].id, maxDimension: 1600, fit: true)
                        .padding(Layout.l)
                    Button("Close zoom (Space / Esc)", systemImage: "xmark") { model.zoomed = false }
                        .padding()
                }
                .contentShape(Rectangle())
                .onTapGesture { model.zoomed = false }
                .accessibilityLabel("Zoomed photo \(model.focusedIndex + 1)")
            }
        }
    }
}

@MainActor
func handleKey(_ press: KeyPress, model: AppModel, cluster: PhotoCluster) -> KeyPress.Result {
    guard !model.isDeleting else { return .ignored }
    switch press.key {
    case .leftArrow:
        model.focusedIndex = (model.focusedIndex - 1 + cluster.items.count) % cluster.items.count
    case .rightArrow:
        model.focusedIndex = (model.focusedIndex + 1) % cluster.items.count
    case .space:
        model.zoomed.toggle()
    case .escape:
        model.zoomed = false
    case .return:
        toggleDecision(.keep, model: model, cluster: cluster)
    default:
        switch press.characters.lowercased() {
        case "a": model.acceptSuggestion(cluster: cluster)
        case "k": toggleDecision(.keep, model: model, cluster: cluster)
        case "d", "\u{7F}", "\u{08}": toggleDecision(.discard, model: model, cluster: cluster)
        default: return .ignored
        }
    }
    return .handled
}

@MainActor
private func toggleDecision(_ decision: Decision, model: AppModel, cluster: PhotoCluster) {
    let id = cluster.items[model.focusedIndex].id
    model.setDecision(model.decisions[id] == decision ? .undecided : decision, for: id)
}

struct JudgePanel: View {
    @EnvironmentObject var model: AppModel
    let cluster: PhotoCluster

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Gemini Decision 2 · cloud").font(.caption).foregroundStyle(.secondary)
                status
                if model.verdicts[cluster.id] != nil {
                    Text("Model estimates · four equally weighted criteria, 0–2 each · experimental cutoffs")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if case .loading = model.judgeStates[cluster.id] ?? .idle {
                ProgressView().controlSize(.small)
                Button("Cancel") { model.cancelJudge() }
            } else {
                Button(model.verdicts[cluster.id] == nil ? "Suggest" : "Score again", systemImage: "sparkles") {
                    model.judge(cluster: cluster)
                }
                .disabled(!model.canSuggest)
                .help("Send this group's photo copies to Google for rubric scoring")
                if let verdict = model.verdicts[cluster.id], verdict.reviewReason == nil {
                    Button("Accept set", systemImage: "checkmark") { model.acceptSuggestion(cluster: cluster) }
                        .buttonStyle(.borderedProminent).tint(Layout.accent)
                        .disabled(model.isDeleting)
                        .help("Keep the suggestion and mark the rest as discards. Nothing is deleted yet.")
                }
            }
        }
        .padding(Layout.m)
    }

    @ViewBuilder private var status: some View {
        switch model.judgeStates[cluster.id] ?? .idle {
        case .idle:
            if model.canSuggest {
                Text("Choose manually, or ask for a technical comparison.").foregroundStyle(.secondary)
            } else if model.isScanning {
                Text("Finish or stop scanning before requesting a suggestion.").foregroundStyle(.secondary)
            } else if !model.hasAPIKey {
                Label("No API key — click the key icon above to add one for AI suggestions.", systemImage: "key.slash")
                    .foregroundStyle(.secondary)
            } else {
                Label("Cloud suggestions are off — turn them on in AI settings.", systemImage: "sparkles")
                    .foregroundStyle(.secondary)
            }
        case .loading(let stage, _):
            Text(stage)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange).textSelection(.enabled)
        case .done:
            if let verdict = model.verdicts[cluster.id] {
                if verdict.reviewReason == nil {
                    Text("Keep \(verdict.keepIndices.count) of \(cluster.items.count): Photos \(verdict.keepIndices.map { String($0 + 1) }.joined(separator: ", "))")
                        .font(.headline)
                } else {
                    Text("Keep all for now").font(.headline)
                    Text(verdict.reviewReason ?? "Choose manually.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct PhotoCard: View {
    @EnvironmentObject var model: AppModel
    let item: PhotoItem
    let index: Int
    let assessment: PhotoAssessment?
    let isSuggested: Bool
    let isFocused: Bool
    let zoom: () -> Void

    private var decision: Decision { model.decisions[item.id] ?? .undecided }

    var body: some View {
        ZStack {
            Color.black
            AssetThumbnail(assetID: item.id, maxDimension: 600, fit: true)
                .opacity(decision == .discard ? 0.4 : 1)
        }
        .overlay(alignment: .top) {
            HStack {
                Text("Photo \(index + 1)").font(.headline)
                if isSuggested { Image(systemName: "sparkles").accessibilityLabel("Suggested keeper") }
                Spacer()
                Button(action: zoom) { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.plain).accessibilityLabel("Zoom photo \(index + 1)")
            }
            .foregroundStyle(.white).padding(Layout.s).background(.black.opacity(0.65))
        }
        .overlay(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                if let assessment {
                    Text(assessment.summary).font(.caption).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Model rubric: \(assessment.summary)")
                }
                HStack {
                    if decision != .undecided {
                        Label(decision == .keep ? "Kept" : "Discard",
                              systemImage: decision == .keep ? "checkmark.circle.fill" : "trash.fill")
                            .font(.caption)
                    }
                    Spacer()
                    Button("Keep", systemImage: "checkmark") { set(.keep) }
                        .tint(decision == .keep ? .green : .gray)
                        .accessibilityLabel("Keep photo \(index + 1)")
                    Button("Discard", systemImage: "trash") { set(.discard) }
                        .tint(decision == .discard ? .red : .gray)
                        .accessibilityLabel("Discard photo \(index + 1)")
                }
                .buttonStyle(.borderedProminent).controlSize(.small)
                .disabled(model.isDeleting)
            }
            .foregroundStyle(.white).padding(Layout.s).background(.black.opacity(0.75))
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isFocused ? Color.accentColor : isSuggested ? Layout.accent : .clear, lineWidth: 3)
        }
    }

    private func set(_ value: Decision) {
        model.setDecision(decision == value ? .undecided : value, for: item.id)
    }
}

struct StagedReviewView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private var staged: [PhotoItem] {
        model.clusters.flatMap(\.items).filter { model.decisions[$0.id] == .discard }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Review discards").font(.headline)
            Text("macOS will ask you to confirm. Deleted photos stay in Recently Deleted for about 30 days.")
                .font(.callout).foregroundStyle(.secondary)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))]) {
                    ForEach(staged) { item in
                        VStack {
                            AssetThumbnail(assetID: item.id, maxDimension: 80)
                                .frame(width: 80, height: 80).clipped().contentShape(Rectangle())
                            Button("Undo discard") { model.setDecision(.undecided, for: item.id) }
                                .font(.caption)
                        }
                    }
                }
            }
            .frame(height: 250)
            HStack {
                Button("Clear discards") { model.clearDiscards(); dismiss() }
                Spacer()
                Button(model.isDeleting ? "Deleting…" : "Delete \(staged.count) photos…", role: .destructive) {
                    Task { await model.deleteDiscarded(); dismiss() }
                }
                .disabled(staged.isEmpty || model.isScanning)
            }
        }
        .padding(Layout.m).frame(width: 400)
        .disabled(model.isDeleting)
        .interactiveDismissDisabled(model.isDeleting)
    }
}

struct AISettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Cloud suggestions").font(.title2.bold())
            Text("Whittle uses Gemini Decision 2. When you click Suggest, it sends re-encoded photo copies, up to 1600 pixels, to Google. It does not send Photos identifiers, filenames, location metadata, or your decisions. Visible content in the photos is still shared.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Use a paid API project for personal photos. Google's free-tier terms allow data use to improve its products; paid-tier terms differ.")
                .font(.callout).foregroundStyle(.secondary)
            Link("Google API terms", destination: URL(string: "https://ai.google.dev/gemini-api/terms")!)
            Divider()
            HStack(spacing: 6) {
                if model.hasAPIKey {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                    Text("API key saved").fontWeight(.medium)
                    if let suffix = model.keySuffix {
                        Text("· ends in \(suffix)").foregroundStyle(.secondary)
                    }
                } else {
                    Image(systemName: "xmark.circle").foregroundStyle(.secondary)
                    Text("No API key saved").foregroundStyle(.secondary)
                }
            }
            SecureField(model.hasAPIKey ? "Paste a replacement key…" : "Paste API key…", text: $model.apiKeyInput)
                .textFieldStyle(.roundedBorder)
            HStack {
                Button("Save key") {
                    do { try model.saveAPIKey(model.apiKeyInput); model.apiKeyInput = ""; model.settingsError = nil }
                    catch { model.settingsError = error.localizedDescription }
                }
                .disabled(model.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if model.hasAPIKey {
                    Button("Remove key", role: .destructive) {
                        do { try model.removeAPIKey(); model.settingsError = nil }
                        catch { model.settingsError = error.localizedDescription }
                    }
                }
                Spacer()
                Link("Get an API key", destination: URL(string: "https://aistudio.google.com/api-keys")!)
            }
            Toggle("Allow sending photo copies to Google when I click Suggest", isOn: $model.cloudAllowed)
            if let error = model.settingsError { Text(error).foregroundStyle(.red).font(.callout) }
            Text("Scanning and manual review need no key. No app telemetry. The model never marks or deletes photos by itself.")
                .font(.caption).foregroundStyle(.secondary)
            HStack { Spacer(); Button("Done") { model.showSettings = false }.keyboardShortcut(.defaultAction) }
        }
        .padding(Layout.l).frame(width: 500)
        .textSelection(.enabled)
    }
}

// MARK: - Thumbnail (loads via AppModel; no local @State macro)
struct AssetThumbnail: View {
    @EnvironmentObject var model: AppModel
    let assetID: String
    let maxDimension: CGFloat
    var fit = false

    var body: some View {
        Group {
            if let image = model.thumbnailImages[assetID] {
                Image(nsImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
            } else {
                ZStack { Rectangle().fill(.quaternary); ProgressView().controlSize(.small) }
            }
        }
        .task(id: assetID) {
            guard model.thumbnailImages[assetID] == nil else { return }
            guard let asset = PhotoLibraryService.fetchAssets(withIdentifiers: [assetID]).first else { return }
            let loaded = await PhotoLibraryService.loadImage(for: asset, maxDimension: maxDimension * 2)
            guard !Task.isCancelled else { return }
            model.thumbnailImages[assetID] = loaded
        }
    }
}
