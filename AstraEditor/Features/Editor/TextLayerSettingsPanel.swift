import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct TextLayerSettingsPanel: View {
    let initialText: String
    let initialStyle: TimelineTextStyle
    let currentFrame: Int
    let frameRate: Int
    let layerStartFrame: Int
    @Binding private var viewport: TimelineViewportModel
    let onSeekFrame: (Int) -> Void
    let onPreviewChange: (String, TimelineTextStyle, [TimelineTextAnimator]) -> Void
    let onCancel: () -> Void
    let onClose: (() -> Void)?
    let onApply: (String, TimelineTextStyle, [TimelineTextAnimator]) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var fontLibrary = FontLibraryService()
    @State private var text: String
    @State private var style: TimelineTextStyle
    @State private var textAnimators: [TimelineTextAnimator]
    @State private var selectedAnimatorID: UUID?
    @State private var showingAnimatorGraph = false
    @State private var showingFontPicker = false
    @State private var showingFontImporter = false
    @State private var importError: String?
    @State private var selectedTab = "text"

    init(
        text: String,
        style: TimelineTextStyle,
        animators: [TimelineTextAnimator] = [],
        currentFrame: Int = 0,
        frameRate: Int = 30,
        layerStartFrame: Int = 0,
        viewport: Binding<TimelineViewportModel>,
        onSeekFrame: @escaping (Int) -> Void = { _ in },
        onPreviewChange: @escaping (String, TimelineTextStyle, [TimelineTextAnimator]) -> Void = { _, _, _ in },
        onCancel: @escaping () -> Void = {},
        onClose: (() -> Void)? = nil,
        onApply: @escaping (String, TimelineTextStyle, [TimelineTextAnimator]) -> Void
    ) {
        self.initialText = text
        self.initialStyle = style
        self.currentFrame = max(currentFrame, 0)
        self.frameRate = TimelineTimebase.normalizedFrameRate(frameRate)
        self.layerStartFrame = max(layerStartFrame, 0)
        self._viewport = viewport
        self.onSeekFrame = onSeekFrame
        self.onPreviewChange = onPreviewChange
        self.onCancel = onCancel
        self.onClose = onClose
        self.onApply = onApply
        _text = State(initialValue: text)
        _style = State(initialValue: style)
        _textAnimators = State(initialValue: animators)
        _selectedAnimatorID = State(initialValue: animators.first?.id)
    }

    private var panelTabs: [AstraPropertyPanelTab] {
        [
            AstraPropertyPanelTab(id: "text", title: "Text", symbol: "text.alignleft"),
            AstraPropertyPanelTab(id: "style", title: "Style", symbol: "paintpalette"),
            AstraPropertyPanelTab(id: "animator", title: "Animate", symbol: "keyframe")
        ]
    }

    private var panelActions: [AstraPropertyPanelAction] {
        [
            AstraPropertyPanelAction(id: "add", title: "Add Animator", symbol: "plus",
                isActive: selectedTab == "animator", action: addAnimator),
            AstraPropertyPanelAction(id: "graph", title: "Graph", symbol: "point.topleft.down.curvedto.point.bottomright.up",
                isEnabled: selectedAnimator != nil, action: { showingAnimatorGraph = true }),
            AstraPropertyPanelAction(id: "reset", title: "Reset Style", symbol: "arrow.counterclockwise",
                action: { style = initialStyle })
        ]
    }

    private var panelReadouts: [AstraPropertyPanelReadout] {
        [
            AstraPropertyPanelReadout(id: "size", title: "Size", value: "\(style.fontSize.formatted()) pt"),
            AstraPropertyPanelReadout(id: "tracking", title: "Tracking", value: style.letterSpacing.formatted())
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
                Text("Text Settings")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AstraTheme.primaryText)
                Spacer()
                Button("Apply") {
                    onPreviewChange(text, style, textAnimators)
                    onApply(text, style, textAnimators)
                    dismiss()
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AstraTheme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Rectangle().fill(AstraTheme.separator).frame(height: 1)

            AstraPropertyPanel(
                title: "Text",
                readouts: panelReadouts,
                tabs: panelTabs,
                selectedTab: $selectedTab,
                actions: panelActions
            ) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if selectedTab == "text" {
                            textContentSection
                            typographySection
                        } else if selectedTab == "style" {
                            spacingAndColorSection
                        } else {
                            animatorSection
                        }
                        if let importError {
                            Text(importError)
                                .font(.system(size: 10))
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .background(AstraTheme.background.ignoresSafeArea())
        .onChange(of: text) { _ in emitPreview() }
        .onChange(of: style) { _ in emitPreview() }
        .onChange(of: textAnimators) { _ in emitPreview() }
        .sheet(isPresented: $showingFontPicker) {
            FontPickerPanel(
                fonts: fontLibrary.fonts,
                selectedPostScriptName: style.fontPostScriptName,
                onSelect: { entry in
                    style.fontFamilyName = entry?.familyName
                    style.fontPostScriptName = entry?.postScriptName
                    showingFontPicker = false
                },
                onSelectSystem: { family, postScriptName in
                    style.fontFamilyName = family
                    style.fontPostScriptName = postScriptName
                    showingFontPicker = false
                },
                onImport: {
                    showingFontPicker = false
                    Task { @MainActor in
                        await Task.yield()
                        showingFontImporter = true
                    }
                }
            )
        }
        .fileImporter(
            isPresented: $showingFontImporter,
            allowedContentTypes: [
                UTType(filenameExtension: "ttf") ?? .data,
                UTType(filenameExtension: "otf") ?? .data,
                UTType(filenameExtension: "ttc") ?? .data
            ],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let url = try result.get().first else { return }
                _ = try fontLibrary.install(from: url)
            } catch {
                importError = error.localizedDescription
            }
        }
        .task { fontLibrary.reload() }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingAnimatorGraph) {
            if let animator = selectedAnimator {
                TimelineGraphEditorPanel(
                    keyframes: animator.keyframes ?? [],
                    currentFrame: currentFrame,
                    frameRate: frameRate,
                    initialProperty: animator.keyframes?.first?.property ?? "position",
                    layerStartFrame: layerStartFrame,
                    viewport: $viewport,
                    onSeekFrame: onSeekFrame,
                    onPreviewChange: { updated in
                        updateSelectedAnimator { $0.keyframes = updated.isEmpty ? nil : updated }
                    },
                    onApply: { updated in
                        updateSelectedAnimator { $0.keyframes = updated.isEmpty ? nil : updated }
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private var textContentSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("CONTENT")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(AstraTheme.secondaryText)
            TextEditor(text: $text)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AstraTheme.primaryText)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 100, maxHeight: 170)
                .padding(8)
                .background(AstraTheme.surface)
        }
    }

    private var typographySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TYPOGRAPHY")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(AstraTheme.secondaryText)
            Button { showingFontPicker = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "textformat")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AstraTheme.accent)
                        .frame(width: 34, height: 34)
                        .background(AstraTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(style.fontFamilyName ?? "System Default")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AstraTheme.primaryText)
                        Text(style.fontPostScriptName == nil ? "Built-in font" : "Installed font")
                            .font(.system(size: 9))
                            .foregroundStyle(AstraTheme.secondaryText)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AstraTheme.secondaryText)
                }
                .padding(10)
                .background(AstraTheme.surface)
            }
            .buttonStyle(.plain)
            AstraRulerSlider(title: "Font Size", value: $style.fontSize, range: 8...512, step: 1, suffix: " pt", tickCount: 25)
            HStack(spacing: 8) {
                styleToggle("Bold", symbol: "bold", isOn: $style.isBold)
                styleToggle("Italic", symbol: "italic", isOn: $style.isItalic)
                styleToggle("Shadow", symbol: "shadow", isOn: $style.shadowEnabled)
            }
            HStack(spacing: 8) {
                ForEach(TimelineTextAlignment.allCases, id: \.self) { alignment in
                    Button {
                        style.alignment = alignment
                    } label: {
                        Image(systemName: alignmentSymbol(alignment))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(style.alignment == alignment ? AstraTheme.background : AstraTheme.primaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(style.alignment == alignment ? AstraTheme.accent : AstraTheme.elevated)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var spacingAndColorSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("SPACING")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(AstraTheme.secondaryText)
            AstraRulerSlider(title: "Letter Spacing", value: $style.letterSpacing, range: -20...80, step: 0.5)
            AstraRulerSlider(title: "Line Spacing", value: $style.lineSpacing, range: 0...40, step: 0.5)
            AstraColorPicker(title: "Text Colour", hex: $style.colorHex)
        }
    }

    private var animatorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("CHARACTER ANIMATORS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(AstraTheme.secondaryText)
                Spacer()
                Button(action: addAnimator) {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 10, weight: .semibold))
                }
            }
            if textAnimators.isEmpty {
                Text("Animate opacity, position, scale and tracking across a selected character range.")
                    .font(.system(size: 11))
                    .foregroundStyle(AstraTheme.secondaryText)
            }
            ForEach(textAnimators) { animator in
                HStack(spacing: 8) {
                    Button {
                        selectedAnimatorID = animator.id
                    } label: {
                        HStack {
                            Image(systemName: "textformat.abc")
                            Text(animator.name)
                            Spacer()
                            if selectedAnimatorID == animator.id {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(AstraTheme.accent)
                            }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AstraTheme.primaryText)
                        .padding(10)
                        .background(selectedAnimatorID == animator.id ? AstraTheme.accent.opacity(0.12) : AstraTheme.elevated)
                    }
                    .buttonStyle(.plain)
                    Button(role: .destructive) {
                        textAnimators.removeAll { $0.id == animator.id }
                        if selectedAnimatorID == animator.id { selectedAnimatorID = textAnimators.first?.id }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .padding(10)
                    }
                }
            }
            if let selectedAnimatorIndex, textAnimators.indices.contains(selectedAnimatorIndex) {
                Toggle("Enabled", isOn: animatorBinding(\.isEnabled))
                    .tint(AstraTheme.accent)
                Picker("Range Units", selection: rangeUnitsBinding) {
                    Text("Percentage").tag(TimelineTextRangeUnits.percentage)
                    Text("Characters").tag(TimelineTextRangeUnits.characters)
                }
                .pickerStyle(.segmented)
                AstraRulerSlider(title: "Range Start", value: rangeBinding(\.start), range: rangeUnitsBinding.wrappedValue == .percentage ? 0...100 : 0...Double(max(text.count, 1)), step: 1, suffix: rangeUnitsBinding.wrappedValue == .percentage ? "%" : " ch")
                AstraRulerSlider(title: "Range End", value: rangeBinding(\.end), range: rangeUnitsBinding.wrappedValue == .percentage ? 0...100 : 0...Double(max(text.count, 1)), step: 1, suffix: rangeUnitsBinding.wrappedValue == .percentage ? "%" : " ch")
                AstraRulerSlider(title: "Range Offset", value: rangeBinding(\.offset), range: rangeUnitsBinding.wrappedValue == .percentage ? -100...100 : -Double(max(text.count, 1))...Double(max(text.count, 1)), step: 1, suffix: rangeUnitsBinding.wrappedValue == .percentage ? "%" : " ch")
                AstraRulerSlider(title: "Opacity", value: animatorBinding(\.opacity), range: 0...100, step: 1, suffix: "%")
                AstraRulerSlider(title: "Position X", value: animatorBinding(\.positionX), range: -1_000...1_000, step: 1, suffix: " px")
                AstraRulerSlider(title: "Position Y", value: animatorBinding(\.positionY), range: -1_000...1_000, step: 1, suffix: " px")
                AstraRulerSlider(title: "Scale X", value: animatorBinding(\.scaleX), range: 0...500, step: 1, suffix: "%")
                AstraRulerSlider(title: "Scale Y", value: animatorBinding(\.scaleY), range: 0...500, step: 1, suffix: "%")
                AstraRulerSlider(title: "Tracking", value: animatorBinding(\.tracking), range: -100...300, step: 1, suffix: " px")
                HStack {
                    Button {
                        addAnimatorKeyframes()
                        showingAnimatorGraph = true
                    } label: {
                        Label("Add Keyframe", systemImage: "plus.diamond")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AstraTheme.accent)
                    if !(selectedAnimator?.keyframes?.isEmpty ?? true) {
                        Button("Graph") { showingAnimatorGraph = true }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private func addAnimator() {
        let animator = TimelineTextAnimator(name: "Animator \(textAnimators.count + 1)", opacity: 0, positionY: 18)
        textAnimators.append(animator)
        selectedAnimatorID = animator.id
        selectedTab = "animator"
    }

    private func closePanel() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func emitPreview() {
        onPreviewChange(text, style, textAnimators)
    }

    private var selectedAnimatorIndex: Int? {
        guard let selectedAnimatorID else { return nil }
        return textAnimators.firstIndex(where: { $0.id == selectedAnimatorID })
    }

    private var selectedAnimator: TimelineTextAnimator? {
        selectedAnimatorIndex.flatMap { textAnimators.indices.contains($0) ? textAnimators[$0] : nil }
    }

    private var rangeUnitsBinding: Binding<TimelineTextRangeUnits> {
        Binding(
            get: { selectedAnimator?.rangeSelector.units ?? .percentage },
            set: { value in updateSelectedAnimator { $0.rangeSelector.units = value } }
        )
    }

    private func rangeBinding(_ keyPath: WritableKeyPath<TimelineTextRangeSelector, Double>) -> Binding<Double> {
        Binding(
            get: { selectedAnimator?.rangeSelector[keyPath: keyPath] ?? 0 },
            set: { value in updateSelectedAnimator { $0.rangeSelector[keyPath: keyPath] = value } }
        )
    }

    private func animatorBinding(_ keyPath: WritableKeyPath<TimelineTextAnimator, Double>) -> Binding<Double> {
        Binding(
            get: { selectedAnimator?[keyPath: keyPath] ?? 0 },
            set: { value in updateSelectedAnimator { $0[keyPath: keyPath] = value } }
        )
    }

    private func animatorBinding(_ keyPath: WritableKeyPath<TimelineTextAnimator, Bool>) -> Binding<Bool> {
        Binding(
            get: { selectedAnimator?[keyPath: keyPath] ?? false },
            set: { value in updateSelectedAnimator { $0[keyPath: keyPath] = value } }
        )
    }

    private func updateSelectedAnimator(_ update: (inout TimelineTextAnimator) -> Void) {
        guard let index = selectedAnimatorIndex, textAnimators.indices.contains(index) else { return }
        update(&textAnimators[index])
    }

    private func addAnimatorKeyframes() {
        guard let animator = selectedAnimator else { return }
        var keys = animator.keyframes ?? []
        if keys.isEmpty, currentFrame > 0 {
            keys = TimelineGraphEngine.addKeyframe(keys, property: "opacity", frame: 0, values: [animator.opacity])
            keys = TimelineGraphEngine.addKeyframe(keys, property: "position", frame: 0, values: [animator.positionX, animator.positionY])
            keys = TimelineGraphEngine.addKeyframe(keys, property: "scale", frame: 0, values: [animator.scaleX, animator.scaleY])
            keys = TimelineGraphEngine.addKeyframe(keys, property: "tracking", frame: 0, values: [animator.tracking])
        }
        keys = TimelineGraphEngine.addKeyframe(keys, property: "opacity", frame: currentFrame, values: [animator.opacity])
        keys = TimelineGraphEngine.addKeyframe(keys, property: "position", frame: currentFrame, values: [animator.positionX, animator.positionY])
        keys = TimelineGraphEngine.addKeyframe(keys, property: "scale", frame: currentFrame, values: [animator.scaleX, animator.scaleY])
        keys = TimelineGraphEngine.addKeyframe(keys, property: "tracking", frame: currentFrame, values: [animator.tracking])
        updateSelectedAnimator { $0.keyframes = keys }
    }

    private func styleToggle(_ title: String, symbol: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Label(title, systemImage: symbol)
                .font(.system(size: 9, weight: .semibold))
                .labelStyle(.titleAndIcon)
        }
        .toggleStyle(.button)
        .tint(AstraTheme.accent)
        .frame(maxWidth: .infinity)
    }

    private func alignmentSymbol(_ alignment: TimelineTextAlignment) -> String {
        switch alignment {
        case .left: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .right: return "text.alignright"
        }
    }
}

private struct FontPickerPanel: View {
    let fonts: [FontLibraryEntry]
    let selectedPostScriptName: String?
    let onSelect: (FontLibraryEntry?) -> Void
    let onSelectSystem: (String?, String?) -> Void
    let onImport: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section("System Fonts") {
                    Button {
                        onSelectSystem(nil, nil)
                        dismiss()
                    } label: {
                        HStack {
                            Text("System Default").foregroundStyle(AstraTheme.primaryText)
                            Spacer()
                            if selectedPostScriptName == nil {
                                Image(systemName: "checkmark").foregroundStyle(AstraTheme.accent)
                            }
                        }
                    }
                    ForEach(UIFont.familyNames.sorted(), id: \.self) { family in
                        let postScriptName = UIFont.fontNames(forFamilyName: family).first ?? family
                        Button {
                            onSelectSystem(family, postScriptName)
                            dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                Text("Ag")
                                    .font(.custom(postScriptName, size: 17))
                                    .foregroundStyle(AstraTheme.accent)
                                    .frame(width: 34)
                                Text(family)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(AstraTheme.primaryText)
                                Spacer()
                                if selectedPostScriptName == postScriptName {
                                    Image(systemName: "checkmark").foregroundStyle(AstraTheme.accent)
                                }
                            }
                        }
                    }
                }
                Section("Installed Fonts") {
                    if fonts.isEmpty {
                        Text("No custom fonts installed yet.")
                            .font(.system(size: 11))
                            .foregroundStyle(AstraTheme.secondaryText)
                    }
                    ForEach(fonts) { font in
                        Button {
                            onSelect(font)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(font.familyName)
                                        .font(.custom(font.postScriptName, size: 14))
                                        .foregroundStyle(AstraTheme.primaryText)
                                    Text(font.postScriptName)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(AstraTheme.secondaryText)
                                }
                                Spacer()
                                if selectedPostScriptName == font.postScriptName {
                                    Image(systemName: "checkmark").foregroundStyle(AstraTheme.accent)
                                }
                            }
                        }
                    }
                }
                Section {
                    Button(action: onImport) {
                        Label("Import Font File", systemImage: "plus")
                            .foregroundStyle(AstraTheme.accent)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AstraTheme.background)
            .navigationTitle("Font Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
