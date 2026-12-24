import AppKit
import Photos
import SwiftUI

let whittleAmber = Color(red: 1, green: 0.75, blue: 0.20)

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var showSettings = false

    var body: some View {
        Group {
            switch model.authStatus {
            case .authorized, .limited:
                MainView()
            case .notDetermined:
                VStack(spacing: 16) {
                    Image(systemName: "photo.stack").font(.system(size: 48))
                    Text("Keep the best shot.").font(.title.bold())
                    Text("Find similar photos in Apple Photos. You decide what to keep and what to delete.")
                    Button("Grant Photos Access…") { Task { await model.requestAccess() } }
                        .keyboardShortcut(.defaultAction)
                }
                .padding(40)
            default:
                VStack(spacing: 16) {
                    Text("Photos access is denied").font(.title2.bold())
                    Text("Enable Whittle in System Settings → Privacy & Security → Photos.")
                    Button("Open System Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!)
                    }
                }
                .padding(40)
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .toolbar {
            ToolbarItem {
                Button("AI settings", systemImage: "key") { showSettings = true }
            }
        }
        .sheet(isPresented: $showSettings) { AISettingsView() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.authStatus = PhotoLibraryService.currentAuthorization()
        }
    }
}

struct MainView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            SidebarView().navigationSplitViewColumnWidth(min: 250, ideal: 280)
        } detail: {
            if let cluster = model.selectedCluster {
                ClusterDetailView(cluster: cluster).id(cluster.items.map(\.id))
            } else {
                ContentUnavailableView(
                    "Review similar photos", systemImage: "photo.on.rectangle.angled",
                    description: Text("Scan a date range, then select a group. Manual review needs no API key."))
            }
        }
        .alert("Couldn't delete photos", isPresented: Binding(
            get: { model.deleteError != nil }, set: { if !$0 { model.deleteError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.deleteError ?? "")
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmScan = false
    @State private var showReview = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Range", selection: $model.scanRange) {
                    ForEach(ScanRange.allCases) { Text($0.rawValue).tag($0) }
                }
                if model.scanRange == .custom {
                    DatePicker("From", selection: $model.customStart, in: ...model.customEnd, displayedComponents: .date)
                    DatePicker("To", selection: $model.customEnd, in: model.customStart...Date(), displayedComponents: .date)
                }
                if model.isScanning {
                    Button("Stop scan") { model.cancelScan() }.frame(maxWidth: .infinity)
                } else {
                    Button("Scan", systemImage: "magnifyingglass") {
                        if model.decisions.values.contains(where: { $0 != .undecided }) {
                            confirmScan = true
                        } else {
                            model.startScan()
                        }
                    }
                    .keyboardShortcut("r")
                    .frame(maxWidth: .infinity)
                    .disabled(model.isDeleting)
                }
                scanStatus.font(.caption).foregroundStyle(.secondary)
            }
            .padding(12)
            .disabled(model.isDeleting)
            Divider()
            if model.clusters.isEmpty {
                Spacer()
                Text(model.isScanning ? "Finding similar shots…" : "Choose a range and scan.")
                    .foregroundStyle(.secondary)
                    .padding()
                Spacer()
            } else {
                List(model.clusters, selection: $model.selectedClusterID) { cluster in
                    ClusterRow(cluster: cluster).tag(cluster.id)
                }
                .listStyle(.sidebar)
                .disabled(model.isDeleting)
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Text("\(model.reviewedCount) of \(model.clusters.count) groups reviewed")
                    .font(.caption).foregroundStyle(.secondary)
                if !model.discardedIDs.isEmpty {
                    Button("Review \(model.discardedIDs.count) discards…", systemImage: "trash") {
                        showReview = true
                    }
                    .disabled(model.isDeleting || model.isScanning)
                    .popover(isPresented: $showReview) { StagedReviewView() }
                }
                Text("Scanning stays on this Mac. Suggest sends photo copies to Google.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
        }
        .confirmationDialog("Start a new scan?", isPresented: $confirmScan) {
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
        HStack(spacing: 10) {
            AssetThumbnail(assetID: cluster.items[0].id, maxDimension: 48)
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .contentShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading) {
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
        .padding(.vertical, 3)
    }
}

struct ClusterDetailView: View {
    @EnvironmentObject var model: AppModel
    let cluster: PhotoCluster
    @State private var focusedIndex = 0
    @State private var zoomed = false
    @FocusState private var gridFocused: Bool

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
                            isFocused: gridFocused && focusedIndex == index
                        ) {
                            focusedIndex = index
                            zoomed = true
                        }
                        .frame(height: 300)
                        .onTapGesture { focusedIndex = index; gridFocused = true }
                    }
                }
                .padding(12)
            }
            .focusable()
            .focusEffectDisabled()
            .focused($gridFocused)
            .onAppear { gridFocused = true }
            .onKeyPress { press in handleKey(press) }
            Divider()
            Text("← → move · Space zoom · A accept · Return keep · Delete discard")
                .font(.caption).foregroundStyle(.secondary).padding(8)
        }
        .navigationTitle("\(cluster.items.count) photos · \(cluster.dateLabel)")
        .overlay {
            if zoomed {
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.95).ignoresSafeArea()
                    AssetThumbnail(assetID: cluster.items[focusedIndex].id, maxDimension: 1600, fit: true)
                        .padding(24)
                    Button("Close zoom (Space / Esc)", systemImage: "xmark") { zoomed = false }
                        .padding()
                }
                .contentShape(Rectangle())
                .onTapGesture { zoomed = false }
                .accessibilityLabel("Zoomed photo \(focusedIndex + 1)")
            }
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard !model.isDeleting else { return .ignored }
        switch press.key {
        case .leftArrow: focusedIndex = (focusedIndex - 1 + cluster.items.count) % cluster.items.count
        case .rightArrow: focusedIndex = (focusedIndex + 1) % cluster.items.count
        case .space: zoomed.toggle()
        case .escape: zoomed = false
        case .return: toggle(.keep)
        default:
            switch press.characters.lowercased() {
            case "a": model.acceptSuggestion(cluster: cluster)
            case "k": toggle(.keep)
            case "d", "\u{7F}", "\u{08}": toggle(.discard)
            default: return .ignored
            }
        }
        return .handled
    }

    private func toggle(_ decision: Decision) {
        let id = cluster.items[focusedIndex].id
        model.setDecision(model.decisions[id] == decision ? .undecided : decision, for: id)
    }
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
                        .buttonStyle(.borderedProminent).tint(whittleAmber)
                        .disabled(model.isDeleting)
                        .help("Keep the suggestion and mark the rest as discards. Nothing is deleted yet.")
                }
            }
        }
        .padding(12)
    }

    @ViewBuilder private var status: some View {
        switch model.judgeStates[cluster.id] ?? .idle {
        case .idle:
            Text(model.canSuggest ? "Choose manually, or ask for a technical comparison." :
                 model.isScanning ? "Finish or stop scanning before requesting a suggestion." :
                 "Manual review is ready. Enable cloud suggestions in AI settings.")
                .foregroundStyle(.secondary)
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
            .foregroundStyle(.white).padding(10).background(.black.opacity(0.65))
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
            .foregroundStyle(.white).padding(10).background(.black.opacity(0.75))
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isFocused ? Color.accentColor : isSuggested ? whittleAmber : .clear, lineWidth: 3)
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
        .padding(16).frame(width: 400)
        .disabled(model.isDeleting)
        .interactiveDismissDisabled(model.isDeleting)
    }
}

