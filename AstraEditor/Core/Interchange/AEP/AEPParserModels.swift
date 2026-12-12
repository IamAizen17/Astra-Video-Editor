import Foundation

struct AEPParserLimits {
    var maximumFileSize = 256 * 1024 * 1024
    var maximumChunkCount = 500_000
    var maximumDepth = 64
    var maximumStringLength = 1_048_576
    var maximumDecodedNodes = 250_000
}

enum AEPChunkStatus: String, Codable {
    case valid
    case truncated
    case malformedContainer
    case opaque
}

struct AEPChunk: Identifiable, Codable {
    var id: Int { index }
    let index: Int
    let identifier: String
    let headerOffset: Int
    let payloadOffset: Int
    let declaredLength: Int
    let actualLength: Int
    let paddingLength: Int
    let parentIndex: Int?
    let depth: Int
    let order: Int
    let listType: String?
    let path: String
    var status: AEPChunkStatus
    var diagnostics: [String]
    var children: [Int]

    var isContainer: Bool { identifier == "LIST" || identifier == "RIFX" }
}

struct AEPContainer {
    let data: Data
    let form: String
    let declaredSize: UInt32
    let logicalEnd: Int
    let chunks: [AEPChunk]
    let trailingRange: Range<Int>
    let diagnostics: [String]

    func payload(of chunk: AEPChunk) -> Data {
        let lower = max(0, min(chunk.payloadOffset, data.count))
        let upper = max(lower, min(lower + chunk.actualLength, data.count))
        return data.subdata(in: lower..<upper)
    }

    func payload(of chunkIndex: Int) -> Data? {
        guard chunks.indices.contains(chunkIndex) else { return nil }
        return payload(of: chunks[chunkIndex])
    }

    func children(of chunk: AEPChunk) -> [AEPChunk] {
        chunk.children.compactMap { chunks.indices.contains($0) ? chunks[$0] : nil }
    }
}

struct AEPTimeValue: Codable, Equatable {
    let numerator: Int32
    let denominator: UInt32

    var seconds: Double? {
        guard denominator > 0 else { return nil }
        return Double(numerator) / Double(denominator)
    }
}

struct AEPCompositionInfo: Codable {
    let width: Int?
    let height: Int?
    let ticksPerFrame: UInt32?
    let ticksPerSecond: UInt32?
    let frameRate: Double?
    let fixedFrameRate: Double?
    let durationTicks: Int32?
    let durationScale: UInt32?
    let durationSeconds: Double?
}

struct AEPKeyframe: Codable {
    let index: Int
    let timeTicks: Int32?
    let timeFrames: Double?
    let interpolationIn: String
    let interpolationOut: String
    let flag6: UInt8?
    let flag7: UInt8?
    let layout: String
    let layoutStatus: String
    let values: [Double]
    let inSpeed: [Double]
    let inInfluence: [Double]
    let outSpeed: [Double]
    let outInfluence: [Double]
    let spatialSlot0: Double?
    let spatialDistanceToNext: Double?
    let inTangent: [Double]
    let outTangent: [Double]
    let influenceValuesValid: Bool?
    let rawData: Data
    let numericValuesValid: Bool
}

struct AEPPropertyNode: Codable, Identifiable {
    let id: Int
    let kind: String
    let matchName: String?
    let displayName: String?
    let displayNameLengthValid: Bool?
    let staticValueBytes: Data?
    let staticValueNumbers: [Double]?
    let staticValueUInt32Words: [UInt32]?
    let keyframes: [AEPKeyframe]
    let children: [AEPPropertyNode]
    let unknownChunkIndices: [Int]
}

struct AEPFlagInterpretation: Codable, Identifiable {
    let id: UInt32
    let name: String
    let description: String
    let confidence: String
}

struct AEPLayerInfo: Codable, Identifiable {
    let id: Int
    let name: String?
    let layerTypeCode: UInt32?
    let layerType: String
    let sourceItemID: UInt32?
    let parentLayerID: UInt32?
    let flags: UInt32?
    let qualityCode: UInt16?
    let blendModeCode: UInt32?
    let adjustmentLayer: Bool?
    let flagInterpretations: [AEPFlagInterpretation]
    let unmappedFlagBits: UInt32?
    let unresolvedWords: [String: UInt32]
    let layerASCII64: String?
    let labelColorIndex: UInt16?
    let startTime: AEPTimeValue?
    let inPointRelative: AEPTimeValue?
    let outPointRelative: AEPTimeValue?
    let inPointSeconds: Double?
    let outPointSeconds: Double?
    let properties: [AEPPropertyNode]
    let rawLayerData: Data?
}

