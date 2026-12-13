import Foundation

struct AEPProjectDecoder {
    private static let itemTypes: [UInt16: String] = [1: "folder", 4: "composition", 7: "footage"]
    private static let layerTypes: [UInt32: String] = [0: "AV", 1: "Light (unverified)", 2: "Camera", 3: "Text", 4: "Shape"]
    private static let layerFlagDefinitions: [(UInt32, String, String, String)] = [
        (0x1, "videoSwitch", "Cleared on some hidden-like layers.", "hypothesis"),
        (0x2, "bit1", "Observed on adjustment/solid layers; semantic meaning unresolved.", "unresolved"),
        (0x4, "effectsSwitch", "Set on approximately all observed layers.", "hypothesis"),
        (0x8, "motionBlur", "Candidate motion-blur switch.", "hypothesis"),
        (0x80, "vectorLayerDefault", "Set on observed text and shape layers; likely collapse/continuous-raster switch.", "hypothesis"),
        (0x200, "adjustmentLayer", "Correlates with adjustment-layer footage sources in the corpus.", "corpus-correlated"),
        (0x400, "threeD", "Set on camera and 3D-looking layers.", "hypothesis"),
        (0x4000, "cameraMarker", "Set on the observed camera layer.", "corpus-correlated"),
        (0x8000, "nullMarker", "Set on observed null-named sources.", "hypothesis")
    ]
    private static let effectParameterTypes: [UInt32: String] = [
        0: "LAYER", 1: "SLIDER", 2: "FIX_SLIDER", 3: "ANGLE", 4: "CHECKBOX", 5: "COLOR",
        6: "POINT", 7: "POPUP", 8: "CUSTOM", 9: "NO_DATA", 10: "FLOAT_SLIDER",
        11: "ARBITRARY", 12: "PATH", 13: "GROUP_START", 14: "GROUP_END", 15: "BUTTON",
        16: "RESERVED", 17: "POINT_3D"
    ]
    private static let interpolationNames: [UInt8: String] = [1: "Linear", 2: "Bezier", 3: "Hold (unverified)"]
    private static let propertyListTypes: Set<String> = ["tdgp", "tdbs", "otst", "mrst", "btds"]