struct AISettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Cloud suggestions").font(.title2.bold())
            Text("Whittle uses Gemini Decision 2. When you click Suggest, it sends re-encoded photo copies, up to 1600 pixels, to Google. It does not send Photos identifiers, filenames, location metadata, or your decisions. Visible content in the photos is still shared.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Use a paid API project for personal photos. Google's free-tier terms allow data use to improve its products; paid-tier terms differ.")
                .font(.callout).foregroundStyle(.secondary)
            Link("Google API terms", destination: URL(string: "https://ai.google.dev/gemini-api/terms")!)
            Divider()
            Text(model.hasAPIKey ? "An API key is stored in Keychain." : "Add a Google AI Studio API key.")
            SecureField(model.hasAPIKey ? "Paste a replacement key…" : "Paste API key…", text: $key)
                .textFieldStyle(.roundedBorder)
            HStack {
                Button("Save key") {
                    do { try model.saveAPIKey(key); key = ""; error = nil }
                    catch { self.error = error.localizedDescription }
                }
                .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if model.hasAPIKey {
                    Button("Remove key", role: .destructive) {
                        do { try model.removeAPIKey(); error = nil }
                        catch { self.error = error.localizedDescription }
                    }
                }
                Spacer()
                Link("Get an API key", destination: URL(string: "https://aistudio.google.com/api-keys")!)
            }
            Toggle("Allow sending photo copies to Google when I click Suggest", isOn: $model.cloudAllowed)
            if let error { Text(error).foregroundStyle(.red).font(.callout) }
            Text("Scanning and manual review need no key. No app telemetry. The model never marks or deletes photos by itself.")
                .font(.caption).foregroundStyle(.secondary)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(24).frame(width: 500)
        .textSelection(.enabled)
    }
}

struct AssetThumbnail: View {
    let assetID: String
    let maxDimension: CGFloat
    var fit = false
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
            } else {
                ZStack { Rectangle().fill(.quaternary); ProgressView().controlSize(.small) }
            }
        }
        .task(id: assetID) {
            guard let asset = PhotoLibraryService.fetchAssets(withIdentifiers: [assetID]).first else { return }
            let loaded = await PhotoLibraryService.loadImage(for: asset, maxDimension: maxDimension * 2)
            guard !Task.isCancelled else { return }
            image = loaded
        }
    }
}
