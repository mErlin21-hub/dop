import Foundation

/// Pure URL normalization and Bonjour endpoint helpers for network file shares.
package enum NetworkURLHelper {
    package static let supportedSchemes: Set<String> = [
        "smb", "cifs", "afp", "nfs", "ftp", "http", "https"
    ]

    /// Normalize a user-entered server address into a valid URL.
    /// Prepends `smb://` when no scheme is provided, validates supported schemes,
    /// and percent-encodes spaces if needed.
    package static func normalizeServerURL(_ input: String) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let withScheme = trimmed.contains("://") ? trimmed : "smb://\(trimmed)"

        let candidate: URL?
        if let direct = URL(string: withScheme) {
            candidate = direct
        } else if let encoded = withScheme.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.union(.urlPathAllowed).union(.urlHostAllowed).union(CharacterSet(charactersIn: ":/?#[]@!$&'()*+,;=-._~%"))) {
            candidate = URL(string: encoded)
        } else {
            candidate = nil
        }

        guard let url = candidate,
              let scheme = url.scheme?.lowercased(),
              supportedSchemes.contains(scheme),
              let host = url.host,
              !host.isEmpty else {
            return nil
        }

        return url
    }

    /// Build a mountable URL from a Bonjour service discovery result.
    package static func bonjourConnectURL(name: String, serviceType: String, domain: String) -> URL? {
        let cleanType = serviceType.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let cleanDomain = domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !name.isEmpty, !cleanType.isEmpty, !cleanDomain.isEmpty else { return nil }

        let scheme: String
        switch cleanType.lowercased() {
        case "_smb._tcp":       scheme = "smb"
        case "_afpovertcp._tcp": scheme = "afp"
        case "_webdav._tcp":    scheme = "http"
        case "_webdavs._tcp":   scheme = "https"
        default:                return nil
        }

        let hostSafe = CharacterSet.urlHostAllowed
            .subtracting(CharacterSet(charactersIn: "/:?#[]@!$&'()*+,;="))
        guard let encodedName = name.addingPercentEncoding(withAllowedCharacters: hostSafe) else {
            return nil
        }

        return URL(string: "\(scheme)://\(encodedName).\(cleanType).\(cleanDomain)")
    }

    /// Human-readable protocol badge for a Bonjour service type.
    package static func protocolLabel(for serviceType: String) -> String {
        let cleanType = serviceType.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        switch cleanType {
        case "_smb._tcp":       return "SMB"
        case "_afpovertcp._tcp": return "AFP"
        case "_webdav._tcp":    return "WebDAV"
        case "_webdavs._tcp":   return "HTTPS WebDAV"
        default:                return cleanType.uppercased()
        }
    }
}
