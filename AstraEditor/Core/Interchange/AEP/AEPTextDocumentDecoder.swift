import Foundation

struct AEPTextParagraphRun: Codable {
    let length: Double?
    let justificationCode: Int?
    let justification: String?
}

struct AEPTextCharacterRun: Codable {
    let length: Double?
    let fontIndex: Int?
    let font: String?
    let fontSize: Double?
    let fauxBold: Bool?
    let fauxItalic: Bool?
    let autoLeading: Bool?
    let leading: Double?
    let horizontalScale: Double?
    let verticalScale: Double?
    let tracking: Double?
    let fillARGB: [Double]?
    let strokeARGB: [Double]?
    let unmappedKeys: [String]
}

struct AEPTextDocumentSummary: Codable, Identifiable {
    let id: Int
    let text: String?
    let fonts: [String]
    let paragraphRuns: [AEPTextParagraphRun]
    let characterRuns: [AEPTextCharacterRun]
    let remainingTokenCount: Int
    let rawByteCount: Int
    let status: String
}

private indirect enum AEPTextValue {
    case dictionary([String: AEPTextValue])
    case array([AEPTextValue])
    case string(String)
    case integer(Int64)
    case number(Double)
    case boolean(Bool)
    case name(String)
    case token(String)

    var stringValue: String? {
        if case let .string(value) = self { return value }
        if case let .name(value) = self { return value }
        return nil
    }

    var numberValue: Double? {
        switch self {
        case let .integer(value): return Double(value)
        case let .number(value): return value
        default: return nil
        }
    }

    var integerValue: Int? {
        guard let number = numberValue, number.isFinite, number.rounded(.towardZero) == number,
              number >= Double(Int.min), number <= Double(Int.max) else { return nil }
        return Int(number)
    }

    var booleanValue: Bool? {
        if case let .boolean(value) = self { return value }
        return nil
    }

    var dictionaryValue: [String: AEPTextValue]? {
        if case let .dictionary(value) = self { return value }
        return nil
    }

    var arrayValue: [AEPTextValue]? {
        if case let .array(value) = self { return value }
        return nil
    }
}

private struct AEPPostScriptParser {
    enum ParseError: Error, LocalizedError {
        case inputTooLarge
        case tooManyTokens
        case unexpectedEnd
        case expectedKey
        case depthLimit

        var errorDescription: String? {
            switch self {
            case .inputTooLarge: return "Text-document payload exceeds the parser limit."
            case .tooManyTokens: return "Text-document token count exceeds the parser limit."
            case .unexpectedEnd: return "Text-document payload ended unexpectedly."
            case .expectedKey: return "Expected a slash-prefixed dictionary key."
            case .depthLimit: return "Text-document nesting exceeds the parser limit."
            }
        }
    }

    private let bytes: [UInt8]
    private let maximumDepth: Int
    private let maximumTokens: Int
    private var tokens: [[UInt8]] = []
    private var position = 0

    init(data: Data, maximumDepth: Int = 64, maximumTokens: Int = 250_000) throws {
        guard data.count <= 8 * 1024 * 1024 else { throw ParseError.inputTooLarge }
        self.bytes = Array(data)
        self.maximumDepth = maximumDepth
        self.maximumTokens = maximumTokens
    }

    mutating func parse() throws -> ([String: AEPTextValue], Int) {
        tokenize()
        guard tokens.count <= maximumTokens else { throw ParseError.tooManyTokens }
        var root: [String: AEPTextValue] = [:]
        while position < tokens.count {
            let token = tokens[position]
            guard token.first == 0x2F else { break }
            position += 1
            let key = latin1(Array(token.dropFirst()))
            root[key] = try parseValue(depth: 1)
        }
        return (root, tokens.count - position)
    }

