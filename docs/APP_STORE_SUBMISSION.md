# DOpus macOS Distribution Guide

The selected Phase 5A release channel is direct distribution signed with a
Developer ID certificate and notarized by Apple. This preserves DOpus features
that launch local tools, including Git, shell commands, archives, and AppleScript.

Mac App Store distribution remains a possible separate build, but requires an
App Sandbox design for those features before submission.

## App Sandbox Compatibility Matrix (Empirically Verified via `make sandbox-audit`)

Tested on macOS 27.3.1 using a separate bundle (`com.rvandlik.dopus.sandbox-audit`) signed with standard App Sandbox entitlements (`scripts/sandbox-audit.entitlements`: `app-sandbox`, `files.user-selected.read-write`, `files.bookmarks.app-scope`, `network.client` — zero temporary exceptions):

| Capability | Result | MAS Requirement / Note |
|---|---|---|
| Signed launch with `com.apple.security.app-sandbox` | Allowed | Launches cleanly (CPU 1.0%, RSS 141 MB) |
| IPC socket inside container (`Data/tmp/s.sock`) | Allowed | External unsandboxed CLI can connect; keep path < 104 bytes (`sun_path`) |
| Live copy inside container (`OperationsQueue`) | Allowed | Works normally |
| Binding IPC socket outside container (`/tmp/...`) | Blocked by Sandbox | Move IPC socket to container `Data/tmp/` or an App Group container |
| Unselected file/folder access (`/tmp/...`) | Blocked by Sandbox | Requires `NSOpenPanel` + persistent security-scoped bookmarks (like `DOpusPad`) |
| Direct iCloud Drive `dopus-settings.json` read | Blocked by Sandbox | Switch MAS build to `NSUbiquitousKeyValueStore` or an official ubiquity container |
| Standalone `Contents/Helpers/dopus` CLI with `app-sandbox` | Blocked (`SIGTRAP` / exit 133) | `libsystem_secinit` traps standalone tools without `com.apple.security.inherit`; ship CLI separately (e.g. Homebrew) or use `inherit` only when launched by the host app |

