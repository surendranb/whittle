import AppKit
import Photos
import SwiftUI
import Vision
import WhittleCore

@MainActor
final class AppModel: ObservableObject {
    @Published var authStatus = PhotoLibraryService.currentAuthorization()
    @Published var scanRange = ScanRange(
        rawValue: UserDefaults.standard.string(forKey: "scanRange") ?? "") ?? .month {
        didSet { UserDefaults.standard.set(scanRange.rawValue, forKey: "scanRange") }
    }
    @Published var customStart = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
    @Published var customEnd = Date()
    @Published var scanState: ScanState = .idle
    @Published var clusters: [PhotoCluster] = []
    @Published var selectedClusterID: String?
    @Published var decisions: [String: Decision] = [:]
    @Published var verdicts: [String: DecisionVerdict] = [:]
    @Published var judgeStates: [String: JudgeState] = [:]
    @Published var hasAPIKey = KeychainStore.exists
    @Published var keySuffix: String?
    @Published var cloudAllowed = UserDefaults.standard.bool(forKey: "decisions.cloudAllowed") {
        didSet {
            UserDefaults.standard.set(cloudAllowed, forKey: "decisions.cloudAllowed")
            if !cloudAllowed { cancelJudge() }
        }
    }
    @Published var isDeleting = false
    @Published var deleteError: String?

    // View-local UI state kept in the model because this CLT-only toolchain
    // cannot expand SwiftUI property-wrapper macros (@State, @FocusState).
    @Published var showSettings = false
    @Published var confirmScan = false
    @Published var showReview = false
    @Published var focusedIndex = 0
    @Published var zoomed = false
    @Published var gridFocused = false
    @Published var apiKeyInput = ""
    @Published var settingsError: String?
    @Published var thumbnailImages: [String: NSImage] = [:]

    private var scanTask: Task<Void, Never>?
    private var scanToken = UUID()
    private var judgeTask: Task<Void, Never>?
    private var judgeToken = UUID()
    private var judgingClusterID: String?

    var selectedCluster: PhotoCluster? {
        clusters.first { $0.id == selectedClusterID }
    }

    var isScanning: Bool {
        if case .scanning = scanState { return true }
        return false
    }

    var canSuggest: Bool { hasAPIKey && cloudAllowed && !isScanning && !isDeleting }

    var discardedIDs: [String] {
        clusters.flatMap(\.items).compactMap { decisions[$0.id] == .discard ? $0.id : nil }
    }

    var reviewedCount: Int { clusters.filter(isResolved).count }

    func isResolved(_ cluster: PhotoCluster) -> Bool {
        cluster.items.allSatisfy { (decisions[$0.id] ?? .undecided) != .undecided }
    }

    func requestAccess() async {
        authStatus = await PhotoLibraryService.requestAuthorization()
    }

    var needsPhotoPermission: Bool { authStatus == .notDetermined }
    var isPhotoPermissionDenied: Bool { authStatus == .denied || authStatus == .restricted }

