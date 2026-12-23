import SwiftUI

struct AstraPropertyPanelTab: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
}

struct AstraPropertyPanelReadout: Identifiable {
    let id: String
    let title: String
    let value: String
}

struct AstraPropertyPanelAction: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var isActive = false
    var isEnabled = true
    let action: () -> Void
}

struct AstraPropertyPanel<Content: View>: View {
    let title: String
    let readouts: [AstraPropertyPanelReadout]
    let tabs: [AstraPropertyPanelTab]
    @Binding var selectedTab: String
    let actions: [AstraPropertyPanelAction]
    let content: Content

    init(
        title: String,
        readouts: [AstraPropertyPanelReadout],
        tabs: [AstraPropertyPanelTab],
        selectedTab: Binding<String>,
        actions: [AstraPropertyPanelAction],
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.readouts = readouts
        self.tabs = tabs
        self._selectedTab = selectedTab
        self.actions = actions
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(AstraTheme.separator).frame(height: 1)
            if !tabs.isEmpty {
                tabBar
                Rectangle().fill(AstraTheme.separator).frame(height: 1)
            }
            HStack(spacing: 0) {
                if !actions.isEmpty {
                    utilityRail
                    Rectangle().fill(AstraTheme.separator).frame(width: 1)
                }
                centerSurface
            }
        }
        .background(AstraTheme.background)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(AstraTheme.secondaryText)
            Spacer(minLength: 4)
            ForEach(readouts) { readout in
                readoutView(readout)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func readoutView(_ readout: AstraPropertyPanelReadout) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(readout.title.uppercased())
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(AstraTheme.subtleText)
            Text(readout.value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(AstraTheme.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private var utilityRail: some View {
        VStack(spacing: 13) {
            ForEach(actions) { action in
                utilityButton(action)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
        .padding(.top, 12)
        .frame(width: 56)
        .background(AstraTheme.surface)
    }

    private func utilityButton(_ action: AstraPropertyPanelAction) -> some View {
        Button(action: action.action) {
            VStack(spacing: 4) {
                Image(systemName: action.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(height: 19)
                Text(action.title)
                    .font(.system(size: 7, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(action.isActive ? AstraTheme.accent : AstraTheme.secondaryText)
            .frame(width: 46, height: 39)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!action.isEnabled)
        .opacity(action.isEnabled ? 1 : 0.35)
    }

    private var centerSurface: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(tabs) { tab in
                    Button {
                        selectedTab = tab.id
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 11, weight: .semibold))
                            Text(tab.title)
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(selectedTab == tab.id ? AstraTheme.accent : AstraTheme.secondaryText)
                        .padding(.horizontal, 11)
                        .frame(height: 32)
                        .background(
                            selectedTab == tab.id ? AstraTheme.accent.opacity(0.12) : AstraTheme.elevated,
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(selectedTab == tab.id ? AstraTheme.accent.opacity(0.55) : AstraTheme.separator, lineWidth: 0.7)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(AstraTheme.surface)
    }


}

enum AstraTrackpadSnapping {
    static func value(_ value: Double, step: Double, enabled: Bool) -> Double {
        guard enabled, value.isFinite, step.isFinite, step > 0 else { return value }
        return (value / step).rounded() * step
    }
}

struct AstraTrackpad: View {
    @Binding var x: Double
    @Binding var y: Double
    let xRange: ClosedRange<Double>
    let yRange: ClosedRange<Double>
    var snappingEnabled = false
    var snapStep: Double = 5
    var onEditingChanged: ((Bool) -> Void)? = nil

    @State private var fineMode = false
    @State private var isDragging = false
    @State private var dragStartX = 0.0
    @State private var dragStartY = 0.0
    @State private var dragOffset = CGSize.zero

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(AstraTheme.surface)
                    .overlay {
                        Canvas { context, canvasSize in
                            var grid = Path()
                            for index in 1..<4 {
                                let x = canvasSize.width * CGFloat(index) / 4
                                let y = canvasSize.height * CGFloat(index) / 4
                                grid.move(to: CGPoint(x: x, y: 0))
                                grid.addLine(to: CGPoint(x: x, y: canvasSize.height))
                                grid.move(to: CGPoint(x: 0, y: y))
                                grid.addLine(to: CGPoint(x: canvasSize.width, y: y))
                            }
                            context.stroke(grid, with: .color(AstraTheme.separator.opacity(0.48)), lineWidth: 0.7)
                            var axes = Path()
                            axes.move(to: CGPoint(x: canvasSize.width / 2, y: 0))
                            axes.addLine(to: CGPoint(x: canvasSize.width / 2, y: canvasSize.height))
                            axes.move(to: CGPoint(x: 0, y: canvasSize.height / 2))
                            axes.addLine(to: CGPoint(x: canvasSize.width, y: canvasSize.height / 2))
                            context.stroke(axes, with: .color(AstraTheme.secondaryText.opacity(0.62)), lineWidth: 1)
                            var corners = Path()
                            let inset: CGFloat = 9
                            let length: CGFloat = 15
                            for point in [
                                CGPoint(x: inset, y: inset),
                                CGPoint(x: canvasSize.width - inset, y: inset),
                                CGPoint(x: inset, y: canvasSize.height - inset),
                                CGPoint(x: canvasSize.width - inset, y: canvasSize.height - inset)
                            ] {
                                let dx: CGFloat = point.x < canvasSize.width / 2 ? 1 : -1
                                let dy: CGFloat = point.y < canvasSize.height / 2 ? 1 : -1
                                corners.move(to: point)
                                corners.addLine(to: CGPoint(x: point.x + dx * length, y: point.y))
                                corners.move(to: point)
                                corners.addLine(to: CGPoint(x: point.x, y: point.y + dy * length))
                            }
                            context.stroke(corners, with: .color(AstraTheme.secondaryText.opacity(0.55)), lineWidth: 1.2)
                        }
                    }
                    .overlay {
                        Circle()
                            .fill(AstraTheme.accent)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(AstraTheme.background, lineWidth: 2))
                            .shadow(color: AstraTheme.accent.opacity(0.35), radius: 5)
                            .position(
                                x: min(max(size.width / 2 + dragOffset.width, 9), size.width - 9),
                                y: min(max(size.height / 2 + dragOffset.height, 9), size.height - 9)
                            )
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                if !isDragging {
                                    isDragging = true
                                    dragStartX = x
                                    dragStartY = y
                                    onEditingChanged?(true)
                                }
                                let sensitivity = fineMode ? 0.1 : 1.0
                                let width = max(size.width - 18, 1)
                                let height = max(size.height - 18, 1)
                                let adjustedTranslation = CGSize(
                                    width: gesture.translation.width * CGFloat(sensitivity),
                                    height: gesture.translation.height * CGFloat(sensitivity)
                                )
                                let xDelta = Double(adjustedTranslation.width / width) * (xRange.upperBound - xRange.lowerBound)
                                let yDelta = Double(adjustedTranslation.height / height) * (yRange.upperBound - yRange.lowerBound)
                                let effectiveSnapStep = fineMode ? snapStep * 0.2 : snapStep
                                let snappedXDelta = AstraTrackpadSnapping.value(xDelta, step: effectiveSnapStep, enabled: snappingEnabled)
                                let snappedYDelta = AstraTrackpadSnapping.value(yDelta, step: effectiveSnapStep, enabled: snappingEnabled)
                                x = min(max(dragStartX + snappedXDelta, xRange.lowerBound), xRange.upperBound)
                                y = min(max(dragStartY - snappedYDelta, yRange.lowerBound), yRange.upperBound)
                                dragOffset = CGSize(
                                    width: min(max(CGFloat(snappedXDelta / max(xRange.upperBound - xRange.lowerBound, 1)) * width, -width / 2), width / 2),
                                    height: min(max(CGFloat(snappedYDelta / max(yRange.upperBound - yRange.lowerBound, 1)) * height, -height / 2), height / 2)
                                )
                            }
                            .onEnded { _ in
                                isDragging = false
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                                    dragOffset = .zero
                                }
                                onEditingChanged?(false)
                            }
                    )

                Button {
                    fineMode.toggle()
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "scope").font(.system(size: 10, weight: .bold))
                        Text(fineMode ? "FINE ON" : "FINE")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(fineMode ? AstraTheme.background : AstraTheme.primaryText)
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(fineMode ? AstraTheme.accent : AstraTheme.elevated, in: Capsule())
                    .overlay(Capsule().stroke(AstraTheme.separator, lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .padding(10)
                .zIndex(2)
            }
        }
        .frame(minHeight: 150)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Position trackpad")
    }
}

struct AstraPairedRulerSlider: View {
    let title: String
    let firstTitle: String
    let secondTitle: String
    @Binding var firstValue: Double
    @Binding var secondValue: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var suffix: String = ""
    @Binding var isLinked: Bool
    var onEditingChanged: ((Bool) -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(AstraTheme.secondaryText)
                Spacer()
                Button {
                    isLinked.toggle()
                    if isLinked { secondValue = firstValue }
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Label(isLinked ? "Linked" : "Unlinked", systemImage: isLinked ? "link" : "link.slash")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isLinked ? AstraTheme.accent : AstraTheme.secondaryText)
                }
                .buttonStyle(.plain)
            }
            if isLinked {
                AstraRulerSlider(
                    title: title,
                    value: Binding(get: { firstValue }, set: { firstValue = $0; secondValue = $0 }),
                    range: range,
                    step: step,
                    suffix: suffix,
                    onEditingChanged: onEditingChanged
                )
            } else {
                HStack(spacing: 12) {
                    AstraRulerSlider(title: firstTitle, value: $firstValue, range: range, step: step, suffix: suffix, onEditingChanged: onEditingChanged)
                    AstraRulerSlider(title: secondTitle, value: $secondValue, range: range, step: step, suffix: suffix, onEditingChanged: onEditingChanged)
                }
            }
        }
    }
}
