import SwiftUI

enum EditorTool: String, CaseIterable, Identifiable {
    case select, shape, media, audio, text, elements, captions, presets, threeD, drawing, vector

    var id: String { rawValue }

    var title: String {
        switch self {
        case .select: return "Select"
        case .shape: return "Shapes"
        case .media: return "Media"
        case .audio: return "Audio"
        case .text: return "Text"
        case .elements: return "Elements"
        case .captions: return "Captions"
        case .presets: return "Presets"
        case .threeD: return "3D"
        case .drawing: return "Drawing"
        case .vector: return "Vector"
        }
    }

    var symbol: String {
        switch self {
        case .select: return "cursorarrow"
        case .shape: return "square.on.circle"
        case .media: return "photo"
        case .audio: return "waveform"
        case .text: return "textformat"
        case .elements: return "square.grid.2x2"
        case .captions: return "captions.bubble"
        case .presets: return "square.grid.2x2.fill"
        case .threeD: return "cube"
        case .drawing: return "pencil.tip.crop.circle"
        case .vector: return "point.topleft.down.to.point.bottomright.curvepath"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .captions, .threeD, .drawing: return false
        default: return true
        }
    }
}

struct EditorToolDock: View {
    @Binding var selection: EditorTool
    let onImportMedia: () -> Void
    let onImportPhotosAction: () -> Void
    let onImportPhotos: () -> Void
    let onImportAudio: () -> Void
    let onMore: () -> Void
    let onSelectTool: (EditorTool) -> Void

    private let tools: [EditorTool] = [
        .shape, .media, .audio, .text, .elements, .captions, .presets, .threeD, .drawing, .vector
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(tools) { tool in
                    if !tool.isAvailable {
                        toolButton(tool)
                            .opacity(0.36)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(tool.title), unavailable because its engine is not implemented")
                    } else if tool == .media {
                        Menu {
                            Button { selection = .media; onImportPhotosAction() } label: {
                                Label("Import from Photos", systemImage: "photo.on.rectangle")
                            }
                            Button { selection = .media; onImportMedia() } label: {
                                Label("Import from Files", systemImage: "folder")
                            }
                        } label: {
                            toolButton(tool)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Import Media")
                    } else {
                        Button {
                            selection = tool
                            switch tool {
                            case .audio: onImportAudio()
                            case .vector: onMore()
                            default: onSelectTool(tool)
                            }
                        } label: {
                            toolButton(tool)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tool.title)
                    }
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
        }
        .background(AstraTheme.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(AstraTheme.separator).frame(height: 0.8)
        }
    }

    private func toolButton(_ tool: EditorTool) -> some View {
        VStack(spacing: 3) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: tool.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 24, height: 18)
                if !tool.isAvailable {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 6, weight: .bold))
                        .offset(x: 5, y: -3)
                }
            }
            Text(tool.title)
                .font(.system(size: 7, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(selection == tool ? AstraTheme.accent : AstraTheme.secondaryText)
        .frame(width: 49, height: 48)
        .background(selection == tool ? AstraTheme.accent.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }
}