struct AEPFootageInfo: Codable {
    let width: Int?
    let height: Int?
    let sourceSpecBytes: Data
}

struct AEPMarkerNameRecord: Codable, Identifiable {
    let id: Int
    let comment: String?
    let textSlots: [String?]
    let headerBytes: Data?
}

struct AEPProjectItem: Codable, Identifiable {
    let id: UInt32?
    let name: String?
    let typeCode: UInt16?
    let type: String
    let legacyID: UInt32?
    let itemIDsMatch: Bool?
    let composition: AEPCompositionInfo?
    let footage: AEPFootageInfo?
    let layers: [AEPLayerInfo]
    let sourceChunkIndex: Int
}

struct AEPEffectParameterDefinition: Codable, Identifiable {
    let id: Int
    let matchName: String?
    let parameterTypeCode: UInt32?
    let parameterTypeName: String
    let name: String?
    let valueWord48: UInt32?
    let valueDouble56: Double?
    let floatValues104To120: [Double?]
    let rawData: Data
}

struct AEPEffectDefinition: Codable, Identifiable {
    let id: Int
    let declaredParameterCount: UInt32?
    let parameterCountMatches: Bool?
    let parameters: [AEPEffectParameterDefinition]
    let unknownChunkIndices: [Int]
}

struct AEPProjectSnapshot: Encodable {
    let originalData: Data
    let form: String
    let fileSize: Int
    let declaredContainerSize: UInt32
    let trailingDataLength: Int
    let chunkCount: Int
    let listCount: Int
    let items: [AEPProjectItem]
    let effectDefinitions: [AEPEffectDefinition]
    let textDocuments: [AEPTextDocumentSummary]
    let markerNameRecords: [AEPMarkerNameRecord]
    let effectDefinitionCount: Int
    let effectInstanceGroupCount: Int
    let markerRecordCount: Int
    let diagnostics: [String]
    let chunks: [AEPChunk]

    func originalPayload(for chunkIndex: Int) -> Data? {
        guard chunks.indices.contains(chunkIndex) else { return nil }
        let chunk = chunks[chunkIndex]
        let lower = max(0, min(chunk.payloadOffset, originalData.count))
        let upper = max(lower, min(lower + chunk.actualLength, originalData.count))
        return originalData.subdata(in: lower..<upper)
    }

    private enum CodingKeys: String, CodingKey {
        case form, fileSize, declaredContainerSize, trailingDataLength, chunkCount, listCount
        case items, effectDefinitions, textDocuments, markerNameRecords, effectDefinitionCount, effectInstanceGroupCount, markerRecordCount, diagnostics, chunks
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(form, forKey: .form)
        try values.encode(fileSize, forKey: .fileSize)
        try values.encode(declaredContainerSize, forKey: .declaredContainerSize)
        try values.encode(trailingDataLength, forKey: .trailingDataLength)
        try values.encode(chunkCount, forKey: .chunkCount)
        try values.encode(listCount, forKey: .listCount)
        try values.encode(items, forKey: .items)
        try values.encode(effectDefinitions, forKey: .effectDefinitions)
        try values.encode(textDocuments, forKey: .textDocuments)
        try values.encode(markerNameRecords, forKey: .markerNameRecords)
        try values.encode(effectDefinitionCount, forKey: .effectDefinitionCount)
        try values.encode(effectInstanceGroupCount, forKey: .effectInstanceGroupCount)
        try values.encode(markerRecordCount, forKey: .markerRecordCount)
        try values.encode(diagnostics, forKey: .diagnostics)
        try values.encode(chunks, forKey: .chunks)
    }

    var textDocumentCount: Int { textDocuments.count }
    var compositionCount: Int { items.filter { $0.type == "composition" }.count }
    var footageCount: Int { items.filter { $0.type == "footage" }.count }
    var folderCount: Int { items.filter { $0.type == "folder" }.count }
    var layerCount: Int { items.reduce(0) { $0 + $1.layers.count } }
    var propertyCount: Int {
        func count(_ nodes: [AEPPropertyNode]) -> Int {
            nodes.reduce(0) { $0 + 1 + count($1.children) }
        }
        return items.reduce(0) { total, item in
            total + item.layers.reduce(0) { $0 + count($1.properties) }
        }
    }
}
