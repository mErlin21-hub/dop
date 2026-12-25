# DOpus macOS Distribution Guide

The selected Phase 5A release channel is direct distribution signed with a
Developer ID certificate and notarized by Apple. This preserves DOpus features
that launch local tools, including Git, shell commands, archives, and AppleScript.

Mac App Store distribution remains a possible separate build, but requires an
App Sandbox design for those features before submission.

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
make dmg
make sign SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
```

This compiles a Release binary, builds `DOpus.app`, compiles the string catalog,
enables hardened runtime, signs with a secure timestamp, and verifies the signature.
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
  
  url "https://github.com/rvandlik21/dop/releases/download/v#{version}/DOpus.dmg"
  name "DOpus"
  desc "Powerful dual-pane file manager for macOS"
  homepage "https://github.com/rvandlik21/dop"
  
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
xcrun notarytool info <request-uuid> --keychain-profile "Developer-ID"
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
