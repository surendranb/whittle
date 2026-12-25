import SwiftUI

/// API key section for AI settings. The key works for this session by default
/// and is written to the macOS Keychain only when the user presses Save to
/// Keychain; reading back a saved key happens only when Suggest needs it.
struct APIKeySection: View {
    @EnvironmentObject var model: AppModel

    private var inputIsEmpty: Bool {
        model.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var sessionSuffix: String? {
        guard let key = model.apiKey, key.count >= 4 else { return nil }
        return String(key.suffix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.s) {
            statusRow

            if model.hasSavedAPIKey && !model.hasSessionAPIKey {
                Label("Clicking Suggest reads your saved key from the Keychain. macOS may ask you to allow access.",
                      systemImage: "hand.raised")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.keyRejected {
                Label("Google rejected this key. Check that it's a valid AI Studio API key, then save it again.",
                      systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let notice = model.keychainNotice {
                Label(notice, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SecureField(model.hasAPIKey ? "Paste a replacement key…" : "Paste API key…", text: $model.apiKeyInput)
                .textFieldStyle(.roundedBorder)

            Label("Your key is stored in the macOS Keychain, encrypted on this Mac and never leaves it except when you click Suggest. macOS may ask you to allow access.",
                  systemImage: "lock.shield")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Layout.s) {
                Button(model.hasSavedAPIKey ? "Update saved key" : "Save to Keychain") {
                    model.saveAPIKeyToKeychain(model.apiKeyInput)
                    model.apiKeyInput = ""
                }
                .buttonStyle(.borderedProminent)
                .disabled(inputIsEmpty)

                Button("Use for this session only") {
                    model.saveAPIKey(model.apiKeyInput)
                    model.apiKeyInput = ""
                }
                .disabled(inputIsEmpty)
                Spacer()
            }

            HStack(spacing: Layout.s) {
                if model.hasSavedAPIKey {
                    Button("Remove saved key", role: .destructive) { model.removeSavedKey() }
                }
                if model.hasSessionAPIKey {
                    Button("Clear session key") { model.removeAPIKey() }
                }
                Spacer()
                Link("Get an API key", destination: URL(string: "https://aistudio.google.com/api-keys")!)
            }
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.hasSavedAPIKey {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                    Text("API key saved in Keychain").fontWeight(.medium)
                    if let suffix = model.savedKeySuffix {
                        Text("· ends in \(suffix)").foregroundStyle(.secondary)
                    }
                }
                if let sessionSuffix, sessionSuffix != model.savedKeySuffix {
                    Text("Also using a separate key for this session · ends in \(sessionSuffix)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else if model.hasSessionAPIKey {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                    Text("API key active for this session").fontWeight(.medium)
                    if let sessionSuffix {
                        Text("· ends in \(sessionSuffix)").foregroundStyle(.secondary)
                    }
                }
                Text("Closing Whittle clears this key unless you save it to the Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "key.slash").foregroundStyle(.secondary)
                    Text("No API key yet").foregroundStyle(.secondary)
                }
            }
        }
    }
}