    static func decode(_ container: AEPContainer, limits: AEPParserLimits = AEPParserLimits()) -> AEPProjectSnapshot {
        let chunks = container.chunks
        let itemChunks = chunks.filter { $0.isContainer && $0.listType == "Item" }
        var diagnostics = container.diagnostics
        var itemIDs: [UInt32: (type: String, name: String?)] = [:]

        for itemChunk in itemChunks {
            let direct = container.children(of: itemChunk)
            guard let idta = direct.first(where: { $0.identifier == "idta" }) else { continue }
            let payload = container.payload(of: idta)
            guard let typeCode = AEPContainerReader.uint16BE(payload, 0),
                  let itemID = AEPContainerReader.uint32BE(payload, 16) else { continue }
            let name = direct.first(where: { $0.identifier == "Utf8" }).flatMap { decodeUTF8(container.payload(of: $0), maximumLength: limits.maximumStringLength) }
            if itemIDs[itemID] != nil {
                diagnostics.append("Duplicate project item ID \(itemID) was found.")
            } else {
                itemIDs[itemID] = (itemTypes[typeCode] ?? "unknown", name)
            }
        }

        var decodedItems: [AEPProjectItem] = []
        var decodedNodeCount = 0
        for itemChunk in itemChunks {
            let direct = container.children(of: itemChunk)
            let idta = direct.first(where: { $0.identifier == "idta" })
            let idtaData = idta.map { container.payload(of: $0) } ?? Data()
            let typeCode = AEPContainerReader.uint16BE(idtaData, 0)
            let itemID = AEPContainerReader.uint32BE(idtaData, 16)
            let legacyID = direct.first(where: { $0.identifier == "iide" })
                .flatMap { AEPContainerReader.uint32LE(container.payload(of: $0), 0) }
            let name = direct.first(where: { $0.identifier == "Utf8" }).flatMap { decodeUTF8(container.payload(of: $0), maximumLength: limits.maximumStringLength) }
            let composition = direct.first(where: { $0.identifier == "cdta" })
                .map { decodeComposition(container.payload(of: $0)) }
            let footageSpec = direct.first(where: { $0.identifier == "sspc" })
                ?? direct.first(where: { $0.isContainer && $0.listType == "Pin " })
                    .flatMap { container.children(of: $0).first(where: { $0.identifier == "sspc" }) }
            let footage = footageSpec.map { decodeFootage(container.payload(of: $0)) }
            let layers = direct.filter { $0.isContainer && $0.listType == "Layr" }.map {
                decodeLayer($0, container: container, ticksPerFrame: composition?.ticksPerFrame,
                            decodedNodeCount: &decodedNodeCount, limits: limits)
            }

            if let itemID, let legacyID, itemID != legacyID {
                diagnostics.append("Project item '\(name ?? String(itemID))' has mismatched idta/iide identifiers (\(itemID) vs \(legacyID)).")
            }
            for layer in layers {
                if let sourceID = layer.sourceItemID, sourceID != 0,
                   itemIDs[sourceID] == nil, layer.layerTypeCode == 0 {
                    diagnostics.append("Layer '\(layer.name ?? String(layer.id))' references missing project item \(sourceID).")
                }
            }

            decodedItems.append(AEPProjectItem(
                id: itemID,
                name: name,
                typeCode: typeCode,
                type: typeCode.flatMap { itemTypes[$0] } ?? "unknown",
                legacyID: legacyID,
                itemIDsMatch: (itemID != nil && legacyID != nil) ? itemID == legacyID : nil,
                composition: composition,
                footage: footage,
                layers: layers,
                sourceChunkIndex: itemChunk.index
            ))
        }

        let effectDefinitionChunks = chunks.filter { $0.isContainer && $0.listType == "parT" }
        let effectDefinitions = effectDefinitionChunks.map { decodeEffectDefinition($0, container: container) }
        for definition in effectDefinitions where definition.parameterCountMatches == false {
            diagnostics.append("Effect parameter table at chunk \(definition.id) declares \(definition.declaredParameterCount ?? 0) parameter(s), but \(definition.parameters.count) were decoded.")
        }
        let effectInstanceGroups = chunks.filter { $0.isContainer && ["EfdG", "EfDf"].contains($0.listType ?? "") }.count
        var textDocuments: [AEPTextDocumentSummary] = []
        for textChunk in chunks.filter({ $0.isContainer && $0.listType == "btdk" }) {
            do {
                textDocuments.append(try AEPTextDocumentDecoder.decode(container.payload(of: textChunk), chunkIndex: textChunk.index))
            } catch {
                diagnostics.append("Text document at offset \(textChunk.headerOffset) was retained as opaque data but not decoded: \(error.localizedDescription)")
            }
        }
        let markerNameRecords = chunks.filter { $0.isContainer && $0.listType == "Nmrd" }
            .map { decodeMarkerNameRecord($0, container: container, maximumStringLength: limits.maximumStringLength) }
        let markerCount = chunks.filter { chunk in
            if chunk.identifier == "mrky" { return true }
            if chunk.isContainer && ["mrst", "Nmrd"].contains(chunk.listType ?? "") { return true }
            guard chunk.identifier == "tdmn" else { return false }
            return decodeFixedCString(container.payload(of: chunk)) == "ADBE Marker"
        }.count
        for item in decodedItems where item.type == "composition" {
            let layerIDs = Set(item.layers.map { UInt32($0.id) })
            for layer in item.layers {
                if let parentID = layer.parentLayerID, !layerIDs.contains(parentID) {
                    diagnostics.append("Layer '\(layer.name ?? String(layer.id))' references parent layer \(parentID) outside its composition.")
                }
                if let input = layer.inPointSeconds, let output = layer.outPointSeconds, input > output + 0.000_001 {
                    diagnostics.append("Layer '\(layer.name ?? String(layer.id))' has an in-point after its out-point.")
                }
            }
            if let composition = item.composition,
               let tickRate = composition.frameRate,
               let fixedRate = composition.fixedFrameRate,
               abs(tickRate - fixedRate) > 0.01 {
                diagnostics.append("Composition '\(item.name ?? String(item.id ?? 0))' has disagreeing tick-based and fixed-point frame rates.")
            }
        }

        let listCount = chunks.filter(\.isContainer).count

        if decodedNodeCount >= limits.maximumDecodedNodes {
            diagnostics.append("Property decoding reached the configured node limit of \(limits.maximumDecodedNodes); remaining records are retained in the chunk tree.")
        }
        if itemChunks.isEmpty {
            diagnostics.append("No LIST:Item project records were found. The container was parsed, but project reconstruction is unavailable for this file variant.")
        }

        return AEPProjectSnapshot(
            originalData: container.data,
            form: container.form,
            fileSize: container.data.count,
            declaredContainerSize: container.declaredSize,
            trailingDataLength: container.trailingRange.count,
            chunkCount: chunks.count,
            listCount: listCount,
            items: decodedItems,
            effectDefinitions: effectDefinitions,
            textDocuments: textDocuments,
            markerNameRecords: markerNameRecords,
            effectDefinitionCount: effectDefinitions.count,
            effectInstanceGroupCount: effectInstanceGroups,
            markerRecordCount: markerCount,
            diagnostics: diagnostics,
            chunks: chunks
        )
    }

