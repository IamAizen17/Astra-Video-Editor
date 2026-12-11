import SwiftUI

struct LayerAppearancePanel: View {
    let onPreviewChange: (TimelineLayerBorder?, TimelineLayerShadow?, TimelineBlendMode, Double) -> Void
    let onCancel: () -> Void
    let onClose: (() -> Void)?
    let onApply: (TimelineLayerBorder?, TimelineLayerShadow?, TimelineBlendMode, Double) -> Void

    @State private var selectedTab = "border"
    @State private var borderEnabled: Bool
    @State private var border: TimelineLayerBorder
    @State private var shadowEnabled: Bool
    @State private var shadow: TimelineLayerShadow
    @State private var blendMode: TimelineBlendMode
    @State private var opacity: Double
    @Environment(\.dismiss) private var dismiss

    init(
        border: TimelineLayerBorder?,
        shadow: TimelineLayerShadow?,
        blendMode: TimelineBlendMode = .normal,
        opacity: Double = 100,
        initialSelectedTab: String = "border",
        onPreviewChange: @escaping (TimelineLayerBorder?, TimelineLayerShadow?, TimelineBlendMode, Double) -> Void = { _, _, _, _ in },
        onCancel: @escaping () -> Void = {},
        onClose: (() -> Void)? = nil,
        onApply: @escaping (TimelineLayerBorder?, TimelineLayerShadow?, TimelineBlendMode, Double) -> Void
    ) {
        self.onPreviewChange = onPreviewChange
        self.onCancel = onCancel
        self.onClose = onClose
        _selectedTab = State(initialValue: initialSelectedTab)
        self.onApply = onApply
        _borderEnabled = State(initialValue: (border?.width ?? 0) > 0)
        _border = State(initialValue: border ?? TimelineLayerBorder())
        _shadowEnabled = State(initialValue: shadow?.isEnabled ?? false)
        _shadow = State(initialValue: shadow ?? TimelineLayerShadow())
        _blendMode = State(initialValue: blendMode)
        _opacity = State(initialValue: min(max(opacity, 0), 100))
    }

    private var tabs: [AstraPropertyPanelTab] {
        [
            AstraPropertyPanelTab(id: "border", title: "Border", symbol: "square.dashed"),
            AstraPropertyPanelTab(id: "shadow", title: "Shadow", symbol: "shadow"),
            AstraPropertyPanelTab(id: "blend", title: "Blend", symbol: "circle.lefthalf.filled")
        ]
    }

    private var actions: [AstraPropertyPanelAction] {
        [
            AstraPropertyPanelAction(id: "border", title: borderEnabled ? "Border On" : "Border Off",
                symbol: "square.dashed", isActive: borderEnabled, action: { borderEnabled.toggle() }),
            AstraPropertyPanelAction(id: "shadow", title: shadowEnabled ? "Shadow On" : "Shadow Off",
                symbol: "shadow", isActive: shadowEnabled, action: { shadowEnabled.toggle() }),
            AstraPropertyPanelAction(id: "reset", title: "Reset", symbol: "arrow.counterclockwise",
                action: resetCurrentPanel)
        ]
    }

    private var readouts: [AstraPropertyPanelReadout] {
        [
            AstraPropertyPanelReadout(id: "border", title: "Border", value: borderEnabled ? "\(border.width.formatted()) px" : "Off"),
            AstraPropertyPanelReadout(id: "opacity", title: "Opacity", value: "\(opacity.formatted())%")
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") {
                    onCancel()
                    closePanel()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AstraTheme.secondaryText)
                Spacer()
                Text("Appearance")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AstraTheme.primaryText)
                Spacer()
                Button("Apply") {
                    emitPreview()
                    onApply(borderEnabled ? border : nil, shadowEnabled ? enabledShadow : nil, blendMode, opacity)
                    dismiss()
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AstraTheme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Rectangle().fill(AstraTheme.separator).frame(height: 1)

            AstraPropertyPanel(
                title: "Appearance",
                readouts: readouts,
                tabs: tabs,
                selectedTab: $selectedTab,
                actions: actions
            ) {
                panelContent
            }
        }
        .background(AstraTheme.background.ignoresSafeArea())
        .onChange(of: borderEnabled) { _ in emitPreview() }
        .onChange(of: border) { _ in emitPreview() }
        .onChange(of: shadowEnabled) { _ in emitPreview() }
        .onChange(of: shadow) { _ in emitPreview() }
        .onChange(of: blendMode) { _ in emitPreview() }
        .onChange(of: opacity) { _ in emitPreview() }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var panelContent: some View {
        switch selectedTab {
        case "border":
            if borderEnabled {
                ScrollView {
                    VStack(spacing: 14) {
                        AstraColorPicker(title: "Border Colour", hex: $border.colorHex)
                        AstraRulerSlider(title: "Border Width", value: $border.width, range: 0...80, step: 0.5, suffix: " px")
                        AstraRulerSlider(title: "Corner Radius", value: $border.cornerRadius, range: 0...300, step: 1, suffix: " px")
                    }
                }
            } else {
                emptyState("Border is disabled")
            }
        case "shadow":
            if shadowEnabled {
                ScrollView {
                    VStack(spacing: 14) {
                        AstraColorPicker(title: "Shadow Colour", hex: $shadow.colorHex)
                        AstraRulerSlider(title: "Opacity", value: $shadow.opacity, range: 0...1, step: 0.01)
                        AstraRulerSlider(title: "Blur", value: $shadow.blurRadius, range: 0...100, step: 1, suffix: " px")
                        AstraRulerSlider(title: "Offset X", value: $shadow.offsetX, range: -200...200, step: 1, suffix: " px")
                        AstraRulerSlider(title: "Offset Y", value: $shadow.offsetY, range: -200...200, step: 1, suffix: " px")
                    }
                }
            } else {
                emptyState("Drop shadow is disabled")
            }
        default:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("BLEND MODE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(AstraTheme.secondaryText)
                    Picker("Blend Mode", selection: $blendMode) {
                        ForEach(TimelineBlendMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(AstraTheme.accent)
                    AstraRulerSlider(title: "Opacity", value: $opacity, range: 0...100, step: 1, suffix: "%")
                }
            }
        }
    }

    private func closePanel() {
        if let onClose { onClose() } else { dismiss() }
    }

    private var enabledShadow: TimelineLayerShadow {
        var value = shadow
        value.isEnabled = shadowEnabled
        return value
    }

    private func emitPreview() {
        onPreviewChange(borderEnabled ? border : nil, shadowEnabled ? enabledShadow : nil, blendMode, opacity)
    }

    private func resetCurrentPanel() {
        switch selectedTab {
        case "border":
            border = TimelineLayerBorder()
            borderEnabled = false
        case "shadow":
            shadow = TimelineLayerShadow()
            shadowEnabled = false
        default:
            blendMode = .normal
            opacity = 100
        }
    }

    private func emptyState(_ message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "circle.slash")
                .font(.system(size: 22))
                .foregroundStyle(AstraTheme.secondaryText)
            Text(message)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(AstraTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
