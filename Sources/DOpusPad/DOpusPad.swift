import Foundation

#if canImport(UIKit)
import SwiftUI
import DOpusCore

@main
struct DOpusPadApp: App {
    var body: some Scene {
        WindowGroup {
            PadRootView()
        }
    }
}
#else
// DOpusPad is an iOS/tvOS target. This stub satisfies the linker on macOS.
@main
struct DOpusPadApp {
    static func main() {}
}
#endif