    private static func decodeEffectDefinition(_ chunk: AEPChunk, container: AEPContainer) -> AEPEffectDefinition {
        var currentMatchName: String?
        var declaredCount: UInt32?
        var parameters: [AEPEffectParameterDefinition] = []
        var unknownIndices: [Int] = []
        for child in container.children(of: chunk) {
            let payload = container.payload(of: child)
            switch child.identifier {
            case "parn":
                declaredCount = AEPContainerReader.uint32BE(payload, 0)
            case "tdmn":
                currentMatchName = decodeFixedCString(payload)
            case "pard":
                let typeCode = AEPContainerReader.uint32BE(payload, 12)
                let nameStart = min(16, payload.count)
                let parameterName = String(decoding: payload.dropFirst(nameStart).prefix(32).prefix { $0 != 0 }, as: UTF8.self)
                let floatValues = [104, 108, 112, 116, 120].map { AEPContainerReader.float32BE(payload, $0) }
                parameters.append(AEPEffectParameterDefinition(
                    id: child.index,
                    matchName: currentMatchName,
                    parameterTypeCode: typeCode,
                    parameterTypeName: typeCode.flatMap { effectParameterTypes[$0] } ?? "UNKNOWN",
                    name: parameterName.isEmpty ? nil : parameterName,
                    valueWord48: AEPContainerReader.uint32BE(payload, 48),
                    valueDouble56: AEPContainerReader.doubleBE(payload, 56),
                    floatValues104To120: floatValues,
                    rawData: payload
                ))
            default:
                unknownIndices.append(child.index)
            }
        }
        return AEPEffectDefinition(
            id: chunk.index,
            declaredParameterCount: declaredCount,
            parameterCountMatches: declaredCount.map { Int($0) == parameters.count },
            parameters: parameters,
            unknownChunkIndices: unknownIndices
        )
    }

    private static func decodeFootage(_ data: Data) -> AEPFootageInfo {
        AEPFootageInfo(
            width: AEPContainerReader.uint16BE(data, 32).map(Int.init),
            height: AEPContainerReader.uint16BE(data, 36).map(Int.init),
            sourceSpecBytes: data
        )
    }

