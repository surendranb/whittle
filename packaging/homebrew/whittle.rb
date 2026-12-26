# Homebrew cask template.
# Replace OWNER with the GitHub account/org and fill in version + sha256 from
# dist/Whittle-<version>.sha256 after running scripts/release.sh.
# Publish in a tap (e.g. OWNER/homebrew-whittle) or submit to homebrew/cask.
cask "whittle" do
  version "0.2.0"
  sha256 "c519a96bd4320f28d62e56aecb53890748c7c4ad1fa05e47abf81efebb0a181d"

  url "https://github.com/surendranb/whittle/releases/download/v#{version}/Whittle-#{version}.zip"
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
