import Foundation

enum MediaKind: String, Codable {
    case video
    case image
    case audio
    case unknown
    case precomposition
    case shape
    case text
    case null
    case adjustment
    case group
    case camera
}

struct MediaAsset: Codable, Identifiable, Equatable {
    var id: UUID
    var originalName: String
    var relativePath: String
    var kind: MediaKind
    var importedAt: Date
    var labelColor: String
    var compositionID: UUID?
    var shape: TimelineShape?
    var textContent: String?
    var previewProxyPath: String?

    init(id: UUID = UUID(), originalName: String, relativePath: String, kind: MediaKind, labelColor: String = "Green", compositionID: UUID? = nil, shape: TimelineShape? = nil, textContent: String? = nil, previewProxyPath: String? = nil, importedAt: Date = Date()) {
        self.id = id
        self.originalName = originalName
        self.relativePath = relativePath
        self.kind = kind
        self.importedAt = importedAt
        self.labelColor = labelColor
        self.compositionID = compositionID
        self.shape = shape
        self.textContent = textContent
        self.previewProxyPath = previewProxyPath
    }


}