### Mac App Store Engineering Roadmap (if targeting MAS later)
1. Persist folder grants on macOS via security-scoped bookmarks (reuse `DOpusPad`'s `BookmarkStore` pattern).
2. Switch `SettingsSyncService` on MAS builds to `NSUbiquitousKeyValueStore` / an iCloud ubiquity container.
3. Place `dopus.sock` inside an App Group container (or container `Data/tmp/`).
4. Keep pure-Swift archive handling (`ZIPFoundation`), and gate arbitrary shell execution / `/usr/bin/git` / `/usr/bin/tar` / `7z` behind a compile-time `DOPUS_MAS_BUILD` flag.
5. Distribute `dopus-cli` outside the MAS bundle (e.g. Homebrew / GitHub Releases) talking to the App Group socket.

## Code Signing & Notarization

### Prerequisites
- Apple Developer Account (free or paid)
- Code signing certificate installed in Keychain
- Notarization credentials configured in Xcode

### Credentials

Install a `Developer ID Application` certificate in Keychain and store
notarization credentials once:

```bash
xcrun notarytool store-credentials DOpus-notary
```

### Hardened Runtime

The app uses hardened runtime with these settings:
- **Runtime Protections**: Enabled
- **Code Signing**: Required
- **Library Validation**: Enabled (except for system libraries)
- **Unsigned Executable Memory**: Disabled
- **Debugging**: Disabled in distribution builds

### Notarization Process

#### 1. Build, Sign & Package DMG
```bash
make clean-distribution
make bundle
make sign SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
make dmg
```

This compiles a Release binary, builds `DOpus.app` (including `Contents/Helpers/dopus`), compiles the string catalog,
enables hardened runtime, signs the helper CLI and app bundle with a secure timestamp, verifies the signature, and packages `DOpus-0.9.5.dmg` *after* signing so the DMG contains the signed bundle.
The bundle is staged at `~/Library/Caches/DOpus/Distribution/DOpus.app` to keep
iCloud Drive metadata from invalidating its code signature.

#### 2. Notarize and Staple
```bash
make notarize \
  SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
  NOTARY_PROFILE="DOpus-notary"
```

The target submits a zip with `notarytool`, staples the accepted ticket to the
app, and validates the ticket.

## Distribution Metadata

### Metadata

**App Name:** DOpus
**Subtitle:** Modern Dual-Pane File Manager
**Category:** Utilities
**Content Rating:** None (no adult content)
**Privacy Policy:** [docs/PRIVACY.md](PRIVACY.md) (publish at a public URL before release)

### Description

```
DOpus is a powerful dual-pane file manager for macOS, inspired by the legendary DOpus 4 from the Amiga era.

Features:
• Dual-pane navigation with tabs and favorites
• Programmable button bar with command chaining
• Full Spotlight integration for system-wide search
• Git status indicators for developers
• Archive browsing and creation (.zip, .tar, .7z, etc.)
• Quick Look preview panel
• iCloud sync for settings across Macs
• Automation via Shortcuts, AppleScript, and JXA
• Accessibility: Full VoiceOver support
• Internationalization: English, French, German, Spanish

Built with Swift 6 and SwiftUI for native macOS performance.
```

### Keywords
File manager, Dual pane, Commander, Productivity, macOS, Git, Archives, Utilities

### Screenshot Requirements

1. **Main Window**: Show dual-pane layout with file list
2. **Search**: Demonstrate search bar and results
3. **Archives**: Show archive browsing
4. **Customization**: Show button bar customization
5. **Settings**: Show preferences panels

## Installation & Distribution

### Direct Distribution
Users can download from GitHub releases or your website.

### Mac App Store
1. Prepare app and metadata in App Store Connect
2. Submit binary via Xcode or Transporter
3. Wait for App Review (typically 24-48 hours)
4. Once approved, app is available on Mac App Store

### Homebrew Cask
Create a cask formula:

```ruby
cask "dopus" do
  version "0.9.5"
  sha256 "abc123..."
  
  url "https://github.com/mErlin21-hub/dop/releases/download/v#{version}/DOpus-#{version}.dmg"
  name "DOpus"
  desc "Powerful dual-pane file manager for macOS"
  homepage "https://github.com/mErlin21-hub/dop"
  
  app "DOpus.app"
  
  zap trash: [
    "~/Library/Preferences/com.rvandlik.dopus.plist",
    "~/Library/Application Support/DOpus"
  ]
end
```

## Developer ID Release Checklist

- [x] Distribution channel selected: Developer ID + notarization
- [x] Distribution build requests no sandbox or hardened-runtime exceptions
- [x] Release network listener disabled at compile time
- [ ] No embedded third-party SDKs
- [x] Privacy policy written and linked in the repository
- [ ] Privacy policy published at a public URL
- [ ] Code signing certificate obtained
- [ ] Notarization tested and working
- [x] Hardened runtime enabled by the signing target
- [x] Library validation left enabled
- [x] Debugging features disabled in Release builds
- [ ] Smoke-test git, shell, archive, and AppleScript actions in the notarized app

## Troubleshooting

### "Damaged or can't be opened" Error
```bash
# After notarization and stapling:
xattr -d com.apple.quarantine /Applications/DOpus.app
```

### Notarization Rejected
Check the notarization log:
```bash
xcrun notarytool info <request-uuid> --keychain-profile "DOpus-notary"
```

### Code Signing Issues
List your certificates:
```bash
security find-identity -v -p codesigning
```

## References

- [Apple Code Signing Documentation](https://developer.apple.com/documentation/security/code-signing-services)
- [Notarization Documentation](https://developer.apple.com/documentation/notaryapi)
- [App Sandbox](https://developer.apple.com/documentation/security/app-sandbox)
- [Hardened Runtime](https://developer.apple.com/documentation/security/hardened-runtime)
