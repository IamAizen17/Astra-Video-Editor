import Foundation

enum AEPParserError: Error, LocalizedError, Equatable {
    case fileTooLarge(actual: Int, maximum: Int)
    case truncatedHeader
    case invalidSignature(String)
    case invalidContainerSize
    case maximumChunkCount(Int)
    case maximumDepth(Int)
    case invalidOffset

    var errorDescription: String? {
        switch self {
        case let .fileTooLarge(actual, maximum): return "AEP file is \(actual) bytes; the configured limit is \(maximum) bytes."
        case .truncatedHeader: return "The file is too short to contain a valid RIFX header."
        case let .invalidSignature(value): return "Unsupported AEP signature '\(value)'. Expected RIFX."
        case .invalidContainerSize: return "The RIFX container size is invalid."
        case let .maximumChunkCount(limit): return "The AEP contains more than the allowed \(limit) chunk records."
        case let .maximumDepth(limit): return "The AEP chunk nesting exceeds the allowed depth of \(limit)."
        case .invalidOffset: return "A chunk offset overflowed the input buffer."
        }
    }
}

struct AEPContainerReader {
    private struct Frame {
        var offset: Int
        let end: Int
        let parentIndex: Int?
        let depth: Int
        let path: String
        var order: Int
    }

    private static let opaqueListTypes: Set<String> = ["btdk"]

    static func read(_ data: Data, limits: AEPParserLimits = AEPParserLimits()) throws -> AEPContainer {
        guard data.count <= limits.maximumFileSize else {
            throw AEPParserError.fileTooLarge(actual: data.count, maximum: limits.maximumFileSize)
        }
        guard data.count >= 12 else { throw AEPParserError.truncatedHeader }
        let signature = ascii(data, 0, 4)
        guard signature == "RIFX" else { throw AEPParserError.invalidSignature(signature) }
        guard let declaredSize = uint32BE(data, 4) else { throw AEPParserError.truncatedHeader }
        let form = ascii(data, 8, 4)
        let (declaredEnd, overflow) = Int(declaredSize).addingReportingOverflow(8)
        guard !overflow, declaredEnd >= 12 else { throw AEPParserError.invalidContainerSize }
        let logicalEnd = min(declaredEnd, data.count)
        var diagnostics: [String] = []
        if declaredEnd > data.count {
            diagnostics.append("Declared RIFX end \(declaredEnd) exceeds file length \(data.count); parsing the available bytes only.")
        } else if declaredEnd < data.count {
            diagnostics.append("\(data.count - declaredEnd) trailing byte(s) exist after the declared RIFX body and were preserved.")
        }

        var chunks: [AEPChunk] = []
        var stack = [Frame(offset: 12, end: logicalEnd, parentIndex: nil, depth: 1, path: "RIFX:\(form)", order: 0)]

        while !stack.isEmpty {
            let lastIndex = stack.count - 1
            if stack[lastIndex].offset >= stack[lastIndex].end {
                stack.removeLast()
                continue
            }
            let frame = stack[lastIndex]
            guard frame.depth <= limits.maximumDepth else {
                throw AEPParserError.maximumDepth(limits.maximumDepth)
            }
            let remaining = frame.end - frame.offset
            guard remaining >= 8 else {
                diagnostics.append("Short chunk-header tail of \(remaining) byte(s) at offset \(frame.offset).")
                stack.removeLast()
                continue
            }
            guard chunks.count < limits.maximumChunkCount else {
                throw AEPParserError.maximumChunkCount(limits.maximumChunkCount)
            }
            let offset = frame.offset
            let identifier = ascii(data, offset, 4)
            guard let lengthWord = uint32BE(data, offset + 4) else { throw AEPParserError.invalidOffset }
            let declaredLength = Int(lengthWord)
            let payloadOffset = offset + 8
            let available = frame.end - payloadOffset
            let actualLength = min(declaredLength, max(available, 0))
            let isTruncated = declaredLength > available
            let (payloadEnd, payloadOverflow) = payloadOffset.addingReportingOverflow(declaredLength)
            guard !payloadOverflow else { throw AEPParserError.invalidOffset }
            let paddingLength = !isTruncated && (declaredLength & 1) == 1 && payloadEnd < frame.end ? 1 : 0
            let (nextOffset, nextOverflow) = payloadEnd.addingReportingOverflow(paddingLength)
            guard !nextOverflow else { throw AEPParserError.invalidOffset }

            var listType: String?
            var status: AEPChunkStatus = isTruncated ? .truncated : .valid
            var chunkDiagnostics: [String] = []
            if isTruncated {
                chunkDiagnostics.append("Declared payload length \(declaredLength) exceeds the \(available) available byte(s).")
                diagnostics.append("Truncated \(identifier) chunk at offset \(offset).")
            }
            let index = chunks.count
            let basePath = "\(frame.path)/\(identifier)"
            let path: String
            if (identifier == "LIST" || identifier == "RIFX") && actualLength >= 4 {
                listType = ascii(data, payloadOffset, 4)
                path = "\(basePath):\(listType!)"
                if Self.opaqueListTypes.contains(listType!) {
                    status = .opaque
                    chunkDiagnostics.append("Opaque list payload retained without child traversal.")
                }
            } else {
                path = basePath
                if identifier == "LIST" || identifier == "RIFX" {
                    status = .malformedContainer
                    chunkDiagnostics.append("Container payload is shorter than its four-byte list type.")
                }
            }

            let chunk = AEPChunk(
                index: index,
                identifier: identifier,
                headerOffset: offset,
                payloadOffset: payloadOffset,
                declaredLength: declaredLength,
                actualLength: actualLength,
                paddingLength: paddingLength,
                parentIndex: frame.parentIndex,
                depth: frame.depth,
                order: frame.order,
                listType: listType,
                path: path,
                status: status,
                diagnostics: chunkDiagnostics,
                children: []
            )
            chunks.append(chunk)
            if let parent = frame.parentIndex, chunks.indices.contains(parent) {
                chunks[parent].children.append(index)
            }

            stack[lastIndex].offset = min(nextOffset, frame.end)
            stack[lastIndex].order += 1

            if let listType,
               !Self.opaqueListTypes.contains(listType),
               actualLength >= 4,
               !isTruncated {
                let childStart = payloadOffset + 4
                let childEnd = payloadOffset + actualLength
                if childStart < childEnd {
                    stack.append(Frame(
                        offset: childStart,
                        end: childEnd,
                        parentIndex: index,
                        depth: frame.depth + 1,
                        path: path,
                        order: 0
                    ))
                }
            }
        }

        return AEPContainer(
            data: data,
            form: form,
            declaredSize: declaredSize,
            logicalEnd: logicalEnd,
            chunks: chunks,
            trailingRange: logicalEnd..<data.count,
            diagnostics: diagnostics
        )
    }

