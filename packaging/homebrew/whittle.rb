# Homebrew cask template.
# Replace OWNER with the GitHub account/org and fill in version + sha256 from
# dist/Whittle-<version>.sha256 after running scripts/release.sh.
# Publish in a tap (e.g. OWNER/homebrew-whittle) or submit to homebrew/cask.
cask "whittle" do
  version "0.1.0"
  sha256 "REPLACE_WITH_SHA256_OF_RELEASE_ZIP"

  url "https://github.com/OWNER/whittle/releases/download/v#{version}/Whittle-#{version}.zip"
  name "Whittle"
  desc "Find visually similar photos and keep the best few"
  homepage "https://whittle.builditwithai.xyz"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :sonoma"

  app "Whittle.app"

  zap trash: [
    "~/Library/Preferences/com.surendran.whittle.plist",
    "~/Library/Application Support/Whittle",
  ]
end
