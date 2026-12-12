import SwiftUI

struct ProjectPackageExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let projectName: String
    let onExport: (Bool) -> Void
    @State private var includeMedia = true

    var body: some View {
        NavigationView {
            Form {
                Section("Package contents") {
                    Toggle("Include imported media", isOn: $includeMedia)
                    Text(includeMedia
                         ? "The project, compositions and imported source files will be packaged together."
                         : "Only the project structure and editable layers will be included. Media layers will be omitted.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Project file format") {
                    Label("No password required", systemImage: "checkmark.shield")
                    Text("Astra stores project data in a compact, reversible encoded format. This is not encryption and does not prevent someone from reverse engineering or extracting the contents.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Export Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Export") {
                        onExport(includeMedia)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ProjectPackageImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let project: EditorProject
    let packagedMediaCount: Int
    let onImport: () -> Void

    private var allLayers: [TimelineLayer] {
        project.compositions.flatMap(\.layers)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    overviewCard
                    detailsSection("PROJECT INFORMATION") {
                        detailRow("Project name", project.name)
                        detailRow("Resolution", "\(project.width) × \(project.height)")
                        detailRow("Frame rate", "\(project.frameRate) FPS")
                        detailRow("Compositions", "\(project.compositions.count)")
                        detailRow("Media files", "\(packagedMediaCount) included")
                    }
                    if project.media.isEmpty || packagedMediaCount == 0 {
                        HStack(alignment: .top, spacing: 11) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(AstraTheme.accent)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("No media included")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(AstraTheme.primaryText)
                                Text("You can add media after importing. Select the empty media layer and choose Replace to pick a source file.")
                                    .font(.system(size: 10))
                                    .foregroundStyle(AstraTheme.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                        .overlay(RoundedRectangle(cornerRadius: 13).stroke(AstraTheme.separator, lineWidth: 1))
                    }
                    Text("Only the project structure and included media will be imported.")
                        .font(.system(size: 10))
                        .foregroundStyle(AstraTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            }
            .background(AstraTheme.background)
            .navigationTitle("Inspect Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        onImport()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .tint(AstraTheme.accent)
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(project.name).font(.system(size: 19, weight: .bold)).foregroundStyle(AstraTheme.primaryText)
            Text("\(project.width) × \(project.height) · \(project.frameRate) FPS · \(project.compositions.count) compositions")
                .font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(AstraTheme.secondaryText)
            HStack(spacing: 8) {
                countPill("\(allLayers.count) layers")
                countPill("\(project.media.count) assets")
                countPill("\(packagedMediaCount) media files")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func layerCard(_ layer: TimelineLayer) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(layer.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
                Spacer()
                Text(layer.source.rawValue.uppercased())
                    .font(.system(size: 8, weight: .bold)).foregroundStyle(AstraTheme.accent)
            }
            ForEach(Array(layerProperties(layer).enumerated()), id: \.offset) { item in
                detailRow(item.element.0, item.element.1)
            }
        }
        .padding(9)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 9))
    }

    private func layerProperties(_ layer: TimelineLayer) -> [(String, String)] {
        let t = layer.transform
        var rows: [(String, String)] = [
            ("Layer ID", layer.id.uuidString),
            ("Track index", "\(layer.trackIndex)"),
            ("Start / duration / end", "\(layer.startFrame) / \(layer.durationFrames) / \(layer.endFrame) frames"),
            ("Visibility / locked / solo / shy", "\(layer.isVisible) / \(layer.isLocked) / \(layer.isSolo ?? false) / \(layer.isShy ?? false)"),
            ("Transform anchor", "\(t.anchorX), \(t.anchorY)"),
            ("Transform position", "\(t.positionX), \(t.positionY)"),
            ("Transform scale", "\(t.scaleX)%, \(t.scaleY)%"),
            ("Rotation / opacity", "\(t.rotation)° / \(t.opacity)%"),
            ("Skew", "\(t.skewX)°, \(t.skewY)°"),
            ("Blend mode", layer.blendMode?.title ?? "Normal"),
            ("Keyframes", "\(layer.keyframes.count)"),
            ("Keyframe records", String(describing: layer.keyframes)),
            ("Time-remap keyframes", "\(layer.timeRemapKeyframes?.count ?? 0)"),
            ("Time-remap records", String(describing: layer.timeRemapKeyframes ?? [])),
            ("Time-remap interpolation", layer.timeRemapInterpolation?.rawValue ?? "None"),
            ("Clips", "\(layer.clips.count)"),
            ("Clip records", String(describing: layer.clips)),
            ("Text animators", "\(layer.textAnimators?.count ?? 0)"),
            ("Text animator records", String(describing: layer.textAnimators ?? [])),
            ("Built-in effects", String(describing: layer.effects ?? [])),
            ("Package effects", String(describing: layer.packageEffects ?? [])),
            ("Audio settings", layer.audioSettings.map { String(describing: $0) } ?? "None"),
            ("Shape properties", layer.shape.map { String(describing: $0) } ?? "None"),
            ("Text content", layer.text ?? "None"),
            ("Text style", layer.textStyle.map { String(describing: $0) } ?? "None"),
            ("Parent layer", layer.parentLayerID?.uuidString ?? "None"),
            ("Matte source / mode", "\(layer.matteSourceLayerID?.uuidString ?? "None") / \(layer.matteMode.map { String(describing: $0) } ?? "None")"),
            ("Precomposition", layer.precompositionID?.uuidString ?? "None"),
            ("Source media", layer.sourceMediaID?.uuidString ?? "None"),
            ("Border", layer.border.map { String(describing: $0) } ?? "None"),
            ("Shadow", layer.shadow.map { String(describing: $0) } ?? "None")
        ]
        rows.append(("Keyframe data", layer.keyframes.map { "frame \($0.frame): \($0.property)=\($0.values)" }.joined(separator: "; ").ifEmpty("None")))
        return rows
    }

    private func detailsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.system(size: 9, weight: .bold)).tracking(1.1).foregroundStyle(AstraTheme.accent)
            VStack(alignment: .leading, spacing: 7, content: content)
        }
        .padding(12)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(AstraTheme.separator, lineWidth: 1))
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(AstraTheme.secondaryText)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(AstraTheme.primaryText).multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }

    private func countPill(_ value: String) -> some View {
        Text(value).font(.system(size: 8, weight: .semibold)).foregroundStyle(AstraTheme.accent)
            .padding(.horizontal, 7).padding(.vertical, 5)
            .background(AstraTheme.accent.opacity(0.1), in: Capsule())
    }

    private func durationLabel(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "Unknown" }
        return String(format: "%.2f s", seconds)
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