    static func uint8(_ data: Data, _ offset: Int) -> UInt8? {
        guard offset >= 0, offset < data.count else { return nil }
        return data[data.startIndex + offset]
    }

    static func uint16BE(_ data: Data, _ offset: Int) -> UInt16? {
        guard offset >= 0, offset <= data.count - 2 else { return nil }
        return (UInt16(data[data.startIndex + offset]) << 8) | UInt16(data[data.startIndex + offset + 1])
    }

    static func uint32BE(_ data: Data, _ offset: Int) -> UInt32? {
        guard offset >= 0, offset <= data.count - 4 else { return nil }
        return (UInt32(data[data.startIndex + offset]) << 24)
            | (UInt32(data[data.startIndex + offset + 1]) << 16)
            | (UInt32(data[data.startIndex + offset + 2]) << 8)
            | UInt32(data[data.startIndex + offset + 3])
    }

    static func int32BE(_ data: Data, _ offset: Int) -> Int32? {
        uint32BE(data, offset).map { Int32(bitPattern: $0) }
    }

    static func uint32LE(_ data: Data, _ offset: Int) -> UInt32? {
        guard offset >= 0, offset <= data.count - 4 else { return nil }
        return UInt32(data[data.startIndex + offset])
            | (UInt32(data[data.startIndex + offset + 1]) << 8)
            | (UInt32(data[data.startIndex + offset + 2]) << 16)
            | (UInt32(data[data.startIndex + offset + 3]) << 24)
    }

    static func float32BE(_ data: Data, _ offset: Int) -> Double? {
        guard let bits = uint32BE(data, offset) else { return nil }
        let value = Float(bitPattern: bits)
        return value.isFinite ? Double(value) : nil
    }

    static func doubleBE(_ data: Data, _ offset: Int) -> Double? {
        guard let bits = uint64BE(data, offset) else { return nil }
        let value = Double(bitPattern: bits)
        return value.isFinite ? value : nil
    }

    static func uint64BE(_ data: Data, _ offset: Int) -> UInt64? {
        guard offset >= 0, offset <= data.count - 8 else { return nil }
        var value: UInt64 = 0
        for index in 0..<8 { value = (value << 8) | UInt64(data[data.startIndex + offset + index]) }
        return value
    }

    static func ascii(_ data: Data, _ offset: Int, _ length: Int) -> String {
        guard offset >= 0, length >= 0, offset <= data.count - length else { return "" }
        return String(decoding: data[(data.startIndex + offset)..<(data.startIndex + offset + length)], as: UTF8.self)
    }
}