    func refreshAuthStatus() {
        authStatus = PhotoLibraryService.currentAuthorization()
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") {
            NSWorkspace.shared.open(url)
        }
    }

    func saveAPIKey(_ key: String) throws {
        try KeychainStore.save(key)
        cancelJudge()
        refreshKeyState()
    }

    func removeAPIKey() throws {
        cancelJudge()
        try KeychainStore.delete()
        refreshKeyState()
    }

    init() {
        refreshKeyState()
    }

    /// Reflects real Keychain state, including a last-4 hint for the settings UI.
    func refreshKeyState() {
        hasAPIKey = KeychainStore.exists
        guard let key = (try? KeychainStore.load()) ?? nil, key.count >= 4 else {
            keySuffix = nil
            return
        }
        keySuffix = String(key.suffix(4))
    }

    func startScan() {
        guard !isDeleting else { return }
        // Never scan silently without access: surface the permission prompt instead.
        guard !needsPhotoPermission, !isPhotoPermissionDenied else {
            Task { await requestAccess() }
            return
        }
        cancelScan()
        cancelJudge()
        clusters = []
        decisions = [:]
        verdicts = [:]
        judgeStates = [:]
        selectedClusterID = nil

        let start = scanRange == .custom ? Calendar.current.startOfDay(for: customStart) : scanRange.startDate
        let end = scanRange == .custom
            ? Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: customEnd))
            : nil
        let token = scanToken
        scanState = .scanning(done: 0, total: 0)
        scanTask = Task { await scan(start: start, end: end, token: token) }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        scanToken = UUID()
        if isScanning { scanState = .idle }
    }

    private func scan(start: Date?, end: Date?, token: UUID) async {
        let assets = PhotoLibraryService.fetchImageAssets(since: start, until: end)
        let byID = Dictionary(uniqueKeysWithValues: assets.map { ($0.localIdentifier, $0) })
        scanState = .scanning(done: 0, total: assets.count)
        var grouper = VisualGrouper(threshold: 0.6)
        var representatives: [String: VNFeaturePrintObservation] = [:]
        var lastPublish = Date.distantPast
        func publish() {
            clusters = grouper.groups.filter { $0.count >= 2 }.reversed().map { ids in
                PhotoCluster(id: ids[0], items: ids.map {
                    PhotoItem(id: $0, creationDate: byID[$0]?.creationDate)
                })
            }
        }
        for (index, asset) in assets.enumerated() {
            guard !Task.isCancelled, scanToken == token else { return }
            if let image = await PhotoLibraryService.loadImage(for: asset, maxDimension: 512),
               let cg = image.cgImageForVision, let print = await Self.featurePrint(for: cg) {
                guard !Task.isCancelled, scanToken == token else { return }
                let id = asset.localIdentifier
                grouper.add(id) { representative in
                    guard let reference = representatives[representative] else { return nil }
                    return VisionSimilarity.distance(print, reference)
                }
                if grouper.groups.last?.first == id { representatives[id] = print }
            }
            guard !Task.isCancelled, scanToken == token else { return }
            // Throttle List updates so scanning doesn't overwhelm SwiftUI while photos are being reviewed.
            if Date().timeIntervalSince(lastPublish) >= 0.5 {
                publish()
                lastPublish = Date()
            }
            scanState = .scanning(done: index + 1, total: assets.count)
            await Task.yield()
        }
        guard !Task.isCancelled, scanToken == token else { return }
        publish()
        scanState = .finished(clusters: clusters.count, photosScanned: assets.count)
        scanTask = nil
        if selectedClusterID == nil { selectedClusterID = clusters.first?.id }
    }

    private static func featurePrint(for image: CGImage) async -> VNFeaturePrintObservation? {
        // Vision occasionally hangs on a malformed image; it must not block the entire scan.
        await withCheckedContinuation { continuation in
            let queue = DispatchQueue(label: "whittle.vision-deadline")
            var finished = false
            DispatchQueue.global(qos: .userInitiated).async {
                let result = VisionSimilarity.featurePrint(for: image)
                queue.sync {
                    guard !finished else { return }
                    finished = true
                    continuation.resume(returning: result)
                }
            }
            queue.asyncAfter(deadline: .now() + 15) {
                guard !finished else { return }
                finished = true
                continuation.resume(returning: nil)
            }
        }
    }

    func judge(cluster: PhotoCluster) {
        guard canSuggest else { return }
        cancelJudge()
        guard (2...DecisionRubric.maxPhotos).contains(cluster.items.count) else {
            judgeStates[cluster.id] = .failed(DecisionError.invalidGroup.localizedDescription)
            return
        }
        let token = judgeToken
        judgingClusterID = cluster.id
        verdicts.removeValue(forKey: cluster.id)
        judgeStates[cluster.id] = .loading(stage: "Preparing photos…", startedAt: Date())
        judgeTask = Task {
            let started = Date()
            defer {
                if judgeToken == token {
                    judgeTask = nil
                    judgingClusterID = nil
                }
            }
            do {
                guard let key = try KeychainStore.load() else { throw DecisionError.missingKey }
                let assets = PhotoLibraryService.fetchAssets(withIdentifiers: cluster.items.map(\.id))
                let byID = Dictionary(uniqueKeysWithValues: assets.map { ($0.localIdentifier, $0) })
                var jpegs: [Data] = []
                for (index, item) in cluster.items.enumerated() {
                    try Task.checkCancellation()
                    guard let asset = byID[item.id],
                          let image = await PhotoLibraryService.loadImage(
                            for: asset, maxDimension: CGFloat(DecisionRubric.imageDimension)),
                          let jpeg = await Task.detached(priority: .userInitiated, operation: {
                              image.jpegData(quality: 0.85)
                          }).value else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    try Task.checkCancellation()
                    guard judgeToken == token else { return }
                    jpegs.append(jpeg)
                    judgeStates[cluster.id] = .loading(
                        stage: "Prepared \(index + 1) of \(cluster.items.count) photos…", startedAt: started)
                }
                guard judgeToken == token, cloudAllowed else { return }
                judgeStates[cluster.id] = .loading(
                    stage: "Google is scoring \(jpegs.count) photos…", startedAt: started)
                let verdict = try await DecisionsClient.judge(jpegs: jpegs, apiKey: key)
                try Task.checkCancellation()
                guard judgeToken == token else { return }
                verdicts[cluster.id] = verdict
                judgeStates[cluster.id] = .done
            } catch {
                guard judgeToken == token, !Task.isCancelled else { return }
                judgeStates[cluster.id] = .failed(error.localizedDescription)
            }
        }
    }

    func cancelJudge() {
        judgeTask?.cancel()
        judgeTask = nil
        judgeToken = UUID()
        if let id = judgingClusterID { judgeStates[id] = .idle }
        judgingClusterID = nil
    }

    func acceptSuggestion(cluster: PhotoCluster) {
        guard !isDeleting,
              let verdict = verdicts[cluster.id], !verdict.keepIndices.isEmpty,
              verdict.keepIndices.count < cluster.items.count,
              verdict.keepIndices.allSatisfy({ cluster.items.indices.contains($0) }),
              verdict.photos.count == cluster.items.count else { return }
        let keep = Set(verdict.keepIndices)
        for (index, item) in cluster.items.enumerated() {
            decisions[item.id] = keep.contains(index) ? .keep : .discard
        }
        guard let current = clusters.firstIndex(where: { $0.id == cluster.id }) else { return }
        let ordered = clusters[(current + 1)...] + clusters[...current]
        if let next = ordered.first(where: { !isResolved($0) }) { selectedClusterID = next.id }
    }

    func setDecision(_ decision: Decision, for itemID: String) {
        guard !isDeleting else { return }
        decisions[itemID] = decision
    }

    func clearDiscards() {
        guard !isDeleting else { return }
        decisions = decisions.filter { $0.value != .discard }
    }

    func deleteDiscarded() async {
        guard !isDeleting, !isScanning else { return }
        let ids = discardedIDs
        guard !ids.isEmpty else { return }
        isDeleting = true
        cancelJudge()
        defer { isDeleting = false }
        do {
            try await PhotoLibraryService.deleteAssets(withIdentifiers: ids)
            let removed = Set(ids)
            clusters = clusters.compactMap { cluster in
                guard cluster.items.contains(where: { removed.contains($0.id) }) else { return cluster }
                // Even a surviving group has new indices, so its old recommendation is no longer valid.
                verdicts.removeValue(forKey: cluster.id)
                judgeStates.removeValue(forKey: cluster.id)
                let remaining = cluster.items.filter { !removed.contains($0.id) }
                return remaining.count >= 2 ? PhotoCluster(id: cluster.id, items: remaining) : nil
            }
            let remainingIDs = Set(clusters.flatMap(\.items).map(\.id))
            decisions = decisions.filter { remainingIDs.contains($0.key) }
            if selectedCluster == nil { selectedClusterID = clusters.first?.id }
        } catch {
            let ns = error as NSError
            if ns.domain == PHPhotosErrorDomain, ns.code == PHPhotosError.userCancelled.rawValue { return }
            deleteError = error.localizedDescription
        }
    }
}
