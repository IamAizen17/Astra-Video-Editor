import Foundation
import XCTest
@testable import AstraEditor

final class AEPParserTests: XCTestCase {
    func testReadsRIFXHeaderChunkTreeAndTrailingBytes() throws {
        let unknown = makeChunk("zzzz", Data([1, 2, 3]))
        let data = makeAEP(body: makeList("Item", unknown), trailing: Data([0xAA, 0xBB, 0xCC]))
        let container = try AEPContainerReader.read(data)
        XCTAssertEqual(container.form, "Egg!")
        XCTAssertEqual(container.trailingRange.count, 3)
        XCTAssertEqual(container.data.subdata(in: container.trailingRange), Data([0xAA, 0xBB, 0xCC]))
        let record = try XCTUnwrap(container.chunks.first { $0.identifier == "zzzz" })
        XCTAssertEqual(container.payload(of: record), Data([1, 2, 3]))
    }

    func testDecodesCompositionAndLayerIdentifiersAndTiming() throws {
        let itemID: UInt32 = 42
        let layer = makeList("Layr", makeChunk("ldta", makeLayerData(id: 900, sourceID: 73, type: 0))
            + makeChunk("Utf8", Data("Footage Layer\0".utf8)))
        let compositionItem = makeList("Item",
            makeChunk("idta", makeIDTA(type: 4, id: itemID))
            + makeChunk("iide", littleEndian(itemID))
            + makeChunk("Utf8", Data("Main Comp\0".utf8))
            + makeChunk("cdta", makeCompositionData())
            + layer)
        let footageItem = makeList("Item",
            makeChunk("idta", makeIDTA(type: 7, id: 73))
            + makeChunk("Utf8", Data("Source.mov\0".utf8)))

        let snapshot = try AEPParser.parse(makeAEP(body: compositionItem + footageItem))
        let comp = try XCTUnwrap(snapshot.items.first { $0.type == "composition" })
        XCTAssertEqual(comp.name, "Main Comp")
        XCTAssertEqual(comp.id, itemID)
        XCTAssertEqual(comp.legacyID, itemID)
        XCTAssertEqual(comp.itemIDsMatch, true)
        XCTAssertEqual(comp.composition?.width, 1920)
        XCTAssertEqual(comp.composition?.height, 1080)
        XCTAssertEqual(comp.composition?.frameRate ?? 0, 30, accuracy: 0.0001)
        XCTAssertEqual(comp.composition?.durationSeconds ?? 0, 30, accuracy: 0.0001)
        let layerInfo = try XCTUnwrap(comp.layers.first)
        XCTAssertEqual(layerInfo.name, "Footage Layer")
        XCTAssertEqual(layerInfo.id, 900)
        XCTAssertEqual(layerInfo.sourceItemID, 73)
        XCTAssertEqual(layerInfo.layerType, "AV")
        XCTAssertEqual(layerInfo.inPointSeconds ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(layerInfo.outPointSeconds ?? -1, 30, accuracy: 0.0001)
        XCTAssertFalse(snapshot.diagnostics.contains { $0.contains("references missing project item") })
    }

    func testDecodesPropertyNamesAndVectorKeyframesAndRetainsRawBytes() throws {
        let header = makeKeyframeHeader(count: 1, itemSize: 128)
        var keyframe = Data(repeating: 0, count: 128)
        writeInt32BE(-5, to: &keyframe, at: 0)
        keyframe[4] = 2
        keyframe[5] = 1
        let values: [Double] = [10, 20, 30, 1, 1, 1, 0.2, 0.2, 0.2, 2, 2, 2, 0.8, 0.8, 0.8]
        for (index, value) in values.enumerated() { writeDoubleBE(value, to: &keyframe, at: 8 + index * 8) }
        let keyframeList = makeList("list", makeChunk("lhd3", header) + makeChunk("ldat", keyframe))
        let displayName = Data("Position".utf8)
        let taggedName = Data("Utf8".utf8) + bigEndian(UInt32(displayName.count)) + displayName
        let leaf = makeList("tdbs", makeChunk("tdsn", taggedName)
            + makeChunk("cdat", Data(repeating: 0x5A, count: 24)) + keyframeList)
        let group = makeList("tdgp", makeChunk("tdmn", fixedCString("ADBE Position", length: 40)) + leaf)
        let layer = makeList("Layr", makeChunk("ldta", makeLayerData(id: 1, sourceID: 0, type: 4)) + group)
        let item = makeList("Item", makeChunk("idta", makeIDTA(type: 4, id: 2))
            + makeChunk("cdta", makeCompositionData()) + layer)

        let snapshot = try AEPParser.parse(makeAEP(body: item))
        let property = try XCTUnwrap(snapshot.items.first?.layers.first?.properties.first?.children.first)
        XCTAssertEqual(property.matchName, "ADBE Position")
        XCTAssertEqual(property.displayName, "Position")
        XCTAssertEqual(property.staticValueBytes?.count, 24)
        let frame = try XCTUnwrap(property.keyframes.first)
        XCTAssertEqual(frame.timeTicks, -5)
        XCTAssertEqual(frame.timeFrames ?? 0, -0.005, accuracy: 0.000001)
        XCTAssertEqual(frame.layout, "vector3")
        XCTAssertEqual(frame.values, [10, 20, 30])
        XCTAssertEqual(frame.interpolationIn, "Bezier")
        XCTAssertEqual(frame.interpolationOut, "Linear")
        XCTAssertEqual(frame.rawData.count, 128)
    }

    func testOpaqueTextDocumentIsNotTraversed() throws {
        let opaque = makeList("btdk", makeChunk("fake", Data([1, 2, 3])))
        let container = try AEPContainerReader.read(makeAEP(body: opaque))
        let chunk = try XCTUnwrap(container.chunks.first { $0.listType == "btdk" })
        XCTAssertEqual(chunk.status, .opaque)
        XCTAssertTrue(chunk.children.isEmpty)
        XCTAssertEqual(container.payload(of: chunk).count, 16)
    }

    func testRejectsInvalidSignatureAndOversizedFiles() {
        XCTAssertThrowsError(try AEPContainerReader.read(Data("NOPE".utf8) + Data(repeating: 0, count: 8)))
        var limits = AEPParserLimits()
        limits.maximumFileSize = 10
        XCTAssertThrowsError(try AEPContainerReader.read(Data(repeating: 0, count: 12), limits: limits))
    }

    func testScansLargeFlatChunkStreamIteratively() throws {
        var body = Data()
        for _ in 0..<100_000 { body.append(makeChunk("zzzz", Data())) }
        let container = try AEPContainerReader.read(makeAEP(body: body))
        XCTAssertEqual(container.chunks.count, 100_000)
        XCTAssertEqual(container.chunks.last?.headerOffset, 12 + 99_999 * 8)
    }

    func testTruncatedChunkIsReportedWithoutReadingPastBuffer() throws {
        let header = Data("RIFX".utf8) + bigEndian(UInt32(22)) + Data("Egg!".utf8)
        let malformedChunk = Data("test".utf8) + bigEndian(UInt32(100)) + Data([1, 2, 3])
        let container = try AEPContainerReader.read(header + malformedChunk)
        let chunk = try XCTUnwrap(container.chunks.first)
        XCTAssertEqual(chunk.status, .truncated)
        XCTAssertEqual(chunk.actualLength, 3)
        XCTAssertFalse(container.diagnostics.isEmpty)
    }

    func testDecodesNmrdMarkerNameSlots() throws {
        let strings = ["Marker comment", "Text one", "Text two", "", ""]
        let payload = strings.reduce(makeChunk("NmHd", Data(repeating: 0, count: 20))) { partial, value in
            partial + makeChunk("Utf8", Data((value + "\0").utf8))
        }
        let snapshot = try AEPParser.parse(makeAEP(body: makeList("Nmrd", payload)))
        let marker = try XCTUnwrap(snapshot.markerNameRecords.first)
        XCTAssertEqual(marker.comment, "Marker comment")
        XCTAssertEqual(marker.textSlots[0], "Text one")
        XCTAssertEqual(marker.textSlots[1], "Text two")
        XCTAssertEqual(marker.textSlots.count, 4)
        XCTAssertEqual(marker.headerBytes?.count, 20)
        XCTAssertEqual(snapshot.markerRecordCount, 1)
    }

    func testDecodesSixteenByteMarkerKeyframeRecords() throws {
        var record = Data(repeating: 0, count: 16)
        writeInt32BE(-12, to: &record, at: 0)
        record[4] = 3
        record[5] = 3
        record.replaceSubrange(8..<16, with: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let markerKeys = makeList("list", makeChunk("lhd3", makeKeyframeHeader(count: 1, itemSize: 16))
            + makeChunk("ldat", record))
        let property = makeList("tdgp", makeChunk("tdmn", fixedCString("ADBE Marker", length: 40))
            + makeList("tdbs", markerKeys))
        let layer = makeList("Layr", makeChunk("ldta", makeLayerData(id: 21, sourceID: 0, type: 0)) + property)
        let item = makeList("Item", makeChunk("idta", makeIDTA(type: 4, id: 22))
            + makeChunk("cdta", makeCompositionData()) + layer)

        let snapshot = try AEPParser.parse(makeAEP(body: item))
        let frame = try XCTUnwrap(snapshot.items.first?.layers.first?.properties.first?.children.first?.keyframes.first)
        XCTAssertEqual(frame.layout, "marker16")
        XCTAssertEqual(frame.timeTicks, -12)
        XCTAssertEqual(frame.interpolationIn, "Hold (unverified)")
        XCTAssertEqual(frame.rawData.count, 16)
        XCTAssertTrue(frame.layoutStatus.contains("tail bytes unresolved"))
    }

    func testDecodesLayerQualityFlagsAndUnresolvedWords() throws {
        var layerData = makeLayerData(id: 71, sourceID: 0, type: 3)
        writeUInt16BE(2, to: &layerData, at: 4)
        writeUInt32BE(0x200 | 0x8 | 0x4000 | 0x100, to: &layerData, at: 36)
        writeUInt32BE(7, to: &layerData, at: 96)
        writeUInt32BE(1234, to: &layerData, at: 8)
        let ascii = Data("LayerTag".utf8)
        layerData.replaceSubrange(64..<(64 + ascii.count), with: ascii)
        let layer = makeList("Layr", makeChunk("ldta", layerData))
        let item = makeList("Item", makeChunk("idta", makeIDTA(type: 4, id: 72))
            + makeChunk("cdta", makeCompositionData()) + layer)
        let snapshot = try AEPParser.parse(makeAEP(body: item))
        let decoded = try XCTUnwrap(snapshot.items.first?.layers.first)
        XCTAssertEqual(decoded.qualityCode, 2)
        XCTAssertEqual(decoded.blendModeCode, 7)
        XCTAssertEqual(decoded.adjustmentLayer, true)
        XCTAssertTrue(decoded.flagInterpretations.contains { $0.name == "motionBlur" })
        XCTAssertTrue(decoded.flagInterpretations.contains { $0.name == "adjustmentLayer" })
        XCTAssertEqual(decoded.unmappedFlagBits, 0x100)
        XCTAssertEqual(decoded.unresolvedWords["w8"], 1234)
        XCTAssertEqual(decoded.layerASCII64, "LayerTag")
    }

    func testDecodesFootageSourceDimensions() throws {
        var sourceSpec = Data(repeating: 0, count: 222)
        writeUInt16BE(1_920, to: &sourceSpec, at: 32)
        writeUInt16BE(1_080, to: &sourceSpec, at: 36)
        let item = makeList("Item", makeChunk("idta", makeIDTA(type: 7, id: 31))
            + makeChunk("Utf8", Data("Footage".utf8)) + makeChunk("sspc", sourceSpec))
        let snapshot = try AEPParser.parse(makeAEP(body: item))
        let footage = try XCTUnwrap(snapshot.items.first?.footage)
        XCTAssertEqual(footage.width, 1_920)
        XCTAssertEqual(footage.height, 1_080)
        XCTAssertEqual(footage.sourceSpecBytes.count, 222)
    }

    func testDecodesFootageSourceSpecNestedInPinContainer() throws {
        var sourceSpec = Data(repeating: 0, count: 222)
        writeUInt16BE(1_920, to: &sourceSpec, at: 32)
        writeUInt16BE(1_080, to: &sourceSpec, at: 36)
        let pin = makeList("Pin ", makeChunk("sspc", sourceSpec))
        let item = makeList("Item", makeChunk("idta", makeIDTA(type: 7, id: 32))
            + makeChunk("Utf8", Data("Nested footage".utf8)) + pin)

        let snapshot = try AEPParser.parse(makeAEP(body: item))
        let footage = try XCTUnwrap(snapshot.items.first?.footage)
        XCTAssertEqual(footage.width, 1_920)
        XCTAssertEqual(footage.height, 1_080)
        XCTAssertEqual(footage.sourceSpecBytes, sourceSpec)
    }

    func testDecodesSpatialKeyframeAndRetainsUnverifiedSlots() throws {
        var keyframe = Data(repeating: 0, count: 128)
        writeInt32BE(123, to: &keyframe, at: 0)
        keyframe[4] = 2
        keyframe[5] = 2
        keyframe[7] = 7
        let slots: [Double] = [999, 42, 1, 0.5, 2, 0.5, 10, 20, 30, 4, 5, 6, 7, 8, 9]
        for (index, value) in slots.enumerated() { writeDoubleBE(value, to: &keyframe, at: 8 + index * 8) }
        let keyframes = makeList("list", makeChunk("lhd3", makeKeyframeHeader(count: 1, itemSize: 128))
            + makeChunk("ldat", keyframe))
        let property = makeList("tdgp", makeChunk("tdmn", fixedCString("ADBE Position", length: 40))
            + makeList("tdbs", keyframes))
        let layer = makeList("Layr", makeChunk("ldta", makeLayerData(id: 11, sourceID: 0, type: 0)) + property)
        let item = makeList("Item", makeChunk("idta", makeIDTA(type: 4, id: 12))
            + makeChunk("cdta", makeCompositionData()) + layer)

        let snapshot = try AEPParser.parse(makeAEP(body: item))
        let frame = try XCTUnwrap(snapshot.items.first?.layers.first?.properties.first?.children.first?.keyframes.first)
        XCTAssertEqual(frame.layout, "spatial3")
        XCTAssertEqual(frame.flag7, 7)
        XCTAssertEqual(frame.timeTicks, 123)
        XCTAssertEqual(frame.values, [10, 20, 30])
        XCTAssertEqual(frame.spatialSlot0 ?? 0, 999, accuracy: 0.0001)
        XCTAssertEqual(frame.spatialDistanceToNext ?? 0, 42, accuracy: 0.0001)
        XCTAssertEqual(frame.inTangent, [4, 5, 6])
        XCTAssertEqual(frame.outTangent, [7, 8, 9])
        XCTAssertEqual(frame.influenceValuesValid, true)
        XCTAssertTrue(frame.layoutStatus.contains("unverified"))
    }

    func testDecodesOpaqueTextDocumentWithoutExecutingIt() throws {
        let postScript = Data("/0 << /1 << /0 [ << /0 << /0 << /0 (Helvetica) >> >> >> ] >> >> /1 << /1 [ << /0 << /0 (Line1\\nLine2) >> >> ] >>".utf8)
        let textList = makeList("btdk", postScript)
        let snapshot = try AEPParser.parse(makeAEP(body: textList))
        let document = try XCTUnwrap(snapshot.textDocuments.first)
        XCTAssertEqual(document.text, "Line1\nLine2")
        XCTAssertEqual(document.fonts, ["Helvetica"])
        XCTAssertEqual(document.remainingTokenCount, 0)
        let chunk = try XCTUnwrap(snapshot.chunks.first { $0.listType == "btdk" })
        XCTAssertTrue(chunk.children.isEmpty)
        XCTAssertEqual(snapshot.originalPayload(for: chunk.index)?.prefix(4), Data("btdk".utf8))
    }

    func testDecodesEffectParameterTablesAndTypes() throws {
        var parameter = Data(repeating: 0, count: 148)
        writeUInt32BE(1, to: &parameter, at: 12)
        let name = Data("Blurriness".utf8)
        parameter.replaceSubrange(16..<(16 + name.count), with: name)
        writeUInt32BE(25, to: &parameter, at: 48)
        writeDoubleBE(25.5, to: &parameter, at: 56)
        let table = makeList("parT",
            makeChunk("parn", bigEndian(1))
            + makeChunk("tdmn", fixedCString("ADBE Gaussian Blur", length: 40))
            + makeChunk("pard", parameter))

        let snapshot = try AEPParser.parse(makeAEP(body: table))
        let definition = try XCTUnwrap(snapshot.effectDefinitions.first)
        XCTAssertEqual(snapshot.effectDefinitionCount, 1)
        XCTAssertEqual(definition.declaredParameterCount, 1)
        XCTAssertEqual(definition.parameterCountMatches, true)
        let decoded = try XCTUnwrap(definition.parameters.first)
        XCTAssertEqual(decoded.matchName, "ADBE Gaussian Blur")
        XCTAssertEqual(decoded.parameterTypeCode, 1)
        XCTAssertEqual(decoded.parameterTypeName, "SLIDER")
        XCTAssertEqual(decoded.name, "Blurriness")
        XCTAssertEqual(decoded.valueWord48, 25)
        XCTAssertEqual(decoded.valueDouble56 ?? 0, 25.5, accuracy: 0.0001)
        XCTAssertEqual(decoded.floatValues104To120.count, 5)
        XCTAssertEqual(decoded.rawData.count, 148)
    }

    func testFourByteCDATRemainsRawUInt32InsteadOfInventedDouble() throws {
        let leaf = makeList("tdbs", makeChunk("cdat", Data([0x12, 0x34, 0x56, 0x78])))
        let group = makeList("tdgp", makeChunk("tdmn", fixedCString("ADBE Test", length: 40)) + leaf)
        let layer = makeList("Layr", makeChunk("ldta", makeLayerData(id: 3, sourceID: 0, type: 4)) + group)
        let item = makeList("Item", makeChunk("idta", makeIDTA(type: 4, id: 4))
            + makeChunk("cdta", makeCompositionData()) + layer)

        let snapshot = try AEPParser.parse(makeAEP(body: item))
        let property = try XCTUnwrap(snapshot.items.first?.layers.first?.properties.first?.children.first)
        XCTAssertEqual(property.staticValueUInt32Words, [0x12345678])
        XCTAssertNil(property.staticValueNumbers)
        XCTAssertEqual(property.staticValueBytes, Data([0x12, 0x34, 0x56, 0x78]))
    }

    func testSnapshotRetainsOriginalUnknownBytesWithoutEmbeddingSourceInJSON() throws {
        let data = makeAEP(body: makeChunk("unx1", Data([9, 8, 7, 6])))
        let snapshot = try AEPParser.parse(data)
        let unknown = try XCTUnwrap(snapshot.chunks.first { $0.identifier == "unx1" })
        XCTAssertEqual(snapshot.originalPayload(for: unknown.index), Data([9, 8, 7, 6]))

        let encoded = try JSONEncoder().encode(snapshot)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertNil(object["originalData"])
    }

    private func makeAEP(body: Data, trailing: Data = Data()) -> Data {
        let riffBody = Data("Egg!".utf8) + body
        return Data("RIFX".utf8) + bigEndian(UInt32(riffBody.count)) + riffBody + trailing
    }

    private func makeChunk(_ identifier: String, _ payload: Data) -> Data {
        var data = Data(identifier.utf8) + bigEndian(UInt32(payload.count)) + payload
        if payload.count % 2 == 1 { data.append(0) }
        return data
    }

    private func makeList(_ type: String, _ children: Data) -> Data {
        makeChunk("LIST", Data(type.utf8) + children)
    }

    private func makeIDTA(type: UInt16, id: UInt32) -> Data {
        var data = Data(repeating: 0, count: 84)
        writeUInt16BE(type, to: &data, at: 0)
        writeUInt32BE(id, to: &data, at: 16)
        return data
    }

    private func makeCompositionData() -> Data {
        var data = Data(repeating: 0, count: 204)
        writeUInt32BE(1_000, to: &data, at: 4)
        writeUInt32BE(30_000, to: &data, at: 8)
        writeInt32BE(30_000, to: &data, at: 44)
        writeUInt32BE(1_000, to: &data, at: 48)
        writeUInt16BE(1_920, to: &data, at: 140)
        writeUInt16BE(1_080, to: &data, at: 142)
        writeUInt32BE(30 * 65_536, to: &data, at: 156)
        return data
    }

    private func makeLayerData(id: UInt32, sourceID: UInt32, type: UInt32) -> Data {
        var data = Data(repeating: 0, count: 164)
        writeUInt32BE(id, to: &data, at: 0)
        writeInt32BE(0, to: &data, at: 12)
        writeUInt32BE(1_000, to: &data, at: 16)
        writeInt32BE(0, to: &data, at: 20)
        writeUInt32BE(1_000, to: &data, at: 24)
        writeInt32BE(30_000, to: &data, at: 28)
        writeUInt32BE(1_000, to: &data, at: 32)
        writeUInt32BE(sourceID, to: &data, at: 40)
        writeUInt32BE(type, to: &data, at: 128)
        return data
    }

    private func makeKeyframeHeader(count: UInt32, itemSize: UInt32) -> Data {
        var data = Data(repeating: 0, count: 52)
        writeUInt32BE(0x00D00BEE, to: &data, at: 0)
        writeUInt32BE(count, to: &data, at: 8)
        writeUInt32BE(itemSize, to: &data, at: 16)
        return data
    }

    private func fixedCString(_ string: String, length: Int) -> Data {
        var data = Data(string.utf8.prefix(length))
        if data.count < length { data.append(Data(repeating: 0, count: length - data.count)) }
        return data
    }

    private func bigEndian(_ value: UInt32) -> Data {
        Data([UInt8((value >> 24) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)])
    }

    private func littleEndian(_ value: UInt32) -> Data {
        Data([UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF)])
    }

    private func writeUInt16BE(_ value: UInt16, to data: inout Data, at offset: Int) {
        data[offset] = UInt8((value >> 8) & 0xFF)
        data[offset + 1] = UInt8(value & 0xFF)
    }

    private func writeUInt32BE(_ value: UInt32, to data: inout Data, at offset: Int) {
        data[offset] = UInt8((value >> 24) & 0xFF)
        data[offset + 1] = UInt8((value >> 16) & 0xFF)
        data[offset + 2] = UInt8((value >> 8) & 0xFF)
        data[offset + 3] = UInt8(value & 0xFF)
    }

    private func writeInt32BE(_ value: Int32, to data: inout Data, at offset: Int) {
        writeUInt32BE(UInt32(bitPattern: value), to: &data, at: offset)
    }

    private func writeDoubleBE(_ value: Double, to data: inout Data, at offset: Int) {
        let bits = value.bitPattern
        for index in 0..<8 { data[offset + index] = UInt8((bits >> UInt64((7 - index) * 8)) & 0xFF) }
    }
}
