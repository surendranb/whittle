import AppKit
import Photos
import SwiftUI
import Vision
import WhittleCore

@MainActor
final class AppModel: ObservableObject {
    @Published var authStatus = PhotoLibraryService.currentAuthorization()
    @Published var isRequestingPhotoAccess = false
    @Published var onboardingDismissed = UserDefaults.standard.bool(forKey: "onboarding.dismissed") {
        didSet { UserDefaults.standard.set(onboardingDismissed, forKey: "onboarding.dismissed") }
    }
    @Published var scanRange = ScanRange(
        rawValue: UserDefaults.standard.string(forKey: "scanRange") ?? "") ?? .month {
        didSet { UserDefaults.standard.set(scanRange.rawValue, forKey: "scanRange") }
    }
    @Published var customStart = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
    @Published var customEnd = Date()
    @Published var scanState: ScanState = .idle
    @Published var clusters: [PhotoCluster] = []
    @Published var selectedClusterID: String? {
        didSet { if oldValue != selectedClusterID { showWhy = false } }
    }
    @Published var decisions: [String: Decision] = [:]
    @Published var verdicts: [String: DecisionVerdict] = [:]
    @Published var judgeStates: [String: JudgeState] = [:]

    // The key lives in memory for the session. Nothing here touches the
    // Keychain at launch: a saved key is written only when the user presses
    // Save to Keychain, and read back only when a suggestion needs it.
    @Published private(set) var apiKey: String?
    @Published private(set) var keyRejected = false
    @Published private(set) var savedKeyExists =
        UserDefaults.standard.string(forKey: "keychain.lastFour") != nil
    @Published private(set) var savedKeySuffix: String? =
        UserDefaults.standard.string(forKey: "keychain.lastFour")
    @Published var keychainNotice: String?

    private static let keychainSuffixKey = "keychain.lastFour"

    var hasSessionAPIKey: Bool { apiKey != nil }
    var hasSavedAPIKey: Bool { savedKeyExists }
    var hasAPIKey: Bool { hasSessionAPIKey || hasSavedAPIKey }

    var keySuffix: String? {
        if let key = apiKey, key.count >= 4 { return String(key.suffix(4)) }
        return savedKeySuffix
    }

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
    @Published var showSettings = false {
        didSet { if showSettings { refreshSavedKeyStatus() } }
    }
    @Published var showShortcuts = false
    @Published var showDecisionsGuide = false
    @Published var confirmScan = false
    @Published var showReview = false
    @Published var showWhy = false
    @Published var focusedIndex = 0
    @Published var zoomed = false
    @Published var gridFocused = false
    @Published var apiKeyInput = ""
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

    var needsPhotoPermission: Bool { authStatus == .notDetermined }
    var isPhotoPermissionDenied: Bool { authStatus == .denied || authStatus == .restricted }

    func requestAccess() async {
        guard !isRequestingPhotoAccess else { return }
        isRequestingPhotoAccess = true
        defer { isRequestingPhotoAccess = false }
        authStatus = await PhotoLibraryService.requestAuthorization()
    }

    func dismissOnboarding() {
        onboardingDismissed = true
    }

