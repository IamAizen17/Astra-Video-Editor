import SwiftUI
import UniformTypeIdentifiers

struct AEPParserLabView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showingFileImporter = false
    @State private var showingReportExporter = false
    @State private var isParsing = false
    @State private var report: AEPProjectSnapshot?
    @State private var reportDocument: AEPReportDocument?
    @State private var sourceFileName = ""
    @State private var errorMessage: String?
    @State private var expandedChunkIDs: Set<Int> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    header
                    if isParsing {
                        ProgressView("Reading and decoding AEP project…")
                            .frame(maxWidth: .infinity)
                            .padding(28)
                            .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                    } else if let report {
                        summary(report)
                        projectItems(report)
                        effectDefinitions(report)
                        textDocuments(report)
                        markerNames(report)
                        diagnostics(report)
                        chunkTree(report)
                    } else {
                        emptyState
                    }
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.red)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(16)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .background(AstraTheme.background)
            .navigationTitle("AEP Parser Lab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    if report != nil {
                        Button(action: exportReport) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Export parser report")
                        .disabled(isParsing)
                    }
                    Button("Open AEP") { showingFileImporter = true }
                        .fontWeight(.semibold)
                        .disabled(isParsing)
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [UTType(filenameExtension: "aep", conformingTo: .data) ?? .data],
                allowsMultipleSelection: false,
                onCompletion: handleFileSelection
            )
            .fileExporter(
                isPresented: $showingReportExporter,
                document: reportDocument,
                contentType: .json,
                defaultFilename: reportFileName
            ) { result in
                if case .failure(let error) = result {
                    errorMessage = "Unable to export parser report: \(error.localizedDescription)"
                }
            }
        }
        .tint(AstraTheme.accent)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("AFTER EFFECTS PROJECT INSPECTOR", systemImage: "waveform.path.ecg.rectangle")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(AstraTheme.accent)
            Text("Inspect the project structure")
                .font(.system(size: 23, weight: .bold, design: .rounded))
                .foregroundStyle(AstraTheme.primaryText)
            Text("Read-only RIFX parsing. Unknown chunks and original payload bytes remain available for diagnostics. Imported expressions and third-party plugins are never executed or loaded.")
                .font(.system(size: 11))
                .foregroundStyle(AstraTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if !sourceFileName.isEmpty {
                Text(sourceFileName)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(AstraTheme.subtleText)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.viewfinder")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(AstraTheme.accent)
            Text("No AEP project loaded")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AstraTheme.primaryText)
            Text("Open an .aep file to inspect its container, compositions, layers, properties, keyframes and unsupported records.")
                .font(.system(size: 11))
                .foregroundStyle(AstraTheme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            Button("Choose AEP File") { showingFileImporter = true }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AstraTheme.background)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(AstraTheme.accent, in: Capsule())
                .padding(.top, 5)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .background(AstraTheme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
    }

    private func summary(_ value: AEPProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("CONTAINER SUMMARY")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                metric("Project items", "\(value.items.count)")
                metric("Compositions", "\(value.compositionCount)")
                metric("Layers", "\(value.layerCount)")
                metric("Footage", "\(value.footageCount)")
                metric("Property nodes", "\(value.propertyCount)")
                metric("Chunk records", "\(value.chunkCount)")
                metric("Effect definitions", "\(value.effectDefinitionCount)")
                metric("Effect groups", "\(value.effectInstanceGroupCount)")
                metric("Text documents", "\(value.textDocumentCount)")
            }
            detail("RIFX form", value.form)
            detail("File size", ByteCountFormatter.string(fromByteCount: Int64(value.fileSize), countStyle: .file))
            detail("LIST records", "\(value.listCount)")
            detail("Marker records", "\(value.markerRecordCount)")
            detail("Trailing bytes", "\(value.trailingDataLength)")
        }
        .padding(13)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func projectItems(_ value: AEPProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("PROJECT ITEMS")
            if value.items.isEmpty {
                Text("No recognized Item records were found in this file variant.")
                    .font(.system(size: 11))
                    .foregroundStyle(AstraTheme.secondaryText)
            } else {
                ForEach(value.items, id: \.sourceChunkIndex) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 7) {
                            Image(systemName: item.type == "composition" ? "rectangle.on.rectangle" : item.type == "footage" ? "film" : "folder")
                                .foregroundStyle(AstraTheme.accent)
                            Text(item.name ?? "Unnamed item")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(AstraTheme.primaryText)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(item.type.uppercased())
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(AstraTheme.secondaryText)
                        }
                        if let composition = item.composition {
                            detail("Dimensions", "\(composition.width ?? 0) × \(composition.height ?? 0)")
                            detail("Frame rate", composition.frameRate.map { String(format: "%.4g FPS", $0) } ?? "Unknown")
                            detail("Duration", composition.durationSeconds.map { String(format: "%.3f s", $0) } ?? "Unknown")
                            detail("Ticks", "\(composition.ticksPerSecond ?? 0) / second · \(composition.ticksPerFrame ?? 0) / frame")
                        }
                        if let footage = item.footage {
                            detail("Source dimensions", "\(footage.width ?? 0) × \(footage.height ?? 0)")
                            detail("Source spec", "\(footage.sourceSpecBytes.count) bytes")
                        }
                        ForEach(item.layers) { layer in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Image(systemName: "rectangle.3.group").foregroundStyle(AstraTheme.subtleText)
                                    Text(layer.name ?? "Layer \(layer.id)")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(AstraTheme.primaryText)
                                    Spacer()
                                    Text(layer.layerType)
                                        .font(.system(size: 9))
                                        .foregroundStyle(AstraTheme.secondaryText)
                                }
                                if let input = layer.inPointSeconds, let output = layer.outPointSeconds {
                                    Text(String(format: "In %.3f s · Out %.3f s · %d properties", input, output, layer.properties.count))
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundStyle(AstraTheme.subtleText)
                                }
                                if let quality = layer.qualityCode { detail("Quality code", String(quality)) }
                                if let blend = layer.blendModeCode { detail("Blend-like code (unverified)", String(blend)) }
                                if let flags = layer.flags {
                                    detail("Raw flags", String(format: "0x%08X", flags))
                                }
                                ForEach(layer.flagInterpretations) { flag in
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                                            Text(flag.name).font(.system(size: 8, weight: .medium, design: .monospaced))
                                            Spacer()
                                            Text(flag.confidence).font(.system(size: 8)).foregroundStyle(AstraTheme.subtleText)
                                        }
                                        Text(flag.description).font(.system(size: 8)).foregroundStyle(AstraTheme.secondaryText)
                                    }
                                }
                                if let ascii = layer.layerASCII64, !ascii.isEmpty { detail("Layer tag", ascii) }
                                if !layer.unresolvedWords.isEmpty {
                                    let words = layer.unresolvedWords.keys.sorted().compactMap { key in
                                        layer.unresolvedWords[key].map { "\(key)=\($0)" }
                                    }.joined(separator: ", ")
                                    detail("Unresolved words", words)
                                }
                                if let unknownFlags = layer.unmappedFlagBits, unknownFlags != 0 {
                                    detail("Unmapped flags", String(format: "0x%08X", unknownFlags))
                                }
                                ForEach(layer.properties) { property in
                                    AEPPropertyTreeRow(property: property)
                                }
                            }
                            .padding(.leading, 13)
                        }
                    }
                    .padding(10)
                    .background(AstraTheme.elevated.opacity(0.65), in: RoundedRectangle(cornerRadius: 9))
                }
            }
        }
        .padding(13)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func effectDefinitions(_ value: AEPProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("EFFECT PARAMETER TABLES · \(value.effectDefinitions.count)")
            ForEach(value.effectDefinitions) { definition in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Parameter table #\(definition.id)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AstraTheme.primaryText)
                        Spacer()
                        Text("\(definition.parameters.count) decoded")
                            .font(.system(size: 8))
                            .foregroundStyle(AstraTheme.secondaryText)
                    }
                    if let declared = definition.declaredParameterCount {
                        detail("Declared parameter count", String(declared))
                    }
                    ForEach(definition.parameters) { parameter in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(parameter.name ?? parameter.matchName ?? "Unnamed parameter")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(AstraTheme.primaryText)
                            HStack {
                                Text(parameter.matchName ?? "No match name")
                                Spacer()
                                Text(parameter.parameterTypeName)
                            }
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(AstraTheme.secondaryText)
                        }
                        .padding(8)
                        .background(AstraTheme.elevated, in: RoundedRectangle(cornerRadius: 8))
                    }
                    if !definition.unknownChunkIndices.isEmpty {
                        Text("\(definition.unknownChunkIndices.count) additional record(s) retained")
                            .font(.system(size: 8))
                            .foregroundStyle(AstraTheme.subtleText)
                    }
                }
                .padding(10)
                .background(AstraTheme.elevated.opacity(0.5), in: RoundedRectangle(cornerRadius: 9))
            }
            if value.effectDefinitions.isEmpty {
                Text("No parT effect parameter tables were found.")
                    .font(.system(size: 10))
                    .foregroundStyle(AstraTheme.secondaryText)
            }
        }
        .padding(13)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func textDocuments(_ value: AEPProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("TEXT DOCUMENTS · \(value.textDocuments.count)")
            ForEach(value.textDocuments) { document in
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Text document #\(document.id)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AstraTheme.primaryText)
                        Spacer()
                        Text("\(document.rawByteCount) B")
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(AstraTheme.secondaryText)
                    }
                    Text(document.text ?? "No text string found")
                        .font(.system(size: 11))
                        .foregroundStyle(AstraTheme.primaryText)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !document.fonts.isEmpty {
                        detail("Fonts", document.fonts.joined(separator: ", "))
                    }
                    ForEach(Array(document.characterRuns.enumerated()), id: \.offset) { index, run in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Character run \(index + 1) · \(run.length.map { String(format: "%.0f chars", $0) } ?? "length unknown")")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(AstraTheme.primaryText)
                            detail("Font", run.font ?? "Unknown")
                            detail("Size / tracking", "\(run.fontSize.map { String(format: "%.3g", $0) } ?? "?") / \(run.tracking.map { String(format: "%.3g", $0) } ?? "?")")
                            if !run.unmappedKeys.isEmpty {
                                Text("Unmapped character keys: \(run.unmappedKeys.joined(separator: ", "))")
                                    .font(.system(size: 8, design: .monospaced))
                                    .foregroundStyle(AstraTheme.subtleText)
                            }
                        }
                        .padding(8)
                        .background(AstraTheme.elevated, in: RoundedRectangle(cornerRadius: 8))
                    }
                    Text("\(document.paragraphRuns.count) paragraph run(s) · \(document.characterRuns.count) character run(s) · \(document.remainingTokenCount) trailing token(s)")
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundStyle(AstraTheme.secondaryText)
                    Text(document.status)
                        .font(.system(size: 8))
                        .foregroundStyle(AstraTheme.subtleText)
                }
                .padding(10)
                .background(AstraTheme.elevated.opacity(0.5), in: RoundedRectangle(cornerRadius: 9))
            }
            if value.textDocuments.isEmpty {
                Text("No btdk text documents were found.")
                    .font(.system(size: 10))
                    .foregroundStyle(AstraTheme.secondaryText)
            }
        }
        .padding(13)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func markerNames(_ value: AEPProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("MARKER NAME RECORDS · \(value.markerNameRecords.count)")
            ForEach(value.markerNameRecords) { marker in
                VStack(alignment: .leading, spacing: 5) {
                    if let comment = marker.comment, !comment.isEmpty {
                        Text(comment)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AstraTheme.primaryText)
                    } else {
                        Text("Marker record #\(marker.id)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AstraTheme.primaryText)
                    }
                    ForEach(Array(marker.textSlots.enumerated()), id: \.offset) { index, slot in
                        if let slot, !slot.isEmpty {
                            detail("Text slot \(index + 1)", slot)
                        }
                    }
                    if let header = marker.headerBytes {
                        detail("NmHd bytes", "\(header.count)")
                    }
                }
                .padding(10)
                .background(AstraTheme.elevated.opacity(0.5), in: RoundedRectangle(cornerRadius: 9))
            }
            if value.markerNameRecords.isEmpty {
                Text("No Nmrd marker-name records were found.")
                    .font(.system(size: 10))
                    .foregroundStyle(AstraTheme.secondaryText)
            }
        }
        .padding(13)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func diagnostics(_ value: AEPProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("DIAGNOSTICS · \(value.diagnostics.count)")
            if value.diagnostics.isEmpty {
                Label("No structural diagnostics", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AstraTheme.accent)
            } else {
                ForEach(Array(value.diagnostics.enumerated()), id: \.offset) { _, message in
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                        Text(message)
                            .font(.system(size: 10))
                            .foregroundStyle(AstraTheme.secondaryText)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .padding(13)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func chunkTree(_ value: AEPProjectSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("CHUNK TREE · \(value.chunks.count) RECORDS")
            Text("Expand records to inspect nesting, byte offsets, declared lengths and parser status. Unknown records remain in the original byte buffer.")
                .font(.system(size: 10))
                .foregroundStyle(AstraTheme.secondaryText)
            ForEach(value.chunks.filter { $0.parentIndex == nil }) { chunk in
                AEPChunkTreeRow(chunk: chunk, chunks: value.chunks, expandedIDs: $expandedChunkIDs)
            }
        }
        .padding(13)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .tracking(1.1)
            .foregroundStyle(AstraTheme.accent)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(AstraTheme.primaryText)
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(AstraTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(AstraTheme.elevated, in: RoundedRectangle(cornerRadius: 9))
    }

    private func detail(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(AstraTheme.secondaryText)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(AstraTheme.primaryText).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
    }

    private var reportFileName: String {
        let base = (sourceFileName as NSString).deletingPathExtension
        return (base.isEmpty ? "AEP-Parser-Report" : base + "-parser-report") + ".json"
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            errorMessage = "Unable to open AEP file: \(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            sourceFileName = url.lastPathComponent
            errorMessage = nil
            report = nil
            isParsing = true
            Task { @MainActor in
                do {
                    let decoded = try await Task.detached(priority: .userInitiated) {
                        let hasSecurityScope = url.startAccessingSecurityScopedResource()
                        defer {
                            if hasSecurityScope { url.stopAccessingSecurityScopedResource() }
                        }
                        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                        guard values.isRegularFile == true, let fileSize = values.fileSize, fileSize > 0 else {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                        let maximumSize = AEPParserLimits().maximumFileSize
                        guard fileSize <= maximumSize else {
                            throw AEPParserError.fileTooLarge(actual: fileSize, maximum: maximumSize)
                        }
                        let data = try MediaImporter.readCoordinatedData(from: url)
                        return try AEPParser.parse(data)
                    }.value
                    report = decoded
                    expandedChunkIDs = Set(decoded.chunks.filter { $0.parentIndex == nil }.map(\.index))
                } catch {
                    errorMessage = error.localizedDescription
                }
                isParsing = false
            }
        }
    }

    private func exportReport() {
        guard let report else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            reportDocument = AEPReportDocument(data: try encoder.encode(report))
            showingReportExporter = true
            errorMessage = nil
        } catch {
            errorMessage = "Unable to encode parser report: \(error.localizedDescription)"
        }
    }
}

private struct AEPPropertyTreeRow: View {
    let property: AEPPropertyNode

    var body: some View {
        DisclosureGroup {
            if let raw = property.staticValueBytes {
                let decoded = property.staticValueNumbers.map { $0.map { String(format: "%.5g", $0) }.joined(separator: ", ") }
                    ?? property.staticValueUInt32Words.map { $0.map { String($0) }.joined(separator: ", ") }
                Text(decoded.map { "Candidate value: \($0)" } ?? "Raw static value: \(raw.count) bytes")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(AstraTheme.secondaryText)
                    .textSelection(.enabled)
            }
            if !property.keyframes.isEmpty {
                let layouts = Array(Set(property.keyframes.map(\.layout))).sorted().joined(separator: ", ")
                Text("\(property.keyframes.count) keyframes · \(layouts)")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(AstraTheme.secondaryText)
                ForEach(property.keyframes.prefix(4), id: \.index) { frame in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("KF \(frame.index) · \(frame.timeTicks ?? 0) ticks · \(frame.values.map { String(format: "%.4g", $0) }.joined(separator: ", "))")
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(AstraTheme.primaryText)
                        Text(frame.layoutStatus)
                            .font(.system(size: 8))
                            .foregroundStyle(AstraTheme.subtleText)
                        if let distance = frame.spatialDistanceToNext {
                            Text("Spatial slot0: \(frame.spatialSlot0.map { String(format: "%.4g", $0) } ?? "?") · distance: \(String(format: "%.4g", distance))")
                                .font(.system(size: 8, design: .monospaced))
                                .foregroundStyle(AstraTheme.secondaryText)
                        }
                        if frame.influenceValuesValid == false {
                            Text("Influence value outside observed 0…1 range")
                                .font(.system(size: 8))
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
            if !property.unknownChunkIndices.isEmpty {
                Text("\(property.unknownChunkIndices.count) unknown child record(s) retained")
                    .font(.system(size: 8))
                    .foregroundStyle(AstraTheme.subtleText)
            }
            ForEach(property.children) { child in
                AEPPropertyTreeRow(property: child)
                    .padding(.leading, 8)
            }
        } label: {
            HStack(spacing: 6) {
                Text(property.matchName ?? property.kind)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(AstraTheme.primaryText)
                    .lineLimit(1)
                if let displayName = property.displayName {
                    Text(displayName)
                        .font(.system(size: 8))
                        .foregroundStyle(AstraTheme.secondaryText)
                        .lineLimit(1)
                }
                if property.displayNameLengthValid == false {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(.orange)
                }
                Spacer(minLength: 3)
                if !property.keyframes.isEmpty {
                    Text("\(property.keyframes.count) KF")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundStyle(AstraTheme.accent)
                }
            }
        }
        .font(.system(size: 9))
        .tint(AstraTheme.accent)
        .disabled(property.children.isEmpty && property.keyframes.isEmpty && property.staticValueBytes == nil && property.unknownChunkIndices.isEmpty)
    }
}

private struct AEPChunkTreeRow: View {
    let chunk: AEPChunk
    let chunks: [AEPChunk]
    @Binding var expandedIDs: Set<Int>

    var body: some View {
        DisclosureGroup(isExpanded: Binding(
            get: { expandedIDs.contains(chunk.index) },
            set: { expanded in
                if expanded { expandedIDs.insert(chunk.index) }
                else { expandedIDs.remove(chunk.index) }
            }
        )) {
            ForEach(chunk.children, id: \.self) { index in
                if chunks.indices.contains(index) {
                    AEPChunkTreeRow(chunk: chunks[index], chunks: chunks, expandedIDs: $expandedIDs)
                        .padding(.leading, 8)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(chunk.listType.map { "LIST · \($0)" } ?? chunk.identifier)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(chunk.status == .valid ? AstraTheme.primaryText : .orange)
                    .lineLimit(1)
                Spacer(minLength: 3)
                Text("0x\(String(chunk.headerOffset, radix: 16))")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(AstraTheme.subtleText)
                Text("\(chunk.actualLength) B")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(AstraTheme.secondaryText)
            }
            .contentShape(Rectangle())
        }
        .font(.system(size: 10))
        .tint(AstraTheme.accent)
        .disabled(chunk.children.isEmpty)
    }
}

private struct AEPReportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
