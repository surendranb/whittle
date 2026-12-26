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
        .sheet(isPresented: $model.showDecisionsGuide) { DecisionGuideView() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // The user may grant or revoke Photos access in System Settings while we run.
            model.refreshAuthStatus()
        }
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
                .help(model.hasSavedAPIKey ? "AI settings — key saved in Keychain"
                      : model.hasAPIKey ? "AI settings — key active for this session"
                      : "AI settings — no API key")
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

    private var detail: some View {
        GeometryReader { proxy in
            Group {
                if model.needsPhotoPermission {
                    if model.onboardingDismissed { PhotoAccessPromptView() } else { FirstRunView() }
                } else if model.isPhotoPermissionDenied {
                    PhotoAccessDeniedView()
                } else if let cluster = model.selectedCluster {
                    ClusterDetailView(cluster: cluster).id(cluster.items.map(\.id))
                } else {
                    EmptyDetailView()
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .background(Layout.background)
        }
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
        GeometryReader { proxy in
            VStack(spacing: 0) {
                sidebarControls
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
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
                    .layoutPriority(1)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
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
            Text("\(model.reviewedCount) of \(model.clusters.count) groups reviewed")
                .font(.caption)
                .foregroundStyle(.secondary)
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
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Divider()
            photoGrid
            Divider()
            KeyboardHintBar()
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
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

    /// Fills the available width with as many cards as the group has (up to
    /// what fits), caps card size, and centres the grid when it is narrower
    /// than the detail pane — no snap-to-edge dead space at wide widths.
    private var photoGrid: some View {
        GeometryReader { geo in
            let spacing = Layout.cardSpacing
            let available = max(geo.size.width - Layout.m * 2, Layout.cardMinWidth)
            let fitCount = max(1, Int((available + spacing) / (Layout.cardMinWidth + spacing)))
            let itemCount = max(cluster.items.count, 1)
            let columns = max(1, min(fitCount, itemCount))
            let rawWidth = (available - CGFloat(columns - 1) * spacing) / CGFloat(columns)
            let cardWidth = min(max(rawWidth, 1), Layout.cardMaxWidth)
            let gridWidth = cardWidth * CGFloat(columns) + spacing * CGFloat(columns - 1)

            ScrollView {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.fixed(cardWidth), spacing: spacing, alignment: .top),
                        count: columns),
                    spacing: spacing
                ) {
                    ForEach(Array(cluster.items.enumerated()), id: \.element.id) { index, item in
                        PhotoCard(
                            item: item, index: index,
                            chips: model.verdicts[cluster.id]?.reasonChips(for: index) ?? [],
                            isSuggested: model.verdicts[cluster.id].map {
                                $0.reviewReason == nil && $0.keepIndices.contains(index)
                            } ?? false,
                            isBestInGroup: model.verdicts[cluster.id]?.bestInGroup?.topIndex == index,
                            isFocused: model.focusedIndex == index
                        ) {
                            model.focusedIndex = index
                            model.zoomed = true
                        }
                        .aspectRatio(Layout.cardAspectRatio, contentMode: .fit)
                        .onTapGesture { model.focusedIndex = index }
                    }
                }
                .frame(width: gridWidth)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Layout.m)
            }
            .onKeyPress { press in handleKey(press, model: model, cluster: cluster) }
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
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Layout.m) {
                info
                Spacer(minLength: Layout.s)
                actions
            }
            VStack(alignment: .leading, spacing: Layout.s) {
                info
                HStack(spacing: Layout.s) {
                    Spacer(minLength: 0)
                    actions
                }
            }
        }
        .padding(.horizontal, Layout.m)
        .padding(.vertical, Layout.m - 4)
    }

    private var info: some View {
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
                Text("Model estimates · technical scores rank photos · composition is subjective · experimental cutoffs")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .layoutPriority(1)
    }

    @ViewBuilder private var actions: some View {
        if case .loading = model.judgeStates[cluster.id] ?? .idle {
            HStack(spacing: Layout.s) {
                ProgressView().controlSize(.small)
                Button("Cancel") { model.cancelJudge() }
                    .help("Stop this suggestion")
            }
            .fixedSize(horizontal: true, vertical: false)
        } else {
            HStack(spacing: Layout.s) {
                if !model.hasAPIKey {
                    Button("Add key…") { model.showSettings = true }
                        .buttonStyle(.bordered)
                        .help("Add a Google AI Studio key for cloud suggestions")
                }
                Button(model.verdicts[cluster.id] == nil ? "Suggest" : "Score again", systemImage: "sparkles") {
                    model.judge(cluster: cluster)
                }
                .buttonStyle(.bordered)
                .disabled(!model.canSuggest)
                .help("Send this group's photo copies to Google for rubric scoring")
                if model.verdicts[cluster.id] != nil {
                    Button("Why?", systemImage: "questionmark.circle") { model.showWhy = true }
                        .buttonStyle(.bordered)
                        .popover(isPresented: $model.showWhy, arrowEdge: .bottom) { WhyPanel(cluster: cluster) }
                        .help("Show every score, named defect, pairwise answer and why each photo was kept or dropped")
                }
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

    @ViewBuilder private var status: some View {
        switch model.judgeStates[cluster.id] ?? .idle {
        case .idle:
            if model.isScanning {
                Text("Finish or stop scanning before requesting a suggestion.").foregroundStyle(.secondary)
            } else if !model.hasAPIKey {
                Label("No API key yet. Scanning and manual review work without one.", systemImage: "key.slash")
                    .foregroundStyle(.secondary)
            } else if model.keyRejected {
                Label("Google rejected the last key. Paste a valid key in AI settings.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else if !model.cloudAllowed {
                Label("Cloud suggestions are off — turn them on in AI settings.", systemImage: "sparkles")
                    .foregroundStyle(.secondary)
            } else {
                Text("Choose manually, or ask for a technical comparison.").foregroundStyle(.secondary)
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
    let chips: [ReasonChip]
    let isSuggested: Bool
    let isBestInGroup: Bool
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
            if isSuggested || isBestInGroup {
                VStack(alignment: .leading, spacing: Layout.xs) {
                    if isSuggested {
                        Label("Suggested", systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Layout.accentInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Layout.accent, in: Capsule())
                            .accessibilityLabel("Suggested keeper")
                    }
                    if isBestInGroup {
                        Label("Best of group", systemImage: "crown.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.92), in: Capsule())
                            .accessibilityLabel("Best of group, second opinion")
                    }
                }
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
            if !chips.isEmpty {
                ChipFlowLayout(spacing: 4) {
                    ForEach(chips) { chip in
                        reasonChip(chip)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Model reasons: " + chips.map(\.text).joined(separator: ", "))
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

    private func reasonChip(_ chip: ReasonChip) -> some View {
        HStack(spacing: 4) {
            if chip.tone == .warning {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.orange)
            } else if chip.tone == .positive {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Layout.keepText)
            }
            Text(chip.text)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.black.opacity(0.58), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1) }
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
            APIKeySection()
            Toggle("Allow sending photo copies to Google when I click Suggest", isOn: $model.cloudAllowed)
            Text("Scanning and manual review need no key. No app telemetry. The model never marks or deletes photos by itself.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("How decisions are made…") { model.showDecisionsGuide = true }
                Spacer()
                Button("Done") { model.showSettings = false }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(Layout.l)
        .frame(width: 500)
        .textSelection(.enabled)
        .sheet(isPresented: $model.showDecisionsGuide) { DecisionGuideView() }
    }
}

// MARK: - Thumbnail (loads via AppModel; no local @State macro)
struct AssetThumbnail: View {
    @EnvironmentObject var model: AppModel
    let assetID: String
    let maxDimension: CGFloat
    var fit = false

    /// Key the cache by requested resolution too, so a small sidebar or
    /// review thumbnail for the same photo cannot satisfy a full card request
    /// (which left the first card of every group upscaled and blurry).
    private var cacheKey: String { "\(assetID)#\(Int(maxDimension.rounded()))" }

    var body: some View {
        Group {
            if let image = model.thumbnailImages[cacheKey] {
                Image(nsImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
            } else {
                ZStack { Rectangle().fill(.quaternary); ProgressView().controlSize(.small) }
            }
        }
        .task(id: cacheKey) {
            guard model.thumbnailImages[cacheKey] == nil else { return }
            guard let asset = PhotoLibraryService.fetchAssets(withIdentifiers: [assetID]).first else { return }
            let loaded = await PhotoLibraryService.loadImage(for: asset, maxDimension: maxDimension * 2)
            guard !Task.isCancelled else { return }
            model.thumbnailImages[cacheKey] = loaded
        }
    }
}


// MARK: - Wrapping chip layout for card captions

struct ChipFlowLayout: SwiftUI.Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: SwiftUI.Layout.Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            usedWidth = max(usedWidth, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(usedWidth, maxWidth.isFinite ? maxWidth : usedWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: SwiftUI.Layout.Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
