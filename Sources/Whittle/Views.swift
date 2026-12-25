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
    static let sidebarWidth: CGFloat = 264
    static let sidebarMinWidth: CGFloat = 236
    static let sidebarMaxWidth: CGFloat = 320

    // macOS 26+ draws a glass title bar over split-view content without
    // insetting it, so top bars clear it with this token.
    static let titleBarClearance: CGFloat = 52

    // Photo card dimensions
    static let cardAspectRatio: CGFloat = 4 / 3
    static let cardMinWidth: CGFloat = 232
    static let cardMaxWidth: CGFloat = 420
    static let cardSpacing: CGFloat = 12
    static let cornerRadius: CGFloat = 10

    // Amber accent (muted, <80% saturation per taste-design rules)
    static let accent = Color(red: 1, green: 0.75, blue: 0.20)
    static let accentDim = Color(red: 1, green: 0.75, blue: 0.20).opacity(0.15)
    static let accentInk = Color.black.opacity(0.88)

    // Photo caption scrim and decision colors (AA on dark scrims)
    static let scrim = Color.black.opacity(0.84)
    static let keepTint = Color(red: 0.12, green: 0.52, blue: 0.27)
    static let discardTint = Color(red: 0.74, green: 0.20, blue: 0.18)
    static let keepText = Color(red: 0.47, green: 0.86, blue: 0.58)
    static let discardText = Color(red: 1.0, green: 0.58, blue: 0.53)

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
        .frame(minWidth: 720, minHeight: 520)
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
        VStack(spacing: Layout.m) {
            Image(systemName: "photo.stack")
                .font(.system(size: 52))
                .foregroundStyle(.tint)
            Text("Find your best shots")
                .font(.title.bold())
            VStack(alignment: .leading, spacing: Layout.s) {
                Label("Whittle groups visually similar photos from your library.", systemImage: "rectangle.stack")
                Label("Ask Gemini Decision 2 to score a group and suggest keepers — optional, uses your own API key.", systemImage: "sparkles")
                Label("Nothing is ever deleted without your explicit confirmation.", systemImage: "hand.raised")
            }
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Button("Grant Photos Access", systemImage: "lock.open") {
                Task { await model.requestAccess() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("Used only on this Mac. You can change this in System Settings › Privacy & Security › Photos.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Layout.xl)
        .frame(maxWidth: 560)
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
        .padding(Layout.xl)
    }
}

// MARK: - Main Interface
struct MainView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: Layout.sidebarMinWidth, ideal: Layout.sidebarWidth)
        } detail: {
            detail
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

    @ViewBuilder private var detail: some View {
        Group {
            if model.needsPhotoPermission {
                WelcomeView()
            } else if model.isPhotoPermissionDenied {
                PermissionDeniedView()
            } else if let cluster = model.selectedCluster {
                ClusterDetailView(cluster: cluster).id(cluster.items.map(\.id))
            } else {
                EmptyDetailView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Layout.background)
    }
}

struct EmptyDetailView: View {
    var body: some View {
        VStack(spacing: Layout.m) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(width: 84, height: 84)
                .background(Layout.tertiaryFill, in: Circle())
                .accessibilityHidden(true)
            VStack(spacing: Layout.xs) {
                Text("Review similar photos")
                    .font(.title2.weight(.semibold))
                Text("Scan a date range, then pick a group in the sidebar. Manual review needs no API key.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 380)
            }
        }
        .padding(Layout.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Sidebar
struct SidebarView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            sidebarControls
                .padding(.top, Layout.titleBarClearance)
                .padding(.horizontal, Layout.m)
                .padding(.bottom, Layout.m)

            List(selection: $model.selectedClusterID) {
                if model.scanRange == .custom {
                    Section("Custom range") {
                        DatePicker("From", selection: $model.customStart, in: ...model.customEnd, displayedComponents: .date)
                        DatePicker("To", selection: $model.customEnd, in: model.customStart...Date(), displayedComponents: .date)
                    }
                }
                if model.isScanning || !model.clusters.isEmpty {
                    Section {
                        scanStatus
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    if model.clusters.isEmpty {
                        Text(model.isScanning ? "Finding similar shots…" : "Choose a range and scan.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, Layout.xs)
                    } else {
                        ForEach(model.clusters) { cluster in
                            ClusterRow(cluster: cluster).tag(cluster.id)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .disabled(model.isDeleting)
            .frame(maxHeight: .infinity)
            Divider()
            sidebarFooter
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .confirmationDialog("Start a new scan?", isPresented: $model.confirmScan) {
            Button("Clear review decisions and scan", role: .destructive) { model.startScan() }
        } message: {
            Text("This clears the current review decisions and suggestions. It does not delete any photos.")
        }
    }

    private var sidebarControls: some View {
        VStack(alignment: .leading, spacing: Layout.s) {
            Picker("Scan range", selection: $model.scanRange) {
                ForEach(ScanRange.allCases) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .disabled(model.isScanning || model.isDeleting)
            .frame(maxWidth: .infinity, alignment: .leading)

            if model.isScanning {
                Button {
                    model.cancelScan()
                } label: {
                    Label("Stop scan", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.isDeleting)
                .help("Stop scanning")
            } else {
                Button {
                    if model.decisions.values.contains(where: { $0 != .undecided }) {
                        model.confirmScan = true
                    } else {
                        model.startScan()
                    }
                } label: {
                    Label("Scan", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Layout.accent)
                .foregroundStyle(Layout.accentInk)
                .keyboardShortcut("r")
                .disabled(model.isDeleting || model.needsPhotoPermission || model.isPhotoPermissionDenied)
                .help("Scan the selected range for similar shots")
            }
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: Layout.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(model.reviewedCount) of \(model.clusters.count) groups reviewed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            if !model.discardedIDs.isEmpty {
                Button("Review \(model.discardedIDs.count) discards…", systemImage: "trash") {
                    model.showReview = true
                }
                .disabled(model.isDeleting || model.isScanning)
                .popover(isPresented: $model.showReview) { StagedReviewView() }
            }
            Text("Scanning stays on this Mac. Suggest sends photo copies to Google.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Layout.m)
        .frame(maxWidth: .infinity, alignment: .leading)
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
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: Layout.xs + 2))
                .overlay {
                    RoundedRectangle(cornerRadius: Layout.xs + 2)
                        .strokeBorder(.white.opacity(0.14), lineWidth: 1)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(cluster.items.count) photos")
                    .font(.system(.body, weight: .semibold))
                    .lineLimit(1)
                Text(cluster.dateLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Layout.xs)
            if model.isResolved(cluster) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel("Reviewed")
            } else if case .loading = model.judgeStates[cluster.id] ?? .idle {
                ProgressView().controlSize(.mini)
            } else if let verdict = model.verdicts[cluster.id] {
                Image(systemName: verdict.reviewReason != nil ? "equal.circle" : "sparkles")
                    .foregroundStyle(verdict.reviewReason != nil ? Color.secondary : Layout.accent)
                    .accessibilityLabel(verdict.reviewReason != nil ? "Manual choice needed" : "Keeper set ready")
            }
        }
        .padding(.vertical, 3)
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
                LazyVGrid(columns: [
                    GridItem(
                        .adaptive(minimum: Layout.cardMinWidth, maximum: Layout.cardMaxWidth),
                        spacing: Layout.cardSpacing,
                        alignment: .top)
                ], spacing: Layout.cardSpacing) {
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
                        .aspectRatio(Layout.cardAspectRatio, contentMode: .fit)
                        .onTapGesture { model.focusedIndex = index }
                    }
                }
                .padding(Layout.m)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .onKeyPress { press in handleKey(press, model: model, cluster: cluster) }
            Divider()
            keyboardHintBar
        }
        .padding(.top, Layout.titleBarClearance)
        .navigationTitle("\(cluster.items.count) photos")
        .navigationSubtitle(cluster.dateLabel)
        .overlay {
            if model.zoomed {
                ZoomOverlay(cluster: cluster)
            }
        }
    }

    private var keyboardHintBar: some View {
        HStack(spacing: 0) {
            Text("← →  move    Space  zoom    A  accept    Return  keep    ⌫  discard")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, Layout.m)
                .padding(.vertical, Layout.s)
            Spacer(minLength: 0)
        }
    }
}

struct ZoomOverlay: View {
    @EnvironmentObject var model: AppModel
    let cluster: PhotoCluster

    var body: some View {
        ZStack {
            Color.black.opacity(0.96).ignoresSafeArea()
            if !cluster.items.isEmpty {
                let zoomIndex = min(max(model.focusedIndex, 0), cluster.items.count - 1)
                AssetThumbnail(assetID: cluster.items[zoomIndex].id, maxDimension: 1600, fit: true)
                    .padding(Layout.l)
                    .padding(.top, Layout.titleBarClearance)
            }
            VStack {
                HStack {
                    Spacer()
                    Button("Close zoom (Space / Esc)", systemImage: "xmark") {
                        model.zoomed = false
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
                Spacer()
            }
            .padding(Layout.m)
            .padding(.top, Layout.titleBarClearance)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.zoomed = false }
        .accessibilityLabel("Zoomed photo \(model.focusedIndex + 1)")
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
        HStack(alignment: .center, spacing: Layout.m) {
            VStack(alignment: .leading, spacing: Layout.xs) {
                HStack(spacing: Layout.xs) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Layout.accent)
                        .accessibilityHidden(true)
                    Text("Gemini Decision 2")
                        .font(.caption.weight(.semibold))
                    Text("· cloud")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                status
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                if model.verdicts[cluster.id] != nil {
                    Text("Model estimates · four equally weighted criteria, 0–2 each · experimental cutoffs")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: Layout.s)
            if case .loading = model.judgeStates[cluster.id] ?? .idle {
                ProgressView().controlSize(.small)
                Button("Cancel") { model.cancelJudge() }
            } else {
                HStack(spacing: Layout.s) {
                    Button(model.verdicts[cluster.id] == nil ? "Suggest" : "Score again", systemImage: "sparkles") {
                        model.judge(cluster: cluster)
                    }
                    .buttonStyle(.bordered)
                    .disabled(!model.canSuggest)
                    .help("Send this group's photo copies to Google for rubric scoring")
                    if let verdict = model.verdicts[cluster.id], verdict.reviewReason == nil {
                        Button("Accept set", systemImage: "checkmark") { model.acceptSuggestion(cluster: cluster) }
                            .buttonStyle(.borderedProminent)
                            .tint(Layout.accent)
                            .foregroundStyle(Layout.accentInk)
                            .disabled(model.isDeleting)
                            .help("Keep the suggestion and mark the rest as discards. Nothing is deleted yet.")
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, Layout.m)
        .padding(.vertical, Layout.m - 4)
    }

    @ViewBuilder private var status: some View {
        switch model.judgeStates[cluster.id] ?? .idle {
        case .idle:
            if model.canSuggest {
                Text("Choose manually, or ask for a technical comparison.")
                    .foregroundStyle(.secondary)
            } else if model.isScanning {
                Text("Finish or stop scanning before requesting a suggestion.")
                    .foregroundStyle(.secondary)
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
                .foregroundStyle(.orange)
                .textSelection(.enabled)
        case .done:
            if let verdict = model.verdicts[cluster.id] {
                if verdict.reviewReason == nil {
                    Text("Keep \(verdict.keepIndices.count) of \(cluster.items.count): Photos \(verdict.keepIndices.map { String($0 + 1) }.joined(separator: ", "))")
                        .font(.headline)
                } else {
                    VStack(alignment: .leading, spacing: Layout.xs) {
                        Text("Keep all for now").font(.headline)
                        Text(verdict.reviewReason ?? "Choose manually.")
                            .foregroundStyle(.secondary)
                    }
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
                .opacity(decision == .discard ? 0.35 : 1)
        }
        .overlay(alignment: .top) { topBar }
        .overlay(alignment: .bottom) { captionScrim }
        .clipShape(RoundedRectangle(cornerRadius: Layout.cornerRadius))
        .contentShape(RoundedRectangle(cornerRadius: Layout.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Layout.cornerRadius)
                .strokeBorder(borderColor, lineWidth: isFocused || isSuggested ? 2.5 : 0)
        }
    }

    private var borderColor: Color {
        if isFocused { return Color.accentColor }
        if isSuggested { return Layout.accent }
        return .clear
    }

    private var topBar: some View {
        HStack(spacing: Layout.s) {
            Text("\(index + 1)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(.black.opacity(0.62), in: Circle())
                .accessibilityLabel("Photo \(index + 1)")
            if isSuggested {
                Label("Suggested", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Layout.accentInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Layout.accent, in: Capsule())
                    .accessibilityLabel("Suggested keeper")
            }
            Spacer(minLength: Layout.xs)
            Button(action: zoom) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(.black.opacity(0.62), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Zoom photo \(index + 1)")
            .accessibilityLabel("Zoom photo \(index + 1)")
        }
        .padding(Layout.s)
    }

    private var captionScrim: some View {
        VStack(alignment: .leading, spacing: Layout.s) {
            if let assessment {
                Text(assessment.summary)
                    .font(.caption)
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Model rubric: \(assessment.summary)")
            }
            HStack(spacing: Layout.xs) {
                if decision != .undecided {
                    Label(decision == .keep ? "Kept" : "Discard",
                          systemImage: decision == .keep ? "checkmark.circle.fill" : "trash.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(decision == .keep ? Layout.keepText : Layout.discardText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.55), in: Capsule())
                }
                Spacer(minLength: Layout.xs)
                decisionButton(decision == .keep ? "Kept" : "Keep", systemImage: "checkmark",
                               active: decision == .keep, tint: Layout.keepTint) { set(.keep) }
                    .accessibilityLabel("Keep photo \(index + 1)")
                decisionButton(decision == .discard ? "Discarded" : "Discard", systemImage: "trash",
                               active: decision == .discard, tint: Layout.discardTint) { set(.discard) }
                    .accessibilityLabel("Discard photo \(index + 1)")
            }
            .disabled(model.isDeleting)
        }
        .padding(.horizontal, Layout.s + 4)
        .padding(.top, Layout.xl)
        .padding(.bottom, Layout.s + 4)
        .background {
            LinearGradient(stops: [
                .init(color: .black.opacity(0), location: 0),
                .init(color: .black.opacity(0.55), location: 0.35),
                .init(color: Layout.scrim, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
    }

    private func decisionButton(_ title: String, systemImage: String, active: Bool, tint: Color,
                                action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, Layout.s + 2)
                .padding(.vertical, 6)
                .background(active ? tint : Color.white.opacity(0.20), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(.white.opacity(active ? 0 : 0.28), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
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
        VStack(alignment: .leading, spacing: Layout.m - 4) {
            Text("Review discards").font(.headline)
            Text("macOS will ask you to confirm. Deleted photos stay in Recently Deleted for about 30 days.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76))], spacing: Layout.s) {
                    ForEach(staged) { item in
                        VStack(spacing: Layout.xs) {
                            AssetThumbnail(assetID: item.id, maxDimension: 80)
                                .frame(width: 76, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: Layout.xs + 2))
                                .contentShape(Rectangle())
                            Button("Undo") { model.setDecision(.undecided, for: item.id) }
                                .font(.caption)
                                .accessibilityLabel("Undo discard")
                        }
                    }
                }
            }
            .frame(height: 240)
            HStack {
                Button("Clear discards") { model.clearDiscards(); dismiss() }
                Spacer()
                Button(model.isDeleting ? "Deleting…" : "Delete \(staged.count) photos…", role: .destructive) {
                    Task { await model.deleteDiscarded(); dismiss() }
                }
                .disabled(staged.isEmpty || model.isScanning)
            }
        }
        .padding(Layout.m)
        .frame(width: 400)
        .disabled(model.isDeleting)
        .interactiveDismissDisabled(model.isDeleting)
    }
}

struct AISettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.m) {
            Text("Cloud suggestions").font(.title2.bold())
            Text("Whittle uses Gemini Decision 2. When you click Suggest, it sends re-encoded photo copies, up to 1600 pixels, to Google. It does not send Photos identifiers, filenames, location metadata, or your decisions. Visible content in the photos is still shared.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Use a paid API project for personal photos. Google's free-tier terms allow data use to improve its products; paid-tier terms differ.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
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
                .fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button("Done") { model.showSettings = false }.keyboardShortcut(.defaultAction) }
        }
        .padding(Layout.l)
        .frame(width: 500)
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