    func refreshAuthStatus() {
        authStatus = PhotoLibraryService.currentAuthorization()
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") {
            NSWorkspace.shared.open(url)
        }
    }

    func saveAPIKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        applySessionKey(trimmed)
        keychainNotice = "Key active for this session. Closing Whittle clears it."
    }

    /// Explicit opt-in: the only path that writes the key to the Keychain.
    /// macOS may show its access prompt when this runs.
    func saveAPIKeyToKeychain(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        applySessionKey(trimmed)
        do {
            try KeychainStore.save(trimmed)
            setSavedKey(exists: true, suffix: String(trimmed.suffix(4)))
            keychainNotice = nil
        } catch {
            keychainNotice = Self.keychainMessage(for: error)
        }
    }

    func removeSavedKey() {
        do {
            try KeychainStore.delete()
            setSavedKey(exists: false, suffix: nil)
            keychainNotice = nil
        } catch {
            keychainNotice = Self.keychainMessage(for: error)
        }
    }

    /// Attribute-only check that never prompts; called when AI settings opens.
    func refreshSavedKeyStatus() {
        let exists = KeychainStore.exists
        if exists != savedKeyExists {
            setSavedKey(exists: exists, suffix: exists ? savedKeySuffix : nil)
        }
    }

    private func applySessionKey(_ key: String) {
        cancelJudge()
        apiKey = key
        keyRejected = false
    }

    private func setSavedKey(exists: Bool, suffix: String?) {
        savedKeyExists = exists
        savedKeySuffix = exists ? suffix : nil
        if let suffix, exists {
            UserDefaults.standard.set(suffix, forKey: Self.keychainSuffixKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.keychainSuffixKey)
        }
    }

    nonisolated static func keychainMessage(for error: Error) -> String {
        if let failure = error as? KeychainStore.Failure, let text = failure.errorDescription {
            return text
        }
        if let decision = error as? DecisionError {
            return judgeFailureMessage(for: decision)
        }
        return "Whittle couldn't reach the macOS Keychain. Your key still works for this session; paste it again next time or try saving once more."
    }

    func removeAPIKey() {
        cancelJudge()
        apiKey = nil
        keyRejected = false
        keychainNotice = nil
    }

    func requestScan() {
        guard !isScanning, !isDeleting else { return }
        if needsPhotoPermission || isPhotoPermissionDenied {
            Task { await requestAccess() }
            return
        }
        if decisions.values.contains(where: { $0 != .undecided }) {
            confirmScan = true
        } else {
            startScan()
        }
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
        showWhy = false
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
        // Suggestions re-read the group's photos from the library, so they need access.
        if needsPhotoPermission || isPhotoPermissionDenied {
            judgeStates[cluster.id] = .failed(
                "Photos access is off. Turn it on in System Settings › Privacy & Security › Photos, then try Suggest again.")
            return
        }
        guard canSuggest else { return }
        cancelJudge()
        guard (2...DecisionRubric.maxPhotos).contains(cluster.items.count) else {
            judgeStates[cluster.id] = .failed(Self.judgeFailureMessage(for: DecisionError.invalidGroup))
            return
        }
        let token = judgeToken
        judgingClusterID = cluster.id
        showWhy = false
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
                let key: String
                if let sessionKey = apiKey {
                    key = sessionKey
                } else if savedKeyExists {
                    judgeStates[cluster.id] = .loading(
                        stage: "Reading your saved key from the Keychain…", startedAt: started)
                    guard let loaded = try await KeychainStore.loadAsync(), !loaded.isEmpty else {
                        throw DecisionError.missingKey
                    }
                    guard judgeToken == token else { return }
                    apiKey = loaded
                    keyRejected = false
                    key = loaded
                } else {
                    throw DecisionError.missingKey
                }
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
                    stage: "Sending \(jpegs.count) photo copies to Google…", startedAt: started)
                let verdict = try await DecisionsClient.judge(jpegs: jpegs, apiKey: key)
                try Task.checkCancellation()
                guard judgeToken == token else { return }
                verdicts[cluster.id] = verdict
                judgeStates[cluster.id] = .done
            } catch {
                guard judgeToken == token, !Task.isCancelled else { return }
                if error is KeychainStore.Failure {
                    judgeStates[cluster.id] = .failed(Self.keychainMessage(for: error))
                    return
                }
                if let decision = error as? DecisionError, case .http(let status) = decision,
                   status == 401 || status == 403 {
                    keyRejected = true
                }
                judgeStates[cluster.id] = .failed(Self.judgeFailureMessage(for: error))
            }
        }
    }

    /// Plain-language failure copy: names the component that failed and the next step.
    nonisolated static func judgeFailureMessage(for error: Error) -> String {
        if let decision = error as? DecisionError {
            switch decision {
            case .invalidGroup:
                return "Gemini suggestions work on groups of 2–40 photos. Choose these manually."
            case .requestTooLarge:
                return "This group is too large to send to Google. Review it manually."
            case .missingKey:
                return "No API key yet. Add one in AI settings, or choose manually."
            case .invalidResponse:
                return "Google's reply was incomplete, so no suggestion was applied. Try Suggest again or choose manually."
            case .blocked:
                return "Google's safety filter blocked this group. Choose manually."
            case .http(let status):
                switch status {
                case 401, 403:
                    return "Google rejected the API key. Check it in AI settings, then try Suggest again."
                case 429:
                    return "Google's rate limit was reached. Wait a minute, then try Suggest again."
                case 500...599:
                    return "Google's service is having trouble (HTTP \(status)). Try Suggest again in a minute, or choose manually."
                default:
                    return "Google couldn't process this group (HTTP \(status)). Try again, or choose manually."
                }
            }
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return "No internet connection. Reconnect, then try Suggest again."
            case .timedOut:
                return "Google didn't respond in time. Try Suggest again, or choose manually."
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return "Couldn't reach Google. Check your connection, then try Suggest again."
            default:
                return "Couldn't reach Google. Check your connection, then try Suggest again."
            }
        }
        if error is CocoaError {
            return "Couldn't read one of these photos from your library. Check that Photos access is on, then try again."
        }
        return "Suggestion failed. Try Suggest again, or choose manually."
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
