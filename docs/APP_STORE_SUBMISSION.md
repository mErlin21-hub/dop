# DOpus macOS — App Store Submission Guide

## Code Signing & Notarization

### Prerequisites
- Apple Developer Account (free or paid)
- Code signing certificate installed in Keychain
- Notarization credentials configured in Xcode

### Build Settings

**Signing & Capabilities:**
- Team ID: Enter your team ID
- Bundle Identifier: `com.rvandlik.dopus`
- Code Sign Identity: Apple Development or Distribution certificate
- Provisioning Profile: Automatic (Xcode managed)

**Entitlements:**
- File: `Sources/DOpusMacOS/DOpus.entitlements`
- Includes: iCloud sync, file access, network, process execution

### Hardened Runtime

The app uses hardened runtime with these settings:
- **Runtime Protections**: Enabled
- **Code Signing**: Required
- **Library Validation**: Enabled (except for system libraries)
- **Unsigned Executable Memory**: Disabled
- **Debugging**: Disabled in distribution builds

### Notarization Process

#### 1. Build for Distribution
```bash
xcodebuild -scheme DOpus \
  -configuration Release \
  -derivedDataPath build \
  -arch arm64 \
  CODE_SIGN_IDENTITY="Developer ID Application: Your Name" \
  PROVISIONING_PROFILE_SPECIFIER="Developer ID" \
  build
```

#### 2. Create Notarization Package
```bash
xcodebuild -exportArchive \
  -archivePath build/DOpus.xcarchive \
  -exportPath build/notarize \
  -exportOptionsPlist ExportOptions.plist
```

#### 3. Submit for Notarization
```bash
xcrun notarytool submit build/notarize/DOpus.app/Contents/MacOS/DOpus \
  --keychain-profile "Developer-ID" \
  --wait
```

#### 4. Staple Notarization
```bash
xcrun stapler staple /Applications/DOpus.app
```

### ExportOptions.plist Template

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>stripSwiftSymbols</key>
    <true/>
    <key>teamID</key>
    <string>YOUR_TEAM_ID</string>
    <key>bundleId</key>
    <string>com.rvandlik.dopus</string>
</dict>
</plist>
```

## App Store Connect Submission

### Metadata

**App Name:** DOpus
**Subtitle:** Modern Dual-Pane File Manager
**Category:** Utilities
**Content Rating:** None (no adult content)
**Privacy Policy:** [Required link]

### Description

```
DOpus is a powerful dual-pane file manager for macOS, inspired by the legendary DOpus 4 from the Amiga era.

Features:
• Dual-pane navigation with synchronized scrolling
• Programmable button bar with command chaining
• Full Spotlight integration for system-wide search
• Git status indicators for developers
• Archive browsing and creation (.zip, .tar, .7z, etc.)
• Quick Look preview panel
• iCloud sync for settings across Macs
• Automation via Shortcuts, AppleScript, and JXA
• Accessibility: Full VoiceOver support
• Internationalization: English, French, German, Spanish

Built with Swift 6, SwiftUI, and Metal for maximum performance.
```

### Keywords
File manager, Dual pane, Commander, Productivity, macOS, Git, Archives, Utilities

### Screenshot Requirements

1. **Main Window**: Show dual-pane layout with file list
2. **Search**: Demonstrate search bar and results
3. **Archives**: Show archive browsing
4. **Customization**: Show button bar customization
5. **Settings**: Show preferences panels

### Review Notes

```
This is a dual-pane file manager similar to Norton Commander / Total Commander on Windows 
or Midnight Commander on Unix. It features modern Swift/SwiftUI implementation with Spotlight 
integration, Git status support, and iCloud synchronization.

Notable features:
- Metal-backed renderer for 10,000+ file directories
- Full accessibility with VoiceOver support
- Localized for EN, FR, DE, ES
- Sandboxed with restricted file access
- All external processes (git, shell) properly sandboxed

Testing: The app has been built with Swift 6 strict concurrency and verified to work with 
standard file operations, directory navigation, searching, and archive handling.
```

## Privacy Policy

**Example template:**

```markdown
# DOpus Privacy Policy

Effective: [Date]

## Data Collection

DOpus does not collect, store, or transmit any personal data. The app operates entirely 
on your local machine.

### Local Storage
- File browser history stored in UserDefaults
- Button bar customization saved locally
- Settings synced via iCloud (encrypted by Apple)

### iCloud
- Configuration and preferences optionally synced via iCloud
- No data sent to third parties
- Apple's privacy controls apply

### Git Integration
- Git status is queried via local `/usr/bin/git` command
- No data transmitted over network

### External Tools
- Archive operations use system tools (`tar`, `7z`)
- Shell commands run locally with your permissions

## Third-Party Services
- None

## Changes to This Policy
Updates will be posted here with a new effective date.
```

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
  version "0.5.0"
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

## Security & Privacy Checklist

- [ ] Entitlements reviewed and minimized
- [ ] File access restricted to user-selected directories
- [ ] Network access documented and necessary
- [ ] Process execution (git, shell) properly sandboxed
- [ ] No embedded third-party SDKs
- [ ] Privacy policy written and linked
- [ ] Code signing certificate obtained
- [ ] Notarization tested and working
- [ ] Hardened runtime enabled
- [ ] Library validation enabled
- [ ] Debugging features disabled in Release builds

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
