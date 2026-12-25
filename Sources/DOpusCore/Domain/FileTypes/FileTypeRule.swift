import Foundation
import UniformTypeIdentifiers

/// Defines how to match a file and what action to take
package struct FileTypeRule: Codable, Identifiable, Sendable {
    package let id: UUID
    package var name: String
    package var conditions: [MatchCondition]
    package var action: FileTypeAction
    package var priority: Int
    package var isEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, conditions, action, priority, isEnabled
    }

    package init(
        id: UUID = UUID(),
        name: String,
        conditions: [MatchCondition],
        action: FileTypeAction,
        priority: Int = 0,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.conditions = conditions
        self.action = action
        self.priority = priority
        self.isEnabled = isEnabled
    }
}

/// Conditions for matching a file
package enum MatchCondition: Codable, Hashable, Sendable {
    case contentType(String)  // UTType identifier
    case filenameGlob(String)  // e.g., "*.txt"
    case sizeRange(ClosedRange<Int64>)
    case dateRange(ClosedRange<Date>)
    case hasExtension(String)  // e.g., "txt", "pdf"

    enum CodingKeys: String, CodingKey {
        case contentType, filenameGlob, sizeRange, dateRange, hasExtension
    }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .contentType(let type):
            try container.encode(type, forKey: .contentType)
        case .filenameGlob(let glob):
            try container.encode(glob, forKey: .filenameGlob)
        case .sizeRange(let range):
            var rangeContainer = container.nestedContainer(keyedBy: RangeKeys.self, forKey: .sizeRange)
            try rangeContainer.encode(range.lowerBound, forKey: .lower)
            try rangeContainer.encode(range.upperBound, forKey: .upper)
        case .dateRange(let range):
            var rangeContainer = container.nestedContainer(keyedBy: RangeKeys.self, forKey: .dateRange)
            try rangeContainer.encode(range.lowerBound, forKey: .lower)
            try rangeContainer.encode(range.upperBound, forKey: .upper)
        case .hasExtension(let ext):
            try container.encode(ext, forKey: .hasExtension)
        }
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let type = try container.decodeIfPresent(String.self, forKey: .contentType) {
            self = .contentType(type)
        } else if let glob = try container.decodeIfPresent(String.self, forKey: .filenameGlob) {
            self = .filenameGlob(glob)
        } else if container.contains(.sizeRange) {
            let rangeContainer = try container.nestedContainer(keyedBy: RangeKeys.self, forKey: .sizeRange)
            let lower = try rangeContainer.decode(Int64.self, forKey: .lower)
            let upper = try rangeContainer.decode(Int64.self, forKey: .upper)
            guard lower <= upper else {
                throw DecodingError.dataCorruptedError(
                    forKey: .sizeRange,
                    in: container,
                    debugDescription: "sizeRange lower bound (\(lower)) exceeds upper bound (\(upper))"
                )
            }
            self = .sizeRange(lower...upper)
        } else if container.contains(.dateRange) {
            let rangeContainer = try container.nestedContainer(keyedBy: RangeKeys.self, forKey: .dateRange)
            let lower = try rangeContainer.decode(Date.self, forKey: .lower)
            let upper = try rangeContainer.decode(Date.self, forKey: .upper)
            guard lower <= upper else {
                throw DecodingError.dataCorruptedError(
                    forKey: .dateRange,
                    in: container,
                    debugDescription: "dateRange lower bound exceeds upper bound"
                )
            }
            self = .dateRange(lower...upper)
        } else if let ext = try container.decodeIfPresent(String.self, forKey: .hasExtension) {
            self = .hasExtension(ext)
        } else {
            throw DecodingError.dataCorruptedError(
                forKey: .contentType,
                in: container,
                debugDescription: "Unable to decode MatchCondition"
            )
        }
    }

    enum RangeKeys: String, CodingKey {
        case lower, upper
    }
}

/// Action to perform when a file matches
package enum FileTypeAction: Codable, Sendable {
    case openWith(bundleID: String)  // Open with specific app
    case runCommand(template: String)  // Run command template
    case quickLook  // Show Quick Look preview
    case archive  // Treat as archive

    enum CodingKeys: String, CodingKey {
        case openWith, runCommand, quickLook, archive
    }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .openWith(let bundleID):
            try container.encode(bundleID, forKey: .openWith)
        case .runCommand(let template):
            try container.encode(template, forKey: .runCommand)
        case .quickLook:
            try container.encodeNil(forKey: .quickLook)
        case .archive:
            try container.encodeNil(forKey: .archive)
        }
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let bundleID = try container.decodeIfPresent(String.self, forKey: .openWith) {
            self = .openWith(bundleID: bundleID)
        } else if let template = try container.decodeIfPresent(String.self, forKey: .runCommand) {
            self = .runCommand(template: template)
        } else if container.contains(.quickLook) {
            self = .quickLook
        } else if container.contains(.archive) {
            self = .archive
        } else {
            throw DecodingError.dataCorruptedError(
                forKey: .openWith,
                in: container,
                debugDescription: "Unable to decode FileTypeAction"
            )
        }
    }
}