    private mutating func tokenize() {
        let delimiters: Set<UInt8> = [9, 10, 12, 13, 32, 0x3C, 0x3E, 0x5B, 0x5D, 0x28, 0x29, 0x2F]
        var cursor = 0
        while cursor < bytes.count {
            if [9, 10, 12, 13, 32].contains(bytes[cursor]) { cursor += 1; continue }
            let start = cursor
            if bytes[cursor] == 0x3C, cursor + 1 < bytes.count, bytes[cursor + 1] == 0x3C {
                cursor += 2
            } else if bytes[cursor] == 0x3E, cursor + 1 < bytes.count, bytes[cursor + 1] == 0x3E {
                cursor += 2
            } else if [0x5B, 0x5D].contains(bytes[cursor]) {
                cursor += 1
            } else if bytes[cursor] == 0x2F {
                cursor += 1
                while cursor < bytes.count && !delimiters.contains(bytes[cursor]) { cursor += 1 }
            } else if bytes[cursor] == 0x28 {
                cursor += 1
                while cursor < bytes.count {
                    if bytes[cursor] == 0x5C {
                        cursor = min(bytes.count, cursor + 2)
                    } else if bytes[cursor] == 0x29 {
                        cursor += 1
                        break
                    } else {
                        cursor += 1
                    }
                }
            } else {
                cursor += 1
                while cursor < bytes.count && !delimiters.contains(bytes[cursor]) { cursor += 1 }
            }
            tokens.append(Array(bytes[start..<cursor]))
            if tokens.count > maximumTokens { return }
        }
    }

    private mutating func parseValue(depth: Int) throws -> AEPTextValue {
        guard depth <= maximumDepth else { throw ParseError.depthLimit }
        guard position < tokens.count else { throw ParseError.unexpectedEnd }
        let token = tokens[position]
        position += 1

        if token == Array("<<".utf8) {
            var dictionary: [String: AEPTextValue] = [:]
            while position < tokens.count && tokens[position] != Array(">>".utf8) {
                let keyToken = tokens[position]
                position += 1
                guard keyToken.first == 0x2F else { throw ParseError.expectedKey }
                let key = latin1(Array(keyToken.dropFirst()))
                dictionary[key] = try parseValue(depth: depth + 1)
            }
            if position < tokens.count { position += 1 }
            return .dictionary(dictionary)
        }
        if token == [0x5B] {
            var values: [AEPTextValue] = []
            while position < tokens.count && tokens[position] != [0x5D] {
                values.append(try parseValue(depth: depth + 1))
            }
            if position < tokens.count { position += 1 }
            return .array(values)
        }
        if token.first == 0x28 {
            guard token.count >= 2, token.last == 0x29 else { throw ParseError.unexpectedEnd }
            return .string(decodeStringToken(token))
        }
        if token.first == 0x2F { return .name(latin1(Array(token.dropFirst()))) }
        if token == Array("true".utf8) { return .boolean(true) }
        if token == Array("false".utf8) { return .boolean(false) }

        let value = String(decoding: token, as: UTF8.self)
        if let integer = Int64(value) { return .integer(integer) }
        if let number = Double(value), number.isFinite { return .number(number) }
        return .token(latin1(token))
    }

    private func decodeStringToken(_ token: [UInt8]) -> String {
        guard token.count >= 2 else { return "" }
        let input = Array(token[1..<(token.count - 1)])
        var output: [UInt8] = []
        var index = 0
        while index < input.count {
            let byte = input[index]
            if byte != 0x5C || index + 1 >= input.count {
                output.append(byte)
                index += 1
                continue
            }
            let escaped = input[index + 1]
            let replacements: [UInt8: UInt8] = [0x6E: 10, 0x72: 13, 0x74: 9, 0x62: 8, 0x66: 12]
            if let replacement = replacements[escaped] {
                output.append(replacement)
                index += 2
            } else if (0x30...0x37).contains(escaped) {
                var cursor = index + 1
                var value = 0
                var digits = 0
                while cursor < input.count && digits < 3 && (0x30...0x37).contains(input[cursor]) {
                    value = value * 8 + Int(input[cursor] - 0x30)
                    cursor += 1
                    digits += 1
                }
                output.append(UInt8(value & 0xFF))
                index = cursor
            } else {
                output.append(escaped)
                index += 2
            }
        }

        if output.count >= 2, output[0] == 0xFE, output[1] == 0xFF {
            let body = Data(output.dropFirst(2))
            if body.count % 2 == 0, let decoded = String(data: body, encoding: .utf16BigEndian) { return decoded }
        }
        return latin1(output)
    }

