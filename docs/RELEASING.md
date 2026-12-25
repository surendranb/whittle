# Releasing Whittle

## Versioning

- `VERSION` is the single source of truth for the marketing version and follows
  [Semantic Versioning](https://semver.org/): `MAJOR.MINOR.PATCH`.
  - PATCH: bug fixes, no behavior change to selection logic.
  - MINOR: new features, compatible with existing decisions.
  - MAJOR: incompatible changes (e.g. preferences, Keychain service, or
    project file format).
- The bundle build number (`CFBundleVersion`) is the git commit count, unless
  `BUILD_NUMBER` is set. It must always increase.
- Pre-releases use `-beta.N` / `-rc.N` in the tag and cask only; keep the
  `VERSION` file plain `x.y.z` while developing.
- Record every user-visible change in [CHANGELOG.md](../CHANGELOG.md) under
  `Unreleased`, then rename that heading to the version on release.

## Supported platforms

- macOS 14 Sonoma or later, arm64 (Apple Silicon) and x86_64 (Intel).
- Universal binary produced by `./build.sh` (`ARCHS=arm64,x86_64` default).
- No runtime dependencies, no bundled models.

## Local build (ad-hoc)

```bash
./test.sh
./build.sh            # .build/Whittle.app, universal, ad-hoc signed
```

Ad-hoc signed builds are for development only: Gatekeeper will warn on another
Mac. Release artifacts must be Developer ID signed and notarized.

## One-time prerequisites (maintainer accounts)

1. Apple Developer Program membership with a **Developer ID Application**
   certificate in the login keychain (Xcode → Settings → Accounts → Manage
   Certificates, or `security find-identity -v -p codesigning`).
2. A notarization credential stored once:

   ```bash
   xcrun notarytool store-credentials whittle-notary \
     --apple-id "you@example.com" --team-id "TEAMID" \
     --password "app-specific-password"
   ```

3. A public GitHub repository. Update the `surendranb/whittle` links in
   `README.md`, `whittle-worker/public/*.html` and `whittle-worker/src/` if the
   organization or name differs.

## Cut a release

```bash
# 1. Update VERSION and CHANGELOG.md, commit, and ensure CI is green.
# 2. Build, sign, notarize, staple, zip and hash:
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARYTOOL_PROFILE="whittle-notary" \
  ./scripts/release.sh
# 3. Verify the artifact:
shasum -a 256 -c dist/Whittle-<version>.sha256
spctl --assess --type execute --verbose=2 .build/Whittle.app
# 4. Tag and push:
git tag -s v<version> -m "Whittle <version>"
git push origin main --tags
# 5. Create a GitHub release, upload dist/Whittle-<version>.zip and its
#    .sha256, and paste the CHANGELOG section into the description.
# 6. Update the Homebrew cask (packaging/homebrew/whittle.rb) with the new
#    version and sha256 and open a PR to the tap (or publish the tap repo).
```

`scripts/release.sh` refuses to run without a Developer ID identity and
notarization credentials, and never pushes or tags on its own.

## Environment variables

| Variable | Purpose |
| --- | --- |
| `CODESIGN_IDENTITY` | `Developer ID Application: …` signing identity (default `-`, ad-hoc, in `build.sh`) |
| `NOTARYTOOL_PROFILE` | keychain profile from `notarytool store-credentials` |
| `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_SPECIFIC_PASSWORD` | alternative to the profile |
| `VERSION`, `BUILD_NUMBER` | override values read from git / `VERSION` |
| `ARCHS` | architectures for `build.sh` (default `arm64,x86_64`) |
| `DIST_DIR` | output folder for `release.sh` (default `dist/`) |

## Website and worker

`whittle-worker/` is a static site plus a tiny Worker that adds security
headers. It has no secrets or storage. Deploy with:

```bash
cd whittle-worker
npx wrangler deploy
```

If the custom domain changes, update `routes` in `wrangler.toml`.

## App Sandbox status

0.1.x ships outside the Mac App Store with hardened runtime and **no sandbox**
entitlement: it uses PhotoKit and the Keychain, both already gated by macOS TCC,
and has no helper tools or broad filesystem access. A future release can enable
`com.apple.security.app-sandbox` plus
`com.apple.security.personal-information.photos-library`; test photo deletion
and the Keychain migration before switching.
