import SwiftUI

/// One calm first-run screen: value first, Photos access requested in context,
/// and a way to skip. Never a multi-step wizard.
struct FirstRunView: View {
    @EnvironmentObject var model: AppModel

    private let points: [(icon: String, title: String, detail: String)] = [
        ("rectangle.stack", "Similar shots, grouped on this Mac",
         "Whittle compares your photos locally and gathers near-duplicates so you can keep the best one."),
        ("lock.open", "No account or API key needed",
         "Scanning and manual review work with zero setup. Cloud suggestions are an optional extra."),
        ("sparkles", "You decide before anything is sent",
         "Only when you click Suggest are photo copies sent to Google. Nothing leaves this Mac otherwise."),
        ("hand.raised", "Nothing is deleted without you",
         "Every deletion needs your click and macOS confirmation. Deleted photos stay in Recently Deleted for 30 days.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.l) {
                VStack(alignment: .leading, spacing: Layout.s) {
                    Label("Whittle", systemImage: "photo.stack")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("Keep your best shots, let go of the rest")
                        .font(.largeTitle.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Clean up bursts of similar photos in minutes — quickly and only with your say-so.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: Layout.m) {
                    ForEach(points, id: \.title) { point in
                        HStack(alignment: .firstTextBaseline, spacing: Layout.m) {
                            Image(systemName: point.icon)
                                .font(.title3)
                                .foregroundStyle(Layout.accent)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(point.title).font(.headline)
                                Text(point.detail)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: Layout.s) {
                    Text("Connect your photo library").font(.headline)
                    Text("Whittle needs access to Photos to compare similar shots. Your photos stay on this Mac unless you choose cloud suggestions.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: Layout.m) {
                        Button {
                            Task { await model.requestAccess() }
                        } label: {
                            if model.isRequestingPhotoAccess {
                                HStack(spacing: Layout.s) {
                                    ProgressView().controlSize(.small)
                                    Text("Waiting for macOS…")
                                }
                            } else {
                                Label("Allow Photos Access", systemImage: "lock.open")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(model.isRequestingPhotoAccess)

                        Button("Not now") { model.dismissOnboarding() }
                            .controlSize(.large)
                            .disabled(model.isRequestingPhotoAccess)
                    }
                    Text("macOS will show a system prompt. You can change this anytime in System Settings › Privacy & Security › Photos.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Layout.xl)
            .padding(.top, 88)
            .padding(.bottom, Layout.xl)
            .frame(maxWidth: 620, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shown after the first-run screen is skipped and Photos access is still undecided.
struct PhotoAccessPromptView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: Layout.m) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Scan needs Photos access")
                .font(.title2.bold())
            Text("Whittle compares similar shots on this Mac. Grant access when you're ready to find your first group.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 420)
            Button {
                Task { await model.requestAccess() }
            } label: {
                if model.isRequestingPhotoAccess {
                    HStack(spacing: Layout.s) {
                        ProgressView().controlSize(.small)
                        Text("Waiting for macOS…")
                    }
                } else {
                    Label("Allow Photos Access", systemImage: "lock.open")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isRequestingPhotoAccess)
            Text("You can change this later in System Settings › Privacy & Security › Photos.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(Layout.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shown when Photos access was explicitly denied or restricted.
struct PhotoAccessDeniedView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: Layout.m) {
            Image(systemName: "lock.fill")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Photos access is off")
                .font(.title2.bold())
            Text("Whittle needs access to your photo library to scan for similar shots. Turn it on in System Settings, then check again.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 440)
            VStack(alignment: .leading, spacing: Layout.xs) {
                Text("1. Open Privacy & Security › Photos.")
                Text("2. Turn on Whittle.")
                Text("3. Come back here and click Check Again.")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(Layout.m)
            .background(Layout.secondaryFill, in: RoundedRectangle(cornerRadius: 8))
            HStack(spacing: Layout.m) {
                Button("Open Privacy Settings") { model.openPrivacySettings() }
                    .buttonStyle(.borderedProminent)
                Button("Check Again") { model.refreshAuthStatus() }
            }
        }
        .padding(Layout.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
