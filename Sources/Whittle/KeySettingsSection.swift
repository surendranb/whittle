import SwiftUI

/// Session-only API key section for AI settings. The key never touches the
/// system Keychain in this pass, so no macOS authentication prompt can appear.
struct APIKeySection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.s) {
            HStack(spacing: 6) {
                if model.hasAPIKey {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                    Text("API key active for this session").fontWeight(.medium)
                    if let suffix = model.keySuffix {
                        Text("· ends in \(suffix)").foregroundStyle(.secondary)
                    }
                } else {
                    Image(systemName: "key.slash").foregroundStyle(.secondary)
                    Text("No API key yet").foregroundStyle(.secondary)
                }
            }

            Label("Your key is kept only for this session and is not saved to this Mac.",
                  systemImage: "info.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("Saved Keychain storage is coming later. Closing Whittle clears the key for now.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if model.keyRejected {
                Label("Google rejected this key. Check that it's a valid AI Studio API key, then save it again.",
                      systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SecureField(model.hasAPIKey ? "Paste a replacement key…" : "Paste API key…", text: $model.apiKeyInput)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button(model.hasAPIKey ? "Replace key" : "Save key") {
                    model.saveAPIKey(model.apiKeyInput)
                    model.apiKeyInput = ""
                }
                .disabled(model.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if model.hasAPIKey {
                    Button("Remove key", role: .destructive) { model.removeAPIKey() }
                }
                Spacer()
                Link("Get an API key", destination: URL(string: "https://aistudio.google.com/api-keys")!)
            }
        }
    }
}
