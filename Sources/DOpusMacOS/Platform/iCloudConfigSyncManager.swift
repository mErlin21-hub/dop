import Foundation
import Combine
import OSLog

final class iCloudConfigSyncManager {
    private let logger = Logger(subsystem: "com.dopus.app", category: "iCloudSync")
    private let fileManager = FileManager.default
    
    nonisolated static let shared = iCloudConfigSyncManager()
    
    nonisolated private init() {
        // Set up observers for cloud changes
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] _ in
            self?.handleCloudChanges()
        }
    }
    
    func syncPreference(_ key: String, value: Any?) throws {
        guard fileManager.ubiquityIdentityToken != nil else {
            logger.warning("iCloud not available: ubiquityIdentityToken is nil")
            return
        }
        
        let keyValueStore = NSUbiquitousKeyValueStore.default
        if let value = value {
            keyValueStore.set(value, forKey: key)
        } else {
            keyValueStore.removeObject(forKey: key)
        }
        keyValueStore.synchronize()
        logger.info("Preference '\(key)' synced to iCloud")
    }
    
    func getPreference(_ key: String) -> Any? {
        guard fileManager.ubiquityIdentityToken != nil else {
            logger.warning("iCloud not available")
            return nil
        }
        
        let keyValueStore = NSUbiquitousKeyValueStore.default
        let value = keyValueStore.object(forKey: key)
        return value
    }
    
    private func handleCloudChanges() {
        let keyValueStore = NSUbiquitousKeyValueStore.default
        let changes = keyValueStore.dictionaryRepresentation
        logger.info("Cloud configuration changed: \(changes.keys.joined(separator: ", "))")
        
        // Notify app to reload configuration
        NotificationCenter.default.post(name: NSNotification.Name("DOpusiCloudConfigChanged"), object: nil)
    }
    
    func isCloudAvailable() -> Bool {
        return fileManager.ubiquityIdentityToken != nil
    }
}

// MARK: - Notification Extensions

extension NSNotification.Name {
    static let iCloudConfigChanged = NSNotification.Name("DOpusiCloudConfigChanged")
    static let iCloudAvailabilityChanged = NSNotification.Name("DOpusiCloudAvailabilityChanged")
}