    private static func decodeMarkerNameRecord(
        _ chunk: AEPChunk,
        container: AEPContainer,
        maximumStringLength: Int
    ) -> AEPMarkerNameRecord {
        let children = container.children(of: chunk)
        let header = children.first(where: { $0.identifier == "NmHd" }).map { container.payload(of: $0) }
        let strings = children.filter { $0.identifier == "Utf8" }.prefix(5).map {
            decodeUTF8(container.payload(of: $0), maximumLength: maximumStringLength)
        }
        let slots = Array(strings.dropFirst()) + Array(repeating: nil, count: max(0, 4 - max(0, strings.count - 1)))
        return AEPMarkerNameRecord(
            id: chunk.index,
            comment: strings.first ?? nil,
            textSlots: Array(slots.prefix(4)),
            headerBytes: header
        )
    }

    private static func decodeComposition(_ data: Data) -> AEPCompositionInfo {
        let ticksPerFrame = AEPContainerReader.uint32BE(data, 4)
        let ticksPerSecond = AEPContainerReader.uint32BE(data, 8)
        let durationTicks = AEPContainerReader.int32BE(data, 44)
        let durationScale = AEPContainerReader.uint32BE(data, 48)
        let fixedRate = AEPContainerReader.uint32BE(data, 156).map { Double($0) / 65_536.0 }
        let frameRate: Double? = {
            guard let frame = ticksPerFrame, frame > 0, let second = ticksPerSecond else { return nil }
            return Double(second) / Double(frame)
        }()
        let duration: Double? = {
            guard let ticks = durationTicks, let scale = durationScale, scale > 0 else { return nil }
            return Double(ticks) / Double(scale)
        }()
        return AEPCompositionInfo(
            width: AEPContainerReader.uint16BE(data, 140).map(Int.init),
            height: AEPContainerReader.uint16BE(data, 142).map(Int.init),
            ticksPerFrame: ticksPerFrame,
            ticksPerSecond: ticksPerSecond,
            frameRate: frameRate,
            fixedFrameRate: fixedRate,
            durationTicks: durationTicks,
            durationScale: durationScale,
            durationSeconds: duration
        )
    }

    private static func decodeLayer(
        _ layerChunk: AEPChunk,
        container: AEPContainer,
        ticksPerFrame: UInt32?,
        decodedNodeCount: inout Int,
        limits: AEPParserLimits
    ) -> AEPLayerInfo {
        let direct = container.children(of: layerChunk)
        let layerDataChunk = direct.first(where: { $0.identifier == "ldta" })
        let layerData = layerDataChunk.map { container.payload(of: $0) } ?? Data()
        let layerID = AEPContainerReader.uint32BE(layerData, 0) ?? UInt32(layerChunk.index)
        let layerTypeCode = AEPContainerReader.uint32BE(layerData, 128)
        let sourceItemID = AEPContainerReader.uint32BE(layerData, 40)
        let parentID = AEPContainerReader.uint32BE(layerData, 132)
        let flags = AEPContainerReader.uint32BE(layerData, 36)
        let qualityCode = AEPContainerReader.uint16BE(layerData, 4)
        let blendModeCode = AEPContainerReader.uint32BE(layerData, 96)
        let flagInterpretations = layerFlagDefinitions.compactMap { definition -> AEPFlagInterpretation? in
            guard let flags, (flags & definition.0) != 0 else { return nil }
            return AEPFlagInterpretation(id: definition.0, name: definition.1, description: definition.2, confidence: definition.3)
        }
        let knownFlagMask = layerFlagDefinitions.reduce(UInt32(0)) { $0 | $1.0 }
        let unresolvedWords = [8, 96, 108, 140, 144, 148, 152, 156].reduce(into: [String: UInt32]()) { result, offset in
            if let value = AEPContainerReader.uint32BE(layerData, offset) { result["w\(offset)"] = value }
        }
        let layerASCII64 = layerData.count > 64
            ? decodeFixedCString(layerData.subdata(in: 64..<min(layerData.count, 96)))
            : nil
        let label = AEPContainerReader.uint16BE(layerData, 60)
        let start = decodeTime(layerData, offset: 12)
        let input = decodeTime(layerData, offset: 20)
        let output = decodeTime(layerData, offset: 28)
        let inputSeconds = start?.seconds.flatMap { startSeconds in input?.seconds.map { startSeconds + $0 } }
        let outputSeconds = start?.seconds.flatMap { startSeconds in output?.seconds.map { startSeconds + $0 } }
        let properties = direct.filter { $0.isContainer && $0.listType == "tdgp" }.map {
            decodeProperty($0, inheritedMatchName: nil, container: container, ticksPerFrame: ticksPerFrame,
                           decodedNodeCount: &decodedNodeCount, limits: limits)
        }
        let name = direct.first(where: { $0.identifier == "Utf8" }).flatMap { decodeUTF8(container.payload(of: $0), maximumLength: limits.maximumStringLength) }

        return AEPLayerInfo(
            id: Int(layerID),
            name: name,
            layerTypeCode: layerTypeCode,
            layerType: layerTypeCode.flatMap { layerTypes[$0] } ?? "Unknown",
            sourceItemID: sourceItemID == 0 ? nil : sourceItemID,
            parentLayerID: parentID == 0 ? nil : parentID,
            flags: flags,
            qualityCode: qualityCode,
            blendModeCode: blendModeCode,
            adjustmentLayer: flags.map { ($0 & 0x200) != 0 },
            flagInterpretations: flagInterpretations,
            unmappedFlagBits: flags.map { $0 & ~knownFlagMask },
            unresolvedWords: unresolvedWords,
            layerASCII64: layerASCII64,
            labelColorIndex: label,
            startTime: start,
            inPointRelative: input,
            outPointRelative: output,
            inPointSeconds: inputSeconds,
            outPointSeconds: outputSeconds,
            properties: properties,
            rawLayerData: layerDataChunk.map { container.payload(of: $0) }
        )
    }