    private func latin1(_ bytes: [UInt8]) -> String {
        String(bytes: bytes, encoding: .isoLatin1) ?? String(decoding: bytes, as: UTF8.self)
    }
}

struct AEPTextDocumentDecoder {
    private static let characterKeys: [String: String] = [
        "0": "fontIndex", "1": "fontSize", "2": "fauxBold", "3": "fauxItalic",
        "4": "autoLeading", "5": "leading", "6": "horizontalScale", "7": "verticalScale", "8": "tracking"
    ]

    static func decode(_ listPayload: Data, chunkIndex: Int) throws -> AEPTextDocumentSummary {
        guard listPayload.count >= 4, AEPContainerReader.ascii(listPayload, 0, 4) == "btdk" else {
            throw AEPPostScriptParser.ParseError.unexpectedEnd
        }
        var parser = try AEPPostScriptParser(data: Data(listPayload.dropFirst(4)))
        let (root, remaining) = try parser.parse()
        let rootValue = AEPTextValue.dictionary(root)
        let fonts = value(at: rootValue, path: ["0", "1", "0"])?.arrayValue?.map { font in
            value(at: font, path: ["0", "0", "0"])?.stringValue ?? ""
        } ?? []
        let body = value(at: rootValue, path: ["1", "1"])?.arrayValue?.first
        let text = value(at: body, path: ["0", "0"])?.stringValue

        let paragraphRuns: [AEPTextParagraphRun] = value(at: body, path: ["0", "5", "0"])?.arrayValue?.map { run in
            let paragraph = value(at: run, path: ["0", "0", "5"])
            let code = value(at: paragraph, path: ["0"])?.integerValue
            return AEPTextParagraphRun(
                length: value(at: run, path: ["1"])?.numberValue,
                justificationCode: code,
                justification: code.flatMap { [0: "left", 1: "right", 2: "center"][$0] }
            )
        } ?? []

        let characterRuns: [AEPTextCharacterRun] = value(at: body, path: ["0", "6", "0"])?.arrayValue?.map { run in
            let character = value(at: run, path: ["0", "0", "6"])
            let fontIndex = value(at: character, path: ["0"])?.integerValue
            let fill = paint(value(at: character, path: ["53"]))
            let stroke = paint(value(at: character, path: ["54"]))
            let keys = character?.dictionaryValue.map { Array($0.keys) } ?? []
            let mapped = Set(characterKeys.keys).union(["53", "54", "56", "57"])
            return AEPTextCharacterRun(
                length: value(at: run, path: ["1"])?.numberValue,
                fontIndex: fontIndex,
                font: fontIndex.flatMap { fonts.indices.contains($0) ? fonts[$0] : nil },
                fontSize: value(at: character, path: ["1"])?.numberValue,
                fauxBold: value(at: character, path: ["2"])?.booleanValue,
                fauxItalic: value(at: character, path: ["3"])?.booleanValue,
                autoLeading: value(at: character, path: ["4"])?.booleanValue,
                leading: value(at: character, path: ["5"])?.numberValue,
                horizontalScale: value(at: character, path: ["6"])?.numberValue,
                verticalScale: value(at: character, path: ["7"])?.numberValue,
                tracking: value(at: character, path: ["8"])?.numberValue,
                fillARGB: fill,
                strokeARGB: stroke,
                unmappedKeys: keys.filter { !mapped.contains($0) }.sorted()
            )
        } ?? []

        return AEPTextDocumentSummary(
            id: chunkIndex,
            text: text,
            fonts: fonts,
            paragraphRuns: paragraphRuns,
            characterRuns: characterRuns,
            remainingTokenCount: remaining,
            rawByteCount: listPayload.count - 4,
            status: "hypothesis (text layout validated on supplied forensic corpus)"
        )
    }

    private static func value(at root: AEPTextValue?, path: [String]) -> AEPTextValue? {
        var current = root
        for key in path { current = current?.dictionaryValue?[key] }
        return current
    }

    private static func paint(_ paintValue: AEPTextValue?) -> [Double]? {
        value(at: paintValue, path: ["0", "1"])?.arrayValue?.compactMap(\.numberValue)
    }
}