    private static func decodeTime(_ data: Data, offset: Int) -> AEPTimeValue? {
        guard let numerator = AEPContainerReader.int32BE(data, offset),
              let denominator = AEPContainerReader.uint32BE(data, offset + 4) else { return nil }
        return AEPTimeValue(numerator: numerator, denominator: denominator)
    }

    private static func decodeProperty(
        _ chunk: AEPChunk,
        inheritedMatchName: String?,
        container: AEPContainer,
        ticksPerFrame: UInt32?,
        decodedNodeCount: inout Int,
        limits: AEPParserLimits
    ) -> AEPPropertyNode {
        decodedNodeCount += 1
        var matchName = inheritedMatchName
        var displayName: String?
        var displayNameLengthValid: Bool?
        var staticValue: Data?
        var staticValueNumbers: [Double]?
        var staticValueUInt32Words: [UInt32]?
        var keyframes: [AEPKeyframe] = []
        var children: [AEPPropertyNode] = []
        var unknownIndices: [Int] = []

        for child in container.children(of: chunk) {
            if child.isContainer {
                if child.listType == "list" {
                    keyframes = decodeKeyframes(child, container: container, ticksPerFrame: ticksPerFrame)
                } else if propertyListTypes.contains(child.listType ?? "") {
                    if decodedNodeCount < limits.maximumDecodedNodes {
                        children.append(decodeProperty(
                            child, inheritedMatchName: matchName, container: container, ticksPerFrame: ticksPerFrame,
                            decodedNodeCount: &decodedNodeCount, limits: limits
                        ))
                        matchName = nil
                    }
                } else {
                    unknownIndices.append(child.index)
                }
                continue
            }
            let payload = container.payload(of: child)
            switch child.identifier {
            case "tdmn": matchName = decodeFixedCString(payload)
            case "tdsn":
                if let decoded = decodeTaggedString(payload, maximumLength: limits.maximumStringLength) {
                    displayName = decoded.value
                    displayNameLengthValid = decoded.lengthValid
                }
            case "cdat":
                staticValue = payload
                staticValueNumbers = decodeStaticNumbers(payload)
                staticValueUInt32Words = decodeStaticUInt32Words(payload)
            case "tdsb", "tdb4", "tdum", "tduM", "tdpi", "tdps": break
            default: unknownIndices.append(child.index)
            }
        }

        return AEPPropertyNode(
            id: chunk.index,
            kind: chunk.listType ?? "Unknown",
            matchName: matchName,
            displayName: displayName,
            displayNameLengthValid: displayNameLengthValid,
            staticValueBytes: staticValue,
            staticValueNumbers: staticValueNumbers,
            staticValueUInt32Words: staticValueUInt32Words,
            keyframes: keyframes,
            children: children,
            unknownChunkIndices: unknownIndices
        )
    }

    private static func decodeKeyframes(_ list: AEPChunk, container: AEPContainer, ticksPerFrame: UInt32?) -> [AEPKeyframe] {
        let direct = container.children(of: list)
        guard let header = direct.first(where: { $0.identifier == "lhd3" }),
              let dataChunk = direct.first(where: { $0.identifier == "ldat" }) else { return [] }
        let headerData = container.payload(of: header)
        let data = container.payload(of: dataChunk)
        guard let countWord = AEPContainerReader.uint32BE(headerData, 8),
              let sizeWord = AEPContainerReader.uint32BE(headerData, 16) else { return [] }
        let count = Int(countWord)
        let size = Int(sizeWord)
        guard size > 0, count <= data.count / size, count * size == data.count else { return [] }

        return (0..<count).map { index in
            let offset = index * size
            let raw = data[offset..<(offset + size)]
            let ticks = AEPContainerReader.int32BE(raw, 0)
            let flag6 = AEPContainerReader.uint8(raw, 6)
            let flag7 = AEPContainerReader.uint8(raw, 7)
            let interpolationIn = AEPContainerReader.uint8(raw, 4).flatMap { interpolationNames[$0] } ?? "Unknown"
            let interpolationOut = AEPContainerReader.uint8(raw, 5).flatMap { interpolationNames[$0] } ?? "Unknown"
            let isSpatial = flag7 == 7
            var doubles: [Double] = []
            var numericValuesValid = true
            if size >= 16 {
                var cursor = 8
                while cursor <= size - 8 {
                    if let value = AEPContainerReader.doubleBE(raw, cursor) {
                        doubles.append(value)
                    } else {
                        numericValuesValid = false
                        doubles.append(0)
                    }
                    cursor += 8
                }
            }
            let layout: String
            let layoutStatus: String
            var values: [Double] = []
            var inSpeed: [Double] = []
            var inInfluence: [Double] = []
            var outSpeed: [Double] = []
            var outInfluence: [Double] = []
            var spatialSlot0: Double?
            var spatialDistanceToNext: Double?
            var inTangent: [Double] = []
            var outTangent: [Double] = []
            if size == 16 {
                layout = "marker16"
                layoutStatus = "marker record: signed ticks and interpolation bytes; tail bytes unresolved"
            } else if !numericValuesValid {
                layout = "unresolved"
                layoutStatus = "non-finite numeric field; raw record retained"
            } else if size == 48, doubles.count >= 5 {
                layout = "scalar"
                layoutStatus = "confirmed scalar layout"
                values = [doubles[0]]
                inSpeed = [doubles[1]]
                inInfluence = [doubles[2]]
                outSpeed = [doubles[3]]
                outInfluence = [doubles[4]]
            } else if size == 128, doubles.count >= 15, isSpatial {
                layout = "spatial3"
                layoutStatus = "value slots 6–8 confirmed; distance-to-next hypothesis; spatial tangents unverified"
                spatialSlot0 = doubles[0]
                spatialDistanceToNext = doubles[1]
                inSpeed = [doubles[2]]
                inInfluence = [doubles[3]]
                outSpeed = [doubles[4]]
                outInfluence = [doubles[5]]
                values = Array(doubles[6..<9])
                inTangent = Array(doubles[9..<12])
                outTangent = Array(doubles[12..<15])
            } else if size == 128, doubles.count >= 15 {
                layout = "vector3"
                layoutStatus = "confirmed vector3 layout"
                values = Array(doubles[0..<3])
                inSpeed = Array(doubles[3..<6])
                inInfluence = Array(doubles[6..<9])
                outSpeed = Array(doubles[9..<12])
                outInfluence = Array(doubles[12..<15])
            } else {
                layout = "unresolved"
                layoutStatus = "unresolved record layout; raw bytes retained"
            }
            let influences = inInfluence + outInfluence
            let influenceValuesValid: Bool? = influences.isEmpty ? nil : influences.allSatisfy { (0...1).contains($0) }
            let frameTime: Double? = {
                guard let ticks, let ticksPerFrame, ticksPerFrame > 0 else { return nil }
                return Double(ticks) / Double(ticksPerFrame)
            }()
            return AEPKeyframe(
                index: index,
                timeTicks: ticks,
                timeFrames: frameTime,
                interpolationIn: interpolationIn,
                interpolationOut: interpolationOut,
                flag6: flag6,
                flag7: flag7,
                layout: layout,
                layoutStatus: layoutStatus,
                values: values,
                inSpeed: inSpeed,
                inInfluence: inInfluence,
                outSpeed: outSpeed,
                outInfluence: outInfluence,
                spatialSlot0: spatialSlot0,
                spatialDistanceToNext: spatialDistanceToNext,
                inTangent: inTangent,
                outTangent: outTangent,
                influenceValuesValid: influenceValuesValid,
                rawData: raw,
                numericValuesValid: numericValuesValid
            )
        }
    }

    private static func decodeStaticNumbers(_ data: Data) -> [Double]? {
        let valueCount: Int
        switch data.count {
        case 8, 40: valueCount = 1
        case 24, 72: valueCount = 3
        default: return nil
        }
        var values: [Double] = []
        for index in 0..<valueCount {
            guard let value = AEPContainerReader.doubleBE(data, index * 8) else { return nil }
            values.append(value)
        }
        return values
    }

    private static func decodeStaticUInt32Words(_ data: Data) -> [UInt32]? {
        guard data.count > 0, data.count < 16, data.count % 4 == 0 else { return nil }
        var values: [UInt32] = []
        for offset in stride(from: 0, to: data.count, by: 4) {
            guard let value = AEPContainerReader.uint32BE(data, offset) else { return nil }
            values.append(value)
        }
        return values
    }

    private static func decodeFixedCString(_ data: Data) -> String {
        String(decoding: data.prefix(40).prefix { $0 != 0 }, as: UTF8.self)
    }

    private static func decodeTaggedString(_ data: Data, maximumLength: Int) -> (value: String, lengthValid: Bool)? {
        guard data.count >= 8,
              AEPContainerReader.ascii(data, 0, 4) == "Utf8",
              let length = AEPContainerReader.uint32BE(data, 4) else { return nil }
        let count = Int(length)
        guard count <= maximumLength, count <= data.count - 8 else { return nil }
        let expectedLength = 8 + count
        let lengthValid = data.count == expectedLength || ((count & 1) == 1 && data.count == expectedLength + 1)
        let value = String(decoding: data[(data.startIndex + 8)..<(data.startIndex + 8 + count)], as: UTF8.self)
        return (value, lengthValid)
    }

    private static func decodeUTF8(_ data: Data, maximumLength: Int) -> String? {
        guard !data.isEmpty, data.count <= maximumLength else { return nil }
        let string = String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
        return string.isEmpty ? nil : string
    }
}

struct AEPParser {
    static func parse(_ data: Data, limits: AEPParserLimits = AEPParserLimits()) throws -> AEPProjectSnapshot {
        let container = try AEPContainerReader.read(data, limits: limits)
        return AEPProjectDecoder.decode(container, limits: limits)
    }
}
