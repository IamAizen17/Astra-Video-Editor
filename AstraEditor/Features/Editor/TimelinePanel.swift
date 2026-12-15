import SwiftUI
import UIKit

enum TimelineTrimEdge: Equatable {
    case leading
    case trailing
}

enum TimelineLayerSelection {
    static func rangeSelection(
        layerIDs: [UUID],
        anchorIndex: Int,
        targetIndex: Int,
        adding existing: Set<UUID> = []
    ) -> Set<UUID> {
        guard !layerIDs.isEmpty else { return existing }
        let anchor = min(max(anchorIndex, 0), layerIDs.count - 1)
        let target = min(max(targetIndex, 0), layerIDs.count - 1)
        return existing.union(layerIDs[min(anchor, target)...max(anchor, target)])
    }

    static func primarySelection(layerIDs: [UUID], selectedIDs: Set<UUID>, preferredID: UUID? = nil) -> UUID? {
        if let preferredID, selectedIDs.contains(preferredID), layerIDs.contains(preferredID) { return preferredID }
        return layerIDs.first(where: { selectedIDs.contains($0) })
    }
}

struct TimelineCoordinateSpace: Equatable {
    let transform: TimelineViewportTransform
    let laneWidth: CGFloat
    let pointsPerSecond: CGFloat
    let viewportCenterTime: Double

    init(viewport: TimelineViewportModel, laneWidth: CGFloat, frameRate: Int) {
        let transform = viewport.makeTransform(laneWidth: Double(laneWidth), frameRate: frameRate)
        self.transform = transform
        self.laneWidth = laneWidth
        self.pointsPerSecond = CGFloat(transform.pointsPerSecond)
        self.viewportCenterTime = transform.centerTime
    }

    init(laneWidth: CGFloat, pointsPerSecond: CGFloat, viewportCenterTime: Double) {
        let width = max(laneWidth.isFinite ? laneWidth : 1, 1)
        let scale = max(pointsPerSecond.isFinite ? pointsPerSecond : 0.001, 0.001)
        let offset = viewportCenterTime - Double(width / (2 * scale))
        let lower = offset.isFinite ? offset : 0
        let upper = lower + Double(width / scale)
        self.transform = TimelineViewportTransform(
            offset: lower,
            pointsPerSecond: Double(scale),
            laneWidth: Double(width),
            frameRate: 30,
            visibleTimeRange: lower...max(upper, lower)
        )
        self.laneWidth = width
        self.pointsPerSecond = scale
        self.viewportCenterTime = self.transform.centerTime
    }

    init(laneWidth: CGFloat, pointsPerSecond: CGFloat, playheadTime: Double) {
        self.init(laneWidth: laneWidth, pointsPerSecond: pointsPerSecond, viewportCenterTime: playheadTime)
    }

    var contentOffset: CGFloat {
        CGFloat(transform.x(forTime: 0))
    }

    func x(forSeconds seconds: Double) -> CGFloat {
        CGFloat(transform.x(forTime: seconds))
    }

    func compositionFrame(forLocalFrame localFrame: Int, layerStartFrame: Int) -> Int {
        TimelineKeyframeEditing.compositionFrame(localFrame: localFrame, layerStartFrame: layerStartFrame)
    }

    func localFrame(forCompositionFrame compositionFrame: Int, layerStartFrame: Int) -> Int {
        TimelineKeyframeEditing.localFrame(compositionFrame: compositionFrame, layerStartFrame: layerStartFrame)
    }

    func x(forLocalFrame localFrame: Int, layerStartFrame: Int, frameRate: Int) -> CGFloat {
        x(forFrame: compositionFrame(forLocalFrame: localFrame, layerStartFrame: layerStartFrame), frameRate: frameRate)
    }

    func centeredX(
        forLocalFrame localFrame: Int,
        layerStartFrame: Int,
        frameRate: Int,
        itemWidth: CGFloat
    ) -> CGFloat {
        centeredX(
            forFrame: compositionFrame(forLocalFrame: localFrame, layerStartFrame: layerStartFrame),
            frameRate: frameRate,
            itemWidth: itemWidth
        )
    }

    func x(forFrame frame: Int, frameRate: Int) -> CGFloat {
        x(forSeconds: TimelineTimebase.seconds(for: frame, frameRate: frameRate))
    }

    func centeredX(forSeconds seconds: Double, itemWidth: CGFloat) -> CGFloat {
        x(forSeconds: seconds) - max(itemWidth, 0) / 2
    }

    func centeredX(forFrame frame: Int, frameRate: Int, itemWidth: CGFloat) -> CGFloat {
        x(forFrame: frame, frameRate: frameRate) - max(itemWidth, 0) / 2
    }

    func frameDelta(forTranslation translation: CGFloat, frameRate: Int) -> Int {
        transform.frameDelta(forTranslation: Double(translation), frameRate: frameRate)
    }
}

struct TimelinePanel: View {
    let media: [MediaAsset]
    let clips: [TimelineClip]
    @Binding var selectedAssetID: UUID?
    @Binding var selectedClipID: UUID?
    @Binding var selectedKeyframeIDs: Set<UUID>
    @Binding var selectedKeyframeProperty: String
    @Binding var copiedTimelineKeyframes: [TimelineKeyframe]
    @Binding var selectedAssetIDs: Set<UUID>
    @Binding var isSelectionMode: Bool
    var isSelectedLayerLocked: Bool = false
    var lockedAssetIDs: Set<UUID> = []
    var visibleAssetIDs: Set<UUID> = []
    var soloAssetIDs: Set<UUID> = []
    var mutedAudioAssetIDs: Set<UUID> = []
    var onSetLayerVisible: (UUID, Bool) -> Void = { _, _ in }
    var onSetLayerSolo: (UUID, Bool) -> Void = { _, _ in }
    var onSetLayerLocked: (UUID, Bool) -> Void = { _, _ in }
    var onSetAudioMuted: (UUID, Bool) -> Void = { _, _ in }
    var layerStartFrames: [UUID: Int] = [:]
    var layerParentIDs: [UUID: UUID] = [:]
    var onSelectMarker: (TimelineMarker) -> Void = { _ in }
    var clipSnappingEnabled: Bool = true
    var magneticTimelineEnabled: Bool = true
    var showKeyframeTracks: Bool = false
    var markers: [TimelineMarker] = []
    var keyframes: [TimelineKeyframe] = []
    var layerKeyframes: [UUID: [TimelineKeyframe]] = [:]
    var waveforms: [UUID: AudioWaveformData] = [:]
    @ObservedObject var cacheCoverageStore: TimelineCacheCoverageStore
    @Binding var currentTime: Double
    @ObservedObject var playbackState: CompositionPlaybackState
    @Binding var viewport: TimelineViewportModel
    var duration: Double
    var compositionName: String = "Composition"
    var frameRate: Int
    var onSeek: (Double) -> Void
    var onScrub: (Double) -> Void
    var onMoveClip: (UUID, Int, Bool) -> Void
    var onTrimClip: (UUID, TimelineTrimEdge, Int) -> Void
    var onReorderLayer: (UUID, UUID) -> Void
    var onEditLayerKeyframes: (UUID, [TimelineKeyframe]) -> Void = { _, _ in }
    var onBeginEditTransaction: () -> Void = {}
    var onCommitEditTransaction: () -> Void = {}

    @State private var panLastTranslation: CGFloat = 0
    @State private var rulerStartTime: Double?
    @State private var draggingClipID: UUID?
    @State private var clipDragStartFrame: Int?
    @State private var clipDragTranslation: CGFloat = 0
    @State private var draggingLayerID: UUID?
    @State private var reorderTargetLayerID: UUID?
    @State private var layerDragTranslation: CGFloat = 0
    @State private var draggingTrimClipID: UUID?
    @State private var draggingTrimEdge: TimelineTrimEdge?
    @State private var trimTranslation: CGFloat = 0
    @State private var activeSnapFrame: Int?
    @State private var lastFrameBoundaryHaptic: Int?
    @State private var rangeSelectionAnchorIndex: Int?
    @State private var rangeSelectionBaseIDs: Set<UUID> = []
    @State private var collapsedLayerIDs: Set<UUID> = []
    @State private var isKeyframeMultiSelectEnabled = false
    @State private var selectedKeyframeLayerID: UUID?
    @State private var draggingKeyframeID: UUID?
    @State private var keyframeDragLayerID: UUID?
    @State private var keyframeDragBaseline: [TimelineKeyframe] = []
    @State private var keyframeDragIDs: Set<UUID> = []
    @State private var keyframeDragDelta = 0
    @State private var showingTimecodePrompt = false
    @State private var timecodeInput = "00:00:00:00"
    @State private var gestureArbiter = TimelineGestureArbiter()
    @State private var viewportPanTransaction = TimelineGestureTransaction<TimelineViewportModel>()
    @State private var editViewportTransaction = TimelineGestureTransaction<TimelineViewportModel>()
    @State private var rulerStartPlayheadTime: Double?
    @State private var rangeSelectionBasePrimaryID: UUID?
    @State private var rangeSelectionBaseMode = false
    @GestureState private var isViewportPanActive = false
    @GestureState private var isRulerScrubActive = false
    @GestureState private var isClipMoveGestureActive = false
    @GestureState private var isTrimGestureActive = false
    @GestureState private var isTrackReorderGestureActive = false
    @GestureState private var isRangeSelectionGestureActive = false
    @GestureState private var isKeyframeMoveGestureActive = false

    private let labelWidth: CGFloat = 148
    private let trackNameWidth: CGFloat = 62
    private let hierarchyControlWidth: CGFloat = 14
    private let trackControlWidth: CGFloat = 72
    private let reorderControlWidth: CGFloat = 40
    private let rowHeight: CGFloat = 38
    private let basePointsPerSecond: CGFloat = 34.0
    private var pointsPerSecond: CGFloat { basePointsPerSecond * CGFloat(viewport.zoomScale) }
    private var playheadTime: Double {
        playbackState.isPlaying
            ? TimelineTimebase.seconds(for: playbackState.frame, frameRate: frameRate)
            : currentTime
    }

    private var orderedMedia: [MediaAsset] {
        let trackByMediaID = Dictionary(grouping: clips, by: \.mediaID).mapValues { group in
            group.map(\.trackIndex).max() ?? Int.min
        }
        let storedOrder = Dictionary(uniqueKeysWithValues: media.enumerated().map { ($0.element.id, $0.offset) })
        let sortByTrack: (MediaAsset, MediaAsset) -> Bool = { leftAsset, rightAsset in
            let left = trackByMediaID[leftAsset.id] ?? Int.min
            let right = trackByMediaID[rightAsset.id] ?? Int.min
            if left != right { return left > right }
            return (storedOrder[leftAsset.id] ?? 0) < (storedOrder[rightAsset.id] ?? 0)
        }
        let orderedVisual = media.filter { $0.kind != .audio }.sorted(by: sortByTrack)
        let orderedAudio = media.filter { $0.kind == .audio }.sorted(by: sortByTrack)
        let allLayers = orderedVisual + orderedAudio
        let layersByID = Dictionary(uniqueKeysWithValues: allLayers.map { ($0.id, $0) })
        var childrenByParent: [UUID: [MediaAsset]] = [:]
        for child in allLayers {
            guard let parentID = layerParentIDs[child.id],
                  let parent = layersByID[parentID],
                  (child.kind == .audio) == (parent.kind == .audio) else { continue }
            childrenByParent[parentID, default: []].append(child)
        }

        var ordered: [MediaAsset] = []
        var visited = Set<UUID>()
        func append(_ asset: MediaAsset) {
            guard visited.insert(asset.id).inserted else { return }
            ordered.append(asset)
            guard !collapsedLayerIDs.contains(asset.id) else { return }
            for child in (childrenByParent[asset.id] ?? []).sorted(by: sortByTrack) {
                append(child)
            }
        }

        for asset in allLayers where layerParentIDs[asset.id] == nil {
            append(asset)
        }
        for asset in allLayers where !visited.contains(asset.id) {
            append(asset)
        }
        return ordered
    }

    private func hierarchyDepth(for layerID: UUID) -> Int {
        var depth = 0
        var parentID = layerParentIDs[layerID]
        var visited: Set<UUID> = [layerID]
        while let currentID = parentID, visited.insert(currentID).inserted {
            depth += 1
            parentID = layerParentIDs[currentID]
        }
        return depth
    }

    private func hasChildren(_ layerID: UUID) -> Bool {
        layerParentIDs.values.contains(layerID)
    }

    private func toggleCollapsedLayer(_ layerID: UUID) {
        if collapsedLayerIDs.contains(layerID) {
            collapsedLayerIDs.remove(layerID)
        } else {
            collapsedLayerIDs.insert(layerID)
        }
    }

    var body: some View {
        AnyView(
        GeometryReader { geometry in
            let laneWidth = max(geometry.size.width - labelWidth - reorderControlWidth, 1)
            let layout = TimelineCoordinateSpace(
                viewport: viewport,
                laneWidth: laneWidth,
                frameRate: frameRate
            )
            let safeDuration = max(duration.isFinite ? duration : 60, 1)
            let clipsByMediaID = Dictionary(grouping: clips, by: \.mediaID)
            let rows = orderedMedia
            let rowIndices = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($0.element.id, $0.offset) })
            let primaryID = rows.first(where: { $0.kind != .audio && $0.kind != .group })?.id
            let firstAudioID = rows.first(where: { $0.kind == .audio })?.id

            AnyView(VStack(spacing: 0) {
                ruler(layout: layout, duration: safeDuration)
                cacheStatusStrip(layout: layout)
                if rows.isEmpty {
                    emptyState
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            rootCompositionRow(layout: layout, duration: safeDuration)
                            ForEach(rows) { asset in
                                if asset.id == firstAudioID {
                                    audioSectionHeader
                                }
                                let assetClips = (clipsByMediaID[asset.id] ?? []).sorted { $0.startFrame < $1.startFrame }
                                if !assetClips.isEmpty || asset.kind == .group {
                                    trackRow(
                                        asset,
                                        clips: asset.kind == .group ? [] : assetClips,
                                        index: rowIndices[asset.id] ?? 0,
                                        isPrimary: asset.id == primaryID,
                                        layout: layout
                                    )
                                }
                                if showKeyframeTracks && selectedAssetID == asset.id {
                                    keyframeTrackRow(layout: layout)
                                }
                            }
                        }
                        .padding(.bottom, 18)
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8)
                            .updating($isViewportPanActive) { _, state, _ in state = true }
                            .onChanged { value in
                                let laneStartX = Double(value.startLocation.x - labelWidth)
                                let beganOnClip = clips.contains { clip in
                                    let startX = layout.x(forFrame: clip.startFrame, frameRate: frameRate)
                                    let endX = layout.x(forFrame: clip.endFrame, frameRate: frameRate)
                                    return laneStartX >= Double(min(startX, endX) - 14)
                                        && laneStartX <= Double(max(startX, endX) + 14)
                                }
                                if abs(value.translation.width) <= abs(value.translation.height) {
                                    if value.startLocation.x >= labelWidth,
                                       value.startLocation.x <= geometry.size.width - reorderControlWidth {
                                        _ = gestureArbiter.begin(.verticalScroll)
                                    }
                                    return
                                }
                                guard value.startLocation.x >= labelWidth,
                                      value.startLocation.x <= geometry.size.width - reorderControlWidth,
                                      !beganOnClip,
                                      draggingClipID == nil,
                                      draggingTrimClipID == nil else { return }
                                if gestureArbiter.owner == nil {
                                    guard gestureArbiter.begin(.viewportPan) else { return }
                                }
                                guard gestureArbiter.owner == .viewportPan else { return }
                                if !viewportPanTransaction.isActive {
                                    _ = viewportPanTransaction.begin(with: viewport)
                                }
                                let delta = value.translation.width - panLastTranslation
                                viewport.pan(horizontalPoints: Double(delta))
                                viewportPanTransaction.updatePreview(viewport)
                                panLastTranslation = value.translation.width
                            }
                            .onEnded { _ in
                                if gestureArbiter.commit(.viewportPan) {
                                    _ = viewportPanTransaction.commit()
                                } else {
                                    _ = gestureArbiter.commit(.verticalScroll)
                                }
                                panLastTranslation = 0
                            }
                    )
                }
            }
            .overlay(alignment: .topLeading) {
                Rectangle()
                    .fill(AstraTheme.accent)
                    .frame(width: 1.5, height: max(geometry.size.height - 47, 1))
                    .shadow(color: AstraTheme.accent.opacity(0.35), radius: 3)
                    .offset(x: labelWidth + layout.x(forSeconds: playheadTime), y: 47)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .topLeading) {
                if let activeSnapFrame {
                    Rectangle()
                        .fill(Color.cyan.opacity(0.95))
                        .frame(width: 1, height: max(geometry.size.height - 35, 1))
                        .shadow(color: Color.cyan.opacity(0.45), radius: 3)
                        .offset(x: labelWidth + layout.x(forFrame: activeSnapFrame, frameRate: frameRate), y: 35)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: clips.map(\.id)) { ids in
                if let selectedClipID, !ids.contains(selectedClipID) { self.selectedClipID = nil }
            }
            .onAppear {
                if !viewport.isConfigured {
                    viewport.seek(to: TimelineTimebase.frame(for: playheadTime, frameRate: frameRate))
                    viewport.updateGeometry(laneWidth: Double(laneWidth), frameRate: frameRate, duration: duration)
                    viewport.setFollowMode(.centered, frameRate: frameRate)
                } else {
                    viewport.updateGeometry(laneWidth: Double(laneWidth), frameRate: frameRate, duration: duration)
                }
            }
            .onChange(of: geometry.size.width) { _ in
                viewport.updateGeometry(laneWidth: Double(laneWidth), frameRate: frameRate, duration: duration)
            }
            .onChange(of: playbackState.frame) { frame in
                viewport.updatePlayback(frame: frame, frameRate: frameRate)
            }
            .onChange(of: currentTime) { time in
                viewport.seek(to: TimelineTimebase.frame(for: time, frameRate: frameRate))
            }
            .onChange(of: isViewportPanActive) { active in
                guard !active else { return }
                if let original = viewportPanTransaction.cancel() {
                    viewport = original
                    _ = gestureArbiter.cancel(.viewportPan)
                } else if gestureArbiter.owner == .verticalScroll {
                    _ = gestureArbiter.cancel(.verticalScroll)
                }
                panLastTranslation = 0
            }
            .onChange(of: isRulerScrubActive) { active in
                guard !active, let startTime = rulerStartPlayheadTime else { return }
                onSeek(startTime)
                viewport.seek(to: TimelineTimebase.frame(for: startTime, frameRate: frameRate))
                rulerStartPlayheadTime = nil
                rulerStartTime = nil
                lastFrameBoundaryHaptic = nil
                _ = gestureArbiter.cancel(.rulerScrub)
            }
            .onChange(of: isClipMoveGestureActive) { active in
                guard !active, draggingClipID != nil else { return }
                if let original = editViewportTransaction.cancel() { viewport = original }
                draggingClipID = nil
                clipDragStartFrame = nil
                clipDragTranslation = 0
                activeSnapFrame = nil
                lastFrameBoundaryHaptic = nil
                _ = gestureArbiter.cancel(.clipMove)
            }
            .onChange(of: isTrimGestureActive) { active in
                guard !active, draggingTrimClipID != nil else { return }
                if let original = editViewportTransaction.cancel() { viewport = original }
                draggingTrimClipID = nil
                draggingTrimEdge = nil
                trimTranslation = 0
                activeSnapFrame = nil
                lastFrameBoundaryHaptic = nil
                _ = gestureArbiter.cancel(.trim)
            }
            .onChange(of: isTrackReorderGestureActive) { active in
                guard !active, draggingLayerID != nil else { return }
                draggingLayerID = nil
                reorderTargetLayerID = nil
                layerDragTranslation = 0
                _ = gestureArbiter.cancel(.trackReorder)
            }
            .onChange(of: isRangeSelectionGestureActive) { active in
                guard !active, rangeSelectionAnchorIndex != nil else { return }
                selectedAssetIDs = rangeSelectionBaseIDs
                selectedAssetID = rangeSelectionBasePrimaryID
                isSelectionMode = rangeSelectionBaseMode
                rangeSelectionAnchorIndex = nil
                rangeSelectionBaseIDs.removeAll()
                rangeSelectionBasePrimaryID = nil
                _ = gestureArbiter.cancel(.rangeSelect)
            }
            .onChange(of: isKeyframeMoveGestureActive) { active in
                guard !active, draggingKeyframeID != nil else { return }
                resetKeyframeDrag(cancel: true)
            }
            )
        }
        .modifier(TimelinePinchZoomModifier(viewport: $viewport, gestureArbiter: $gestureArbiter, leadingInset: Double(labelWidth), trailingInset: Double(reorderControlWidth)))
        .background(AstraTheme.background)
        .alert("Go to Timecode", isPresented: $showingTimecodePrompt) {
            TextField("HH:MM:SS:FF", text: $timecodeInput)
            Button("Go") {
                if let frame = TimelineViewportModel.frame(fromTimecode: timecodeInput, frameRate: frameRate) {
                    viewport.seek(to: frame)
                    onSeek(TimelineTimebase.seconds(for: frame, frameRate: frameRate))
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter hours, minutes, seconds and frames.")
        }
        )
    }

    private func ruler(layout: TimelineCoordinateSpace, duration: Double) -> some View {
        HStack(spacing: 0) {
            Button {
                viewport.setFollowMode(.centered, frameRate: frameRate)
            } label: {
                Image(systemName: "scope")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(viewport.followMode == .off ? AstraTheme.secondaryText : AstraTheme.accent)
                    .frame(width: labelWidth, alignment: .center)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Center timeline on playhead")
            .contextMenu {
                Button("Fit Composition") {
                    viewport.fitComposition(duration: duration, laneWidth: Double(layout.laneWidth))
                }
                Button("Fit Selection") {
                    let selectedIDs = selectedAssetIDs.isEmpty
                        ? Set(selectedAssetID.map { [$0] } ?? [])
                        : selectedAssetIDs
                    let selectedClips = clips.filter { selectedIDs.contains($0.mediaID) }
                    if let first = selectedClips.map(\.startFrame).min(),
                       let last = selectedClips.map(\.endFrame).max() {
                        let lowerTime = TimelineTimebase.seconds(for: first, frameRate: frameRate)
                        let upperTime = TimelineTimebase.seconds(for: last, frameRate: frameRate)
                        let minimumSpan = 1.0 / Double(max(frameRate, 1))
                        let selectionRange = ClosedRange<Double>(
                            uncheckedBounds: (lower: lowerTime, upper: max(upperTime, lowerTime + minimumSpan))
                        )
                        viewport.fit(range: selectionRange, duration: duration, laneWidth: Double(layout.laneWidth))
                    }
                }
                Button("Previous Frame") {
                    viewport.stepFrames(-1)
                    onSeek(TimelineTimebase.seconds(for: viewport.playheadFrame, frameRate: frameRate))
                }
                Button("Next Frame") {
                    viewport.stepFrames(1)
                    onSeek(TimelineTimebase.seconds(for: viewport.playheadFrame, frameRate: frameRate))
                }
                Button("Previous Second") {
                    viewport.stepSeconds(-1, frameRate: frameRate)
                    onSeek(TimelineTimebase.seconds(for: viewport.playheadFrame, frameRate: frameRate))
                }
                Button("Next Second") {
                    viewport.stepSeconds(1, frameRate: frameRate)
                    onSeek(TimelineTimebase.seconds(for: viewport.playheadFrame, frameRate: frameRate))
                }
                Button("Go to Timecode…") { showingTimecodePrompt = true }
                Button("Follow Playhead (Center)") {
                    viewport.setFollowMode(.centered, frameRate: frameRate)
                }
                Button("Follow Playhead (Edge)") {
                    viewport.setFollowMode(.edge, frameRate: frameRate)
                }
                Button("Stop Following") {
                    viewport.setFollowMode(.off, frameRate: frameRate)
                }
            }

            let tickInterval = rulerTickInterval(for: layout.pointsPerSecond)
            let visibleHalfSpan = Double(layout.laneWidth / 2) / Double(max(layout.pointsPerSecond, 0.001))
            let firstTick = max(Int(floor((layout.viewportCenterTime - visibleHalfSpan) / tickInterval)), 0)
            let lastTick = min(Int(ceil((layout.viewportCenterTime + visibleHalfSpan) / tickInterval)), Int(ceil(duration / tickInterval)))
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    guard firstTick <= lastTick else { return }
                    for tick in firstTick...lastTick {
                        let tickTime = Double(tick) * tickInterval
                        let x = layout.x(forSeconds: tickTime)
                        let label = Text(rulerLabel(tickTime))
                            .font(.system(size: 7, weight: .medium, design: .monospaced))
                            .foregroundColor(AstraTheme.secondaryText)
                        context.draw(label, at: CGPoint(x: x, y: 8), anchor: .center)
                        var majorTick = Path()
                        majorTick.move(to: CGPoint(x: x, y: 20))
                        majorTick.addLine(to: CGPoint(x: x, y: 29))
                        context.stroke(majorTick, with: .color(AstraTheme.separator), lineWidth: 1)

                        if layout.pointsPerSecond >= 12 && tickInterval <= 5 {
                            for subdivision in 1..<6 {
                                let subX = layout.x(forSeconds: tickTime + tickInterval * Double(subdivision) / 6)
                                var minorTick = Path()
                                minorTick.move(to: CGPoint(x: subX, y: 25))
                                minorTick.addLine(to: CGPoint(x: subX, y: 29))
                                context.stroke(minorTick, with: .color(AstraTheme.separator.opacity(0.65)), lineWidth: 1)
                            }
                        }
                    }
                }
                .frame(width: layout.laneWidth, height: 35)

                ForEach(markers) { marker in
                    let markerColor = markerTint(marker.color)
                    Button {
                        onSeek(TimelineTimebase.seconds(for: marker.frame, frameRate: frameRate))
                        onSelectMarker(marker)
                    } label: {
                        VStack(spacing: 0) {
                            Image(systemName: "diamond.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(markerColor)
                            Rectangle().fill(markerColor.opacity(0.85)).frame(width: 1, height: 17)
                        }
                        .frame(width: 16, height: 28)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Marker at frame \(marker.frame), \(TimelineTimebase.timecode(for: marker.frame, frameRate: frameRate))")
                    .contextMenu {
                        Text("Frame \(marker.frame)")
                        Text("Time \(TimelineTimebase.timecode(for: marker.frame, frameRate: frameRate))")
                        Text("Timeline position \(marker.positionInFrames) frames")
                    }
                    .offset(x: layout.centeredX(forFrame: marker.frame, frameRate: frameRate, itemWidth: 16))
                }
            }
            .frame(width: layout.laneWidth, height: 35, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($isRulerScrubActive) { _, state, _ in state = true }
                    .onChanged { value in
                        if rulerStartTime == nil {
                            guard gestureArbiter.begin(.rulerScrub) else { return }
                            rulerStartPlayheadTime = playheadTime
                            lastFrameBoundaryHaptic = nil
                            rulerStartTime = layout.viewportCenterTime + Double(value.startLocation.x - layout.laneWidth / 2) / Double(max(layout.pointsPerSecond, 0.001))
                        }
                        guard gestureArbiter.owner == .rulerScrub else { return }
                        let delta = Double(value.translation.width) / Double(max(layout.pointsPerSecond, 0.001))
                        let targetTime = frameAlignedTime(max((rulerStartTime ?? layout.viewportCenterTime) - delta, 0))
                        emitFrameBoundaryHaptic(TimelineTimebase.frame(for: targetTime, frameRate: frameRate), frameRate: frameRate)
                        onScrub(targetTime)
                    }
                    .onEnded { _ in
                        guard gestureArbiter.commit(.rulerScrub) else { return }
                        rulerStartTime = nil
                        rulerStartPlayheadTime = nil
                        lastFrameBoundaryHaptic = nil
                        onSeek(playheadTime)
                    }
            )
            .frame(width: layout.laneWidth, height: 35)
            .overlay(alignment: .bottom) { Rectangle().fill(AstraTheme.separator).frame(height: 1) }
            Color.clear.frame(width: reorderControlWidth, height: 35)
        }
        .frame(height: 35)
        .background(AstraTheme.surface)
    }

    private var audioSectionHeader: some View {
        HStack(spacing: 7) {
            Image(systemName: "waveform").font(.system(size: 8, weight: .bold))
            Text("AUDIO TRACKS").font(.system(size: 7, weight: .bold, design: .monospaced)).tracking(1)
            Spacer()
        }
        .foregroundStyle(AstraTheme.secondaryText)
        .padding(.leading, 12)
        .frame(height: 17)
        .background(AstraTheme.surface.opacity(0.95))
        .overlay(alignment: .top) { Rectangle().fill(AstraTheme.separator).frame(height: 1) }
    }

    private func cacheStatusStrip(layout: TimelineCoordinateSpace) -> some View {
        let memoryFrames = cacheCoverageStore.ranges.filter { $0.level == .memory }
            .reduce(0) { $0 + max($1.endFrame - $1.startFrame, 0) }
        let diskFrames = cacheCoverageStore.ranges.filter { $0.level == .disk }
            .reduce(0) { $0 + max($1.endFrame - $1.startFrame, 0) }
        let playheadFrame = TimelineTimebase.frame(for: playheadTime, frameRate: frameRate)
        let memoryAtPlayhead = cacheCoverageStore.ranges.contains {
            $0.level == .memory && playheadFrame >= $0.startFrame && playheadFrame < $0.endFrame
        }
        let diskAtPlayhead = cacheCoverageStore.ranges.contains {
            $0.level == .disk && playheadFrame >= $0.startFrame && playheadFrame < $0.endFrame
        }

        return HStack(spacing: 0) {
            HStack(spacing: 2) {
                Circle()
                    .fill(memoryAtPlayhead ? Color.green : Color.green.opacity(0.35))
                    .frame(width: 5, height: 5)
                Text("M\(memoryFrames)")
                    .font(.system(size: 7, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.green)
                Circle()
                    .fill(diskAtPlayhead ? Color.blue : Color.blue.opacity(0.35))
                    .frame(width: 5, height: 5)
                Text("D\(diskFrames)")
                    .font(.system(size: 7, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.blue)
            }
            .padding(.leading, 8)
            .frame(width: labelWidth, alignment: .leading)

            Canvas { context, size in
                let width = max(size.width, 1)
                for range in cacheCoverageStore.ranges {
                    let startX = layout.x(forFrame: range.startFrame, frameRate: frameRate)
                    let endX = layout.x(forFrame: range.endFrame, frameRate: frameRate)
                    let left = max(min(startX, endX), 0)
                    let right = min(max(startX, endX), width)
                    guard right > left else { continue }
                    let rect = CGRect(x: left, y: 3, width: right - left, height: 5)
                    let color = range.level == .memory ? Color.green : Color.blue
                    context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                }

                let playheadX = layout.x(forSeconds: playheadTime)
                if playheadX >= 0 && playheadX <= width {
                    var marker = Path()
                    marker.move(to: CGPoint(x: playheadX, y: 1))
                    marker.addLine(to: CGPoint(x: playheadX, y: 10))
                    context.stroke(marker, with: .color(AstraTheme.accent), lineWidth: 1.5)
                }
            }
            .frame(width: layout.laneWidth, height: 12)
            .background(AstraTheme.elevated.opacity(0.55))
            .clipped()
        }
        .frame(height: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Cache. Memory frames: \(memoryFrames). Disk frames: \(diskFrames). " +
            "Playhead in memory: \(memoryAtPlayhead). Playhead on disk: \(diskAtPlayhead)."
        )
    }

    private func trackControls(for asset: MediaAsset) -> some View {
        let isVisible = visibleAssetIDs.contains(asset.id)
        let isSolo = soloAssetIDs.contains(asset.id)
        let isLocked = lockedAssetIDs.contains(asset.id)
        let isAudio = asset.kind == .audio
        return HStack(spacing: 1) {
            Button { onSetLayerVisible(asset.id, !isVisible) } label: {
                Image(systemName: isVisible ? "eye" : "eye.slash")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isVisible ? AstraTheme.secondaryText : .orange)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isVisible ? "Hide \(asset.originalName)" : "Show \(asset.originalName)")
            Button { onSetLayerSolo(asset.id, !isSolo) } label: {
                Text("S")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundStyle(isSolo ? AstraTheme.accent : AstraTheme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSolo ? "Unsolo \(asset.originalName)" : "Solo \(asset.originalName)")
            if isAudio {
                Button { onSetAudioMuted(asset.id, !mutedAudioAssetIDs.contains(asset.id)) } label: {
                    Image(systemName: mutedAudioAssetIDs.contains(asset.id) ? "speaker.slash" : "speaker.wave.2")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(mutedAudioAssetIDs.contains(asset.id) ? .orange : AstraTheme.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mutedAudioAssetIDs.contains(asset.id) ? "Unmute \(asset.originalName)" : "Mute \(asset.originalName)")
            }
            Button { onSetLayerLocked(asset.id, !isLocked) } label: {
                Image(systemName: isLocked ? "lock.fill" : "lock.open")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isLocked ? AstraTheme.accent : AstraTheme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isLocked ? "Unlock \(asset.originalName)" : "Lock \(asset.originalName)")
        }
        .frame(maxWidth: .infinity)
    }

    private func rootCompositionRow(layout: TimelineCoordinateSpace, duration: Double) -> some View {
        let startX = max(layout.x(forSeconds: 0), 0)
        let endX = min(layout.x(forSeconds: duration), layout.laneWidth)
        return HStack(spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(AstraTheme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("ROOT")
                        .font(.system(size: 6, weight: .heavy, design: .monospaced))
                        .foregroundStyle(AstraTheme.accent)
                    Text(compositionName)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(AstraTheme.primaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .frame(width: labelWidth, height: rowHeight)
            .background(AstraTheme.elevated)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 5).fill(AstraTheme.accent.opacity(0.10))
                RoundedRectangle(cornerRadius: 5).stroke(AstraTheme.accent.opacity(0.55), lineWidth: 1)
                Text("Composition range")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(AstraTheme.accent)
                    .padding(.horizontal, 6)
            }
            .frame(width: max(endX - startX, 1), height: 26)
            .offset(x: startX, y: 0)
            .frame(width: layout.laneWidth, height: rowHeight, alignment: .leading)
            .clipped()
            Image(systemName: "lock.fill")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(AstraTheme.subtleText)
                .frame(width: reorderControlWidth, height: rowHeight)
                .background(AstraTheme.elevated)
        }
        .background(AstraTheme.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(AstraTheme.accent.opacity(0.5)).frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(compositionName), root composition track")
    }

    private func trackRow(
        _ asset: MediaAsset,
        clips: [TimelineClip],
        index: Int,
        isPrimary: Bool,
        layout: TimelineCoordinateSpace
    ) -> some View {
        let selected = selectedAssetIDs.contains(asset.id) || selectedAssetID == asset.id
        let tint = color(for: asset.labelColor)
        let rowKeyframes = layerKeyframes[asset.id] ?? []
        let fps = TimelineTimebase.normalizedFrameRate(frameRate)

        return HStack(spacing: 0) {
            Button {
                selectLayer(asset.id)
            } label: {
                HStack(spacing: 3) {
                    Text(String(format: "%02d", index + 1))
                        .font(.system(size: 6, weight: .bold, design: .monospaced))
                        .foregroundStyle(selected ? AstraTheme.background : AstraTheme.secondaryText)
                        .frame(width: 11, height: 12)
                        .background(selected ? tint : AstraTheme.elevated, in: RoundedRectangle(cornerRadius: 3))
                    Image(systemName: icon(for: asset.kind))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(selected ? tint : AstraTheme.secondaryText)
                    Text(asset.originalName)
                        .font(.system(size: 7, weight: .medium))
                        .foregroundStyle(selected ? AstraTheme.primaryText : AstraTheme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if lockedAssetIDs.contains(asset.id) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 6, weight: .bold))
                            .foregroundStyle(AstraTheme.accent)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 4 + CGFloat(hierarchyDepth(for: asset.id)) * 8)
                .padding(.trailing, 4)
                .frame(width: trackNameWidth, height: rowHeight)
                .background(isPrimary ? AstraTheme.elevated.opacity(0.95) : (selected ? AstraTheme.elevated : AstraTheme.surface))
                .overlay(alignment: .leading) {
                    if isPrimary {
                        Rectangle().fill(AstraTheme.accent).frame(width: 2)
                    }
                }
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button { selectLayer(asset.id) } label: { Label(selected ? "Deselect Layer" : "Select Layer", systemImage: "cursorarrow") }
                Button {
                    isSelectionMode = true
                    selectedAssetIDs.insert(asset.id)
                    selectedAssetID = asset.id
                } label: { Label("Select Multiple", systemImage: "checkmark.circle.badge.plus") }
                if hasChildren(asset.id) {
                    Button {
                        toggleCollapsedLayer(asset.id)
                    } label: {
                        Label(
                            collapsedLayerIDs.contains(asset.id) ? "Expand Children" : "Collapse Children",
                            systemImage: collapsedLayerIDs.contains(asset.id) ? "chevron.down" : "chevron.right"
                        )
                    }
                }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 14)
                    .updating($isRangeSelectionGestureActive) { _, state, _ in state = true }
                    .onChanged { value in
                        guard value.startLocation.x <= trackNameWidth,
                              abs(value.translation.height) > abs(value.translation.width) * 1.2 else { return }
                        if rangeSelectionAnchorIndex == nil {
                            guard gestureArbiter.begin(.rangeSelect) else { return }
                            rangeSelectionAnchorIndex = index
                            rangeSelectionBaseIDs = selectedAssetIDs
                            rangeSelectionBasePrimaryID = selectedAssetID
                            rangeSelectionBaseMode = isSelectionMode
                            isSelectionMode = true
                        }
                        guard gestureArbiter.owner == .rangeSelect else { return }
                        let layerRows = orderedMedia
                        guard let anchor = rangeSelectionAnchorIndex, !layerRows.isEmpty else { return }
                        let delta = Int((value.translation.height / rowHeight).rounded())
                        let target = min(max(anchor + delta, 0), layerRows.count - 1)
                        selectedAssetIDs = TimelineLayerSelection.rangeSelection(
                            layerIDs: layerRows.map(\.id),
                            anchorIndex: anchor,
                            targetIndex: target,
                            adding: rangeSelectionBaseIDs
                        )
                        selectedAssetID = asset.id
                    }
                    .onEnded { _ in
                        _ = gestureArbiter.commit(.rangeSelect)
                        rangeSelectionAnchorIndex = nil
                        rangeSelectionBaseIDs.removeAll()
                        rangeSelectionBasePrimaryID = nil
                    }
            )
            .accessibilityHint("Swipe vertically in the layer column to select a range")
            .accessibilityAction(named: Text("Select Layer")) {
                selectLayer(asset.id)
            }

            if hasChildren(asset.id) {
                Button { toggleCollapsedLayer(asset.id) } label: {
                    Image(systemName: collapsedLayerIDs.contains(asset.id) ? "chevron.right" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(AstraTheme.secondaryText)
                        .frame(width: hierarchyControlWidth, height: rowHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(collapsedLayerIDs.contains(asset.id) ? "Expand child layers" : "Collapse child layers")
            } else {
                Color.clear.frame(width: hierarchyControlWidth, height: rowHeight)
                    .accessibilityHidden(true)
            }

            trackControls(for: asset)
                .frame(width: trackControlWidth, height: rowHeight)
                .background(isPrimary ? AstraTheme.elevated.opacity(0.95) : AstraTheme.surface)

            ZStack(alignment: .topLeading) {
                Color.clear
                    .frame(width: layout.laneWidth, height: rowHeight)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedAssetID = nil
                        selectedAssetIDs.removeAll()
                        isSelectionMode = false
                    }

                ForEach(clips) { clip in
                    let startSeconds = TimelineTimebase.seconds(for: clip.startFrame, frameRate: fps)
                    let durationSeconds = Double(clip.durationFrames) / Double(fps)
                    let clipWidth = max(CGFloat(durationSeconds) * layout.pointsPerSecond, 10)
                    let moving = draggingClipID == clip.id
                    let clipSelected = selectedClipID == clip.id
                    let moveDeltaFrames = moving
                        ? layout.frameDelta(forTranslation: clipDragTranslation, frameRate: fps)
                        : 0
                    let moveTargetFrame = moving
                        ? snappedFrame(
                            TimelineEngine.destinationFrame(startFrame: clipDragStartFrame ?? clip.startFrame, offset: moveDeltaFrames),
                            excluding: clip.id,
                            frameRate: fps
                        )
                        : clip.startFrame
                    let movePreviewOffset = moving
                        ? CGFloat(moveTargetFrame - clip.startFrame) / CGFloat(fps) * layout.pointsPerSecond
                        : 0
                    let clipOffset = max(
                        layout.x(forSeconds: startSeconds) + movePreviewOffset,
                        layout.x(forFrame: 0, frameRate: fps)
                    )
                    let trimming = draggingTrimClipID == clip.id
                    let trimDeltaFrames = trimming
                        ? layout.frameDelta(forTranslation: trimTranslation, frameRate: fps)
                        : 0
                    let leadingTarget = min(
                        max(
                            snappedFrame(
                                TimelineEngine.destinationFrame(startFrame: clip.startFrame, offset: trimDeltaFrames),
                                excluding: clip.id,
                                frameRate: fps
                            ),
                            clip.minimumStartFrame
                        ),
                        max(clip.endFrame - 1, 0)
                    )
                    let trailingTarget = min(
                        max(
                            TimelineEngine.destinationFrame(startFrame: clip.startFrame, offset: 1),
                            snappedFrame(
                                TimelineEngine.destinationFrame(startFrame: clip.endFrame, offset: trimDeltaFrames),
                                excluding: clip.id,
                                frameRate: fps
                            )
                        ),
                        clip.maximumEndFrame
                    )
                    let leadingDelta = trimming && draggingTrimEdge == .leading
                        ? CGFloat(leadingTarget - clip.startFrame) / CGFloat(fps) * layout.pointsPerSecond
                        : 0
                    let trailingDelta = trimming && draggingTrimEdge == .trailing
                        ? CGFloat(trailingTarget - clip.endFrame) / CGFloat(fps) * layout.pointsPerSecond
                        : 0
                    let visibleOffset = clipOffset + leadingDelta
                    let visibleWidth = max(clipWidth - leadingDelta + trailingDelta, 10)

                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(clipSelected ? tint.opacity(0.30) : tint.opacity(0.16))
                        if asset.kind == .audio, let waveform = waveforms[asset.id] {
                            let startFraction = min(max(Double(clip.sourceStartFrame) / Double(fps) / max(waveform.durationSeconds, 0.001), 0), 1)
                            let sourceDuration = Double(clip.durationFrames) * clip.playbackRate / Double(fps)
                            let endFraction = min(max(startFraction + sourceDuration / max(waveform.durationSeconds, 0.001), startFraction), 1)
                            AudioWaveformShape(
                                samples: waveform.samples,
                                startFraction: startFraction,
                                endFraction: endFraction,
                                reversed: clip.reversesPlayback
                            )
                            .stroke(tint.opacity(clipSelected ? 0.95 : 0.72), lineWidth: 0.8)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                        }
                        HStack(spacing: 5) {
                            Capsule().fill(tint).frame(width: 3, height: 18)
                            if asset.kind == .audio {
                                Image(systemName: "waveform").font(.system(size: 9, weight: .bold))
                            }
                            if asset.previewProxyPath != nil {
                                Text("P").font(.system(size: 6, weight: .heavy, design: .monospaced))
                                    .foregroundStyle(AstraTheme.accent).padding(.horizontal, 3).padding(.vertical, 2)
                                    .background(AstraTheme.accent.opacity(0.14), in: Capsule())
                                    .accessibilityLabel("540p preview proxy available")
                            }
                            Text(asset.originalName)
                                .font(.system(size: 8, weight: .semibold))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                        }
                        .foregroundStyle(clipSelected ? tint : AstraTheme.primaryText)
                        .padding(.horizontal, 6)
                    }
                    .frame(width: visibleWidth, height: 32)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(clipSelected ? tint : tint.opacity(0.42), lineWidth: clipSelected ? 1.8 : 0.8))
                    .overlay(alignment: .leading) {
                        trimHandle(clip: clip, edge: .leading, layout: layout)
                    }
                    .overlay(alignment: .trailing) {
                        trimHandle(clip: clip, edge: .trailing, layout: layout)
                    }
                    .offset(x: max(visibleOffset, layout.x(forFrame: 0, frameRate: fps)), y: 4)
                    .contentShape(Rectangle())
                    .onTapGesture { selectedClipID = clip.id }
                    .gesture(
                        DragGesture(minimumDistance: 5)
                            .updating($isClipMoveGestureActive) { _, state, _ in state = true }
                            .onChanged { value in
                                guard draggingTrimClipID == nil,
                                      !lockedAssetIDs.contains(asset.id),
                                      abs(value.translation.width) > abs(value.translation.height) else { return }
                                if draggingClipID != clip.id {
                                    guard gestureArbiter.begin(.clipMove) else { return }
                                    _ = editViewportTransaction.begin(with: viewport)
                                    onBeginEditTransaction()
                                    lastFrameBoundaryHaptic = nil
                                    draggingClipID = clip.id
                                    clipDragStartFrame = clip.startFrame
                                }
                                guard gestureArbiter.owner == .clipMove else { return }
                                let origin = clipDragStartFrame ?? clip.startFrame
                                let dragX = layout.x(forFrame: clip.startFrame, frameRate: fps)
                                    + value.startLocation.x + value.translation.width
                                viewport.autoScroll(pointerX: Double(dragX))
                                editViewportTransaction.updatePreview(viewport)
                                let delta = layout.frameDelta(forTranslation: value.translation.width, frameRate: fps)
                                let candidateFrame = max(TimelineEngine.destinationFrame(startFrame: origin, offset: delta), 0)
                                emitFrameBoundaryHaptic(candidateFrame, frameRate: fps)
                                let nextSnapFrame = snapCandidateFrame(candidateFrame, excluding: clip.id, frameRate: fps)
                                setActiveSnapFrame(nextSnapFrame)
                                clipDragTranslation = value.translation.width
                            }
                            .onEnded { value in
                                guard gestureArbiter.owner == .clipMove,
                                      draggingClipID == clip.id,
                                      let origin = clipDragStartFrame else {
                                    if draggingClipID == clip.id { onCommitEditTransaction() }
                                    draggingClipID = nil
                                    clipDragTranslation = 0
                                    activeSnapFrame = nil
                                    return
                                }
                                let delta = layout.frameDelta(forTranslation: value.translation.width, frameRate: fps)
                                let target = snappedFrame(TimelineEngine.destinationFrame(startFrame: origin, offset: delta), excluding: clip.id, frameRate: fps)
                                onMoveClip(clip.id, target, true)
                                onCommitEditTransaction()
                                _ = gestureArbiter.commit(.clipMove)
                                _ = editViewportTransaction.commit()
                                emitTimelineHaptic(.medium)
                                draggingClipID = nil
                                clipDragStartFrame = nil
                                clipDragTranslation = 0
                                activeSnapFrame = nil
                                lastFrameBoundaryHaptic = nil
                            }
                    )
                    .accessibilityLabel("\(asset.originalName) clip")
                    .accessibilityValue("Starts at frame \(clip.startFrame), ends at frame \(clip.endFrame)")
                    .accessibilityHint("Adjust to move this clip one frame at a time")
                    .accessibilityAdjustableAction { direction in
                        let delta = direction == .increment ? 1 : -1
                        let target = max(TimelineEngine.destinationFrame(startFrame: clip.startFrame, offset: delta), 0)
                        onMoveClip(clip.id, target, true)
                        emitTimelineHaptic(.medium)
                    }
                }

                ForEach(rowKeyframes) { keyframe in
                    let layerStart = layerStartFrames[asset.id] ?? 0
                    let isKeyframeSelected = selectedKeyframeIDs.contains(keyframe.id)
                    let isDraggingKeyframe = draggingKeyframeID != nil
                        && keyframeDragLayerID == asset.id
                        && keyframeDragIDs.contains(keyframe.id)
                    let previewLocalFrame = isDraggingKeyframe
                        ? TimelineEngine.destinationFrame(startFrame: keyframe.frame, offset: keyframeDragDelta)
                        : keyframe.frame
                    AnyView(
                    Image(systemName: "diamond.fill")
                        .font(.system(size: isKeyframeSelected ? 10 : 8, weight: .bold))
                        .foregroundStyle(isKeyframeSelected ? AstraTheme.primaryText : AstraTheme.accent)
                        .frame(width: 18, height: 22)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectTimelineKeyframe(keyframe, layerID: asset.id)
                            onSeek(TimelineTimebase.seconds(
                                for: TimelineKeyframeEditing.compositionFrame(localFrame: keyframe.frame, layerStartFrame: layerStart),
                                frameRate: fps
                            ))
                        }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction(.default) {
                            selectTimelineKeyframe(keyframe, layerID: asset.id)
                            onSeek(TimelineTimebase.seconds(
                                for: TimelineKeyframeEditing.compositionFrame(localFrame: keyframe.frame, layerStartFrame: layerStart),
                                frameRate: fps
                            ))
                        }
                    .gesture(
                        DragGesture(minimumDistance: 3)
                            .updating($isKeyframeMoveGestureActive) { _, state, _ in state = true }
                            .onChanged { value in
                                updateKeyframeDrag(
                                    keyframe,
                                    layerID: asset.id,
                                    rowKeyframes: rowKeyframes,
                                    translation: value.translation.width,
                                    layout: layout,
                                    frameRate: fps
                                )
                            }
                            .onEnded { value in
                                finishKeyframeDrag(
                                    keyframe,
                                    layerID: asset.id,
                                    rowKeyframes: rowKeyframes,
                                    translation: value.translation.width,
                                    layout: layout,
                                    frameRate: fps
                                )
                            }
                    )
                    .contextMenu {
                        Button("Select Keyframe") {
                            isKeyframeMultiSelectEnabled = false
                            selectTimelineKeyframe(keyframe, layerID: asset.id)
                        }
                        Button(isKeyframeMultiSelectEnabled ? "Toggle Keyframe Selection" : "Enable Multi-Select") {
                            if isKeyframeMultiSelectEnabled {
                                selectTimelineKeyframe(keyframe, layerID: asset.id)
                            } else {
                                isKeyframeMultiSelectEnabled = true
                                selectTimelineKeyframe(keyframe, layerID: asset.id, forceAdd: true)
                            }
                        }
                        Divider()
                        Button("Copy Selected Keyframes") {
                            let ids = selectedKeyframeIDs.isEmpty ? [keyframe.id] : selectedKeyframeIDs
                            copiedTimelineKeyframes = rowKeyframes.filter { ids.contains($0.id) }
                        }
                        Button("Paste at Playhead") {
                            pasteTimelineKeyframes(into: asset.id, rowKeyframes: rowKeyframes, layerStartFrame: layerStart)
                        }
                        .disabled(copiedTimelineKeyframes.isEmpty)
                        Button("Delete Selected Keyframes", role: .destructive) {
                            deleteTimelineKeyframes(layerID: asset.id, rowKeyframes: rowKeyframes, fallbackID: keyframe.id)
                        }
                    }
                    .offset(
                        x: layout.centeredX(
                            forLocalFrame: previewLocalFrame,
                            layerStartFrame: layerStart,
                            frameRate: fps,
                            itemWidth: 18
                        ),
                        y: 0
                    )
                    .accessibilityLabel("\(keyframe.property) keyframe at local frame \(keyframe.frame)")
                    .accessibilityValue(isKeyframeSelected ? "Selected" : "Not selected")
                    .accessibilityHint("Drag to move. Use the context menu to copy, paste or delete.")
                    )
                }
            }
            .frame(width: layout.laneWidth, height: rowHeight, alignment: .topLeading)
            .background(isPrimary ? AstraTheme.surface.opacity(0.75) : AstraTheme.background.opacity(0.8))
            .clipped()
            reorderHandle(for: asset, selected: selected, isPrimary: isPrimary)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(AstraTheme.separator).frame(height: 1) }
        .overlay(alignment: .top) {
            if reorderTargetLayerID == asset.id, draggingLayerID != asset.id {
                Rectangle().fill(AstraTheme.accent).frame(height: 2).padding(.leading, labelWidth)
            }
        }
        .offset(y: draggingLayerID == asset.id ? layerDragTranslation : 0)
    }

    private func reorderTargetID(for asset: MediaAsset, translationY: CGFloat) -> UUID? {
        let parentID = layerParentIDs[asset.id]
        let group = orderedMedia.filter {
            ($0.kind == .audio) == (asset.kind == .audio) && layerParentIDs[$0.id] == parentID
        }
        guard let currentIndex = group.firstIndex(where: { $0.id == asset.id }), !group.isEmpty else { return nil }
        let rowDelta = Int((translationY / rowHeight).rounded())
        let targetIndex = min(max(currentIndex + rowDelta, 0), group.count - 1)
        return group[targetIndex].id
    }
    
    private func reorderHandle(for asset: MediaAsset, selected: Bool, isPrimary: Bool) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(selected ? AstraTheme.accent : AstraTheme.secondaryText)
            .frame(width: reorderControlWidth, height: rowHeight)
            .background(isPrimary ? AstraTheme.elevated.opacity(0.95) : (selected ? AstraTheme.elevated : AstraTheme.surface))
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .updating($isTrackReorderGestureActive) { _, state, _ in state = true }
                    .onChanged { value in
                        guard !lockedAssetIDs.contains(asset.id) else { return }
                        if draggingLayerID != asset.id {
                            guard gestureArbiter.begin(.trackReorder) else { return }
                            onBeginEditTransaction()
                        }
                        guard gestureArbiter.owner == .trackReorder else { return }
                        draggingLayerID = asset.id
                        layerDragTranslation = value.translation.height
                        reorderTargetLayerID = reorderTargetID(for: asset, translationY: value.translation.height)
                    }
                    .onEnded { value in
                        if gestureArbiter.owner == .trackReorder,
                           !lockedAssetIDs.contains(asset.id),
                           let targetID = reorderTargetID(for: asset, translationY: value.translation.height) {
                            onReorderLayer(asset.id, targetID)
                            emitTimelineHaptic(.medium)
                        }
                        if draggingLayerID == asset.id { onCommitEditTransaction() }
                        _ = gestureArbiter.commit(.trackReorder)
                        draggingLayerID = nil
                        reorderTargetLayerID = nil
                        layerDragTranslation = 0
                    }
            )
            .accessibilityLabel("Reorder \(asset.originalName)")
            .accessibilityValue("Track position \((orderedMedia.firstIndex(where: { $0.id == asset.id }) ?? 0) + 1)")
            .accessibilityHint("Drag vertically or adjust to change this layer position")
            .accessibilityAdjustableAction { direction in
                let translation = direction == .increment ? rowHeight : -rowHeight
                guard let targetID = reorderTargetID(for: asset, translationY: translation) else { return }
                onReorderLayer(asset.id, targetID)
                emitTimelineHaptic(.medium)
            }
    }

    private func trimHandle(
        clip: TimelineClip,
        edge: TimelineTrimEdge,
        layout: TimelineCoordinateSpace
    ) -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.96))
            .frame(width: 3, height: 27)
            .overlay(Capsule().stroke(Color.black.opacity(0.25), lineWidth: 0.5))
            .frame(width: 5, height: 28)
            .frame(width: 24, height: 44)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .updating($isTrimGestureActive) { _, state, _ in state = true }
                    .onChanged { value in
                        guard !lockedAssetIDs.contains(clip.mediaID) else {
                            if draggingTrimClipID == clip.id && draggingTrimEdge == edge {
                                onCommitEditTransaction()
                            }
                            if gestureArbiter.cancel(.trim),
                               let original = editViewportTransaction.cancel() {
                                viewport = original
                            }
                            draggingTrimClipID = nil
                            draggingTrimEdge = nil
                            trimTranslation = 0
                            activeSnapFrame = nil
                            return
                        }
                        if draggingTrimClipID != clip.id || draggingTrimEdge != edge {
                            guard gestureArbiter.begin(.trim) else { return }
                            _ = editViewportTransaction.begin(with: viewport)
                            onBeginEditTransaction()
                            lastFrameBoundaryHaptic = nil
                            draggingTrimClipID = clip.id
                            draggingTrimEdge = edge
                        }
                        guard gestureArbiter.owner == .trim else { return }
                        let edgeOriginX = edge == .leading
                            ? layout.x(forFrame: clip.startFrame, frameRate: frameRate)
                            : layout.x(forFrame: clip.endFrame, frameRate: frameRate)
                        viewport.autoScroll(pointerX: Double(edgeOriginX + value.startLocation.x + value.translation.width))
                        editViewportTransaction.updatePreview(viewport)
                        let delta = layout.frameDelta(forTranslation: value.translation.width, frameRate: frameRate)
                        let proposedFrame = edge == .leading
                            ? TimelineEngine.destinationFrame(startFrame: clip.startFrame, offset: delta)
                            : TimelineEngine.destinationFrame(startFrame: clip.endFrame, offset: delta)
                        emitFrameBoundaryHaptic(proposedFrame, frameRate: frameRate)
                        let snapCandidate = snapCandidateFrame(proposedFrame, excluding: clip.id, frameRate: frameRate)
                        switch edge {
                        case .leading:
                            setActiveSnapFrame(snapCandidate.flatMap {
                                $0 >= clip.minimumStartFrame && $0 < clip.endFrame ? $0 : nil
                            })
                        case .trailing:
                            setActiveSnapFrame(snapCandidate.flatMap {
                                $0 > clip.startFrame && $0 <= clip.maximumEndFrame ? $0 : nil
                            })
                        }
                        trimTranslation = value.translation.width
                    }
                    .onEnded { value in
                        guard gestureArbiter.owner == .trim,
                              draggingTrimClipID == clip.id,
                              draggingTrimEdge == edge else {
                            if draggingTrimClipID == clip.id && draggingTrimEdge == edge {
                                onCommitEditTransaction()
                            }
                            return
                        }
                        guard !lockedAssetIDs.contains(clip.mediaID) else {
                            onCommitEditTransaction()
                            _ = gestureArbiter.cancel(.trim)
                            if let original = editViewportTransaction.cancel() { viewport = original }
                            draggingTrimClipID = nil
                            draggingTrimEdge = nil
                            trimTranslation = 0
                            activeSnapFrame = nil
                            return
                        }
                        let delta = layout.frameDelta(forTranslation: value.translation.width, frameRate: frameRate)
                        let target: Int
                        switch edge {
                        case .leading:
                            let proposedFrame = TimelineEngine.destinationFrame(startFrame: clip.startFrame, offset: delta)
                            let proposed = snappedFrame(proposedFrame, excluding: clip.id, frameRate: frameRate)
                            target = min(max(proposed, 0), max(clip.endFrame - 1, 0))
                        case .trailing:
                            let proposedFrame = TimelineEngine.destinationFrame(startFrame: clip.endFrame, offset: delta)
                            let proposed = snappedFrame(proposedFrame, excluding: clip.id, frameRate: frameRate)
                            target = max(TimelineEngine.destinationFrame(startFrame: clip.startFrame, offset: 1), proposed)
                        }
                        onTrimClip(clip.id, edge, target)
                        onCommitEditTransaction()
                        _ = gestureArbiter.commit(.trim)
                        _ = editViewportTransaction.commit()
                        emitTimelineHaptic(.medium)
                        draggingTrimClipID = nil
                        draggingTrimEdge = nil
                        trimTranslation = 0
                        activeSnapFrame = nil
                        lastFrameBoundaryHaptic = nil
                    }
            )
            .accessibilityLabel(edge == .leading ? "Trim clip start" : "Trim clip end")
            .accessibilityValue("Frame \(edge == .leading ? clip.startFrame : clip.endFrame)")
            .accessibilityHint("Adjust to trim one frame at a time")
            .accessibilityAdjustableAction { direction in
                let delta = direction == .increment ? 1 : -1
                let target: Int
                switch edge {
                case .leading:
                    target = min(
                        max(TimelineEngine.destinationFrame(startFrame: clip.startFrame, offset: delta), clip.minimumStartFrame),
                        max(clip.endFrame - 1, 0)
                    )
                case .trailing:
                    target = min(
                        max(
                            TimelineEngine.destinationFrame(startFrame: clip.endFrame, offset: delta),
                            TimelineEngine.destinationFrame(startFrame: clip.startFrame, offset: 1)
                        ),
                        clip.maximumEndFrame
                    )
                }
                onTrimClip(clip.id, edge, target)
                emitTimelineHaptic(.medium)
            }
    }

    private func selectTimelineKeyframe(_ keyframe: TimelineKeyframe, layerID: UUID, forceAdd: Bool = false) {
        if selectedKeyframeProperty != keyframe.property || selectedKeyframeLayerID != layerID {
            selectedKeyframeIDs.removeAll()
        }
        selectedKeyframeLayerID = layerID
        selectedKeyframeProperty = keyframe.property
        if forceAdd {
            selectedKeyframeIDs.insert(keyframe.id)
        } else if isKeyframeMultiSelectEnabled {
            if selectedKeyframeIDs.contains(keyframe.id) {
                selectedKeyframeIDs.remove(keyframe.id)
            } else {
                selectedKeyframeIDs.insert(keyframe.id)
            }
        } else {
            selectedKeyframeIDs = [keyframe.id]
        }
        selectedAssetID = layerID
        selectedAssetIDs = [layerID]
        isSelectionMode = false
    }

    private func updateKeyframeDrag(
        _ keyframe: TimelineKeyframe,
        layerID: UUID,
        rowKeyframes: [TimelineKeyframe],
        translation: CGFloat,
        layout: TimelineCoordinateSpace,
        frameRate: Int
    ) {
        guard !lockedAssetIDs.contains(layerID) else { return }
        if draggingKeyframeID != keyframe.id || keyframeDragLayerID != layerID {
            guard gestureArbiter.begin(.keyframeMove) else { return }
            onBeginEditTransaction()
            if selectedKeyframeProperty != keyframe.property || selectedKeyframeLayerID != layerID {
                selectedKeyframeIDs.removeAll()
                selectedKeyframeProperty = keyframe.property
                selectedKeyframeLayerID = layerID
            }
            if !selectedKeyframeIDs.contains(keyframe.id) {
                if isKeyframeMultiSelectEnabled {
                    selectedKeyframeIDs.insert(keyframe.id)
                } else {
                    selectedKeyframeIDs = [keyframe.id]
                }
            }
            keyframeDragLayerID = layerID
            keyframeDragBaseline = rowKeyframes
            keyframeDragIDs = Set(rowKeyframes.filter {
                selectedKeyframeIDs.contains($0.id) && $0.property == keyframe.property
            }.map(\.id))
            draggingKeyframeID = keyframe.id
        }
        guard gestureArbiter.owner == .keyframeMove,
              let baseline = keyframeDragBaseline.first(where: { $0.id == keyframe.id }) else { return }

        let rawDelta = layout.frameDelta(forTranslation: translation, frameRate: frameRate)
        let proposedLocalFrame = TimelineEngine.destinationFrame(startFrame: baseline.frame, offset: rawDelta)
        let layerStart = layerStartFrames[layerID] ?? 0
        let proposedCompositionFrame = TimelineKeyframeEditing.compositionFrame(
            localFrame: proposedLocalFrame,
            layerStartFrame: layerStart
        )
        let occupiedFrames = Set(rowKeyframes.filter {
            $0.property == keyframe.property && !keyframeDragIDs.contains($0.id)
        }.map {
            TimelineKeyframeEditing.compositionFrame(localFrame: $0.frame, layerStartFrame: layerStart)
        })
        let candidates = keyframeSnapCandidates(excluding: keyframeDragIDs, frameRate: frameRate)
            .filter { !occupiedFrames.contains($0) }
        let snappedCompositionFrame = TimelineEngine.nearestSnapCandidateFrame(
            proposedCompositionFrame,
            candidates: candidates,
            tolerance: max(frameRate / 8, 1)
        )
        let requestedDelta: Int
        if let snappedCompositionFrame {
            let snappedLocalFrame = TimelineKeyframeEditing.localFrame(
                compositionFrame: snappedCompositionFrame,
                layerStartFrame: layerStart
            )
            requestedDelta = snappedLocalFrame - baseline.frame
        } else {
            requestedDelta = rawDelta
        }
        keyframeDragDelta = TimelineKeyframeEditing.resolvedFrameDelta(
            keyframeDragBaseline,
            ids: keyframeDragIDs,
            requestedDelta: requestedDelta
        )
        let actualLocalFrame = TimelineEngine.destinationFrame(startFrame: baseline.frame, offset: keyframeDragDelta)
        let actualCompositionFrame = TimelineKeyframeEditing.compositionFrame(
            localFrame: actualLocalFrame,
            layerStartFrame: layerStart
        )
        setActiveSnapFrame(
            snappedCompositionFrame == actualCompositionFrame ? snappedCompositionFrame : nil
        )
    }

    private func finishKeyframeDrag(
        _ keyframe: TimelineKeyframe,
        layerID: UUID,
        rowKeyframes: [TimelineKeyframe],
        translation: CGFloat,
        layout: TimelineCoordinateSpace,
        frameRate: Int
    ) {
        guard gestureArbiter.owner == .keyframeMove,
              draggingKeyframeID == keyframe.id,
              keyframeDragLayerID == layerID else {
            if draggingKeyframeID == keyframe.id { onCommitEditTransaction() }
            resetKeyframeDrag(cancel: false)
            return
        }
        updateKeyframeDrag(
            keyframe,
            layerID: layerID,
            rowKeyframes: rowKeyframes,
            translation: translation,
            layout: layout,
            frameRate: frameRate
        )
        let updated = TimelineKeyframeEditing.moving(
            keyframeDragBaseline,
            ids: keyframeDragIDs,
            by: keyframeDragDelta
        )
        onEditLayerKeyframes(layerID, updated)
        onCommitEditTransaction()
        _ = gestureArbiter.commit(.keyframeMove)
        resetKeyframeDrag(cancel: false)
    }

    private func resetKeyframeDrag(cancel: Bool) {
        if cancel {
            _ = gestureArbiter.cancel(.keyframeMove)
            if draggingKeyframeID != nil { onCommitEditTransaction() }
        }
        draggingKeyframeID = nil
        keyframeDragLayerID = nil
        keyframeDragBaseline.removeAll()
        keyframeDragIDs.removeAll()
        keyframeDragDelta = 0
        setActiveSnapFrame(nil)
    }

    private func keyframeSnapCandidates(excluding ids: Set<UUID>, frameRate: Int) -> [Int] {
        var candidates: [Int] = []
        if clipSnappingEnabled {
            candidates += clips.flatMap { [$0.startFrame, $0.endFrame] }
            candidates += layerKeyframes.flatMap { layerID, frames in
                let layerStart = layerStartFrames[layerID] ?? 0
                return frames.filter { !ids.contains($0.id) }.map {
                    TimelineKeyframeEditing.compositionFrame(localFrame: $0.frame, layerStartFrame: layerStart)
                }
            }
        }
        if magneticTimelineEnabled {
            candidates += markers.map(\.frame)
            candidates.append(viewport.playheadFrame)
            candidates.append(0)
            candidates.append(max(TimelineTimebase.frame(for: duration, frameRate: frameRate), 0))
        }
        return Array(Set(candidates)).sorted()
    }

    private func pasteTimelineKeyframes(into layerID: UUID, rowKeyframes: [TimelineKeyframe], layerStartFrame: Int) {
        guard !copiedTimelineKeyframes.isEmpty, !lockedAssetIDs.contains(layerID) else { return }
        let origin = copiedTimelineKeyframes.map(\.frame).min() ?? 0
        let pasteFrame = TimelineKeyframeEditing.localFrame(
            compositionFrame: viewport.playheadFrame,
            layerStartFrame: layerStartFrame
        )
        let pasted = copiedTimelineKeyframes.map { source -> TimelineKeyframe in
            var copy = source
            copy.id = UUID()
            copy.frame = TimelineEngine.destinationFrame(startFrame: pasteFrame, offset: source.frame - origin)
            return copy
        }
        let pastedIDs = Set(pasted.map(\.id))
        let pastedFrames = Set(pasted.map { "\($0.property)|\($0.frame)" })
        let retained = rowKeyframes.filter { !pastedFrames.contains("\($0.property)|\($0.frame)") }
        let updated = TimelineKeyframeEditing.canonicalized(retained + pasted, preferring: pastedIDs)
        onEditLayerKeyframes(layerID, updated)
        selectedKeyframeProperty = pasted.first?.property ?? selectedKeyframeProperty
        selectedKeyframeIDs = pastedIDs
        isKeyframeMultiSelectEnabled = pasted.count > 1
    }

    private func deleteTimelineKeyframes(layerID: UUID, rowKeyframes: [TimelineKeyframe], fallbackID: UUID) {
        guard !lockedAssetIDs.contains(layerID) else { return }
        let ids = selectedKeyframeIDs.isEmpty ? Set([fallbackID]) : selectedKeyframeIDs
        let updated = rowKeyframes.filter { !ids.contains($0.id) }
        onEditLayerKeyframes(layerID, updated)
        selectedKeyframeIDs.subtract(ids)
    }

    private func snapCandidates(excluding clipID: UUID, frameRate: Int) -> [Int] {
        var candidates: [Int] = []
        if clipSnappingEnabled {
            candidates += clips
                .filter { $0.id != clipID }
                .flatMap { [$0.startFrame, $0.endFrame] }
        }
        if clipSnappingEnabled {
            candidates += layerKeyframes.map { layerID, frames in
                let layerStart = layerStartFrames[layerID] ?? 0
                return frames.map { TimelineKeyframeEditing.compositionFrame(localFrame: $0.frame, layerStartFrame: layerStart) }
            }.flatMap { $0 }
        }
        if magneticTimelineEnabled {
            candidates += markers.map(\.frame)
            candidates.append(TimelineTimebase.frame(for: playheadTime, frameRate: frameRate))
            candidates.append(0)
            candidates.append(max(TimelineTimebase.frame(for: duration, frameRate: frameRate), 0))
        }
        return Array(Set(candidates)).sorted()
    }

    private func snapCandidateFrame(_ proposedFrame: Int, excluding clipID: UUID, frameRate: Int) -> Int? {
        TimelineEngine.nearestSnapCandidateFrame(
            proposedFrame,
            candidates: snapCandidates(excluding: clipID, frameRate: frameRate),
            tolerance: max(frameRate / 8, 1)
        )
    }

    private func snappedFrame(_ proposedFrame: Int, excluding clipID: UUID, frameRate: Int) -> Int {
        TimelineEngine.snappedFrame(
            proposedFrame,
            candidates: snapCandidates(excluding: clipID, frameRate: frameRate),
            tolerance: max(frameRate / 8, 1)
        )
    }

    private func selectLayer(_ id: UUID) {
        if selectedAssetID != id {
            selectedKeyframeLayerID = nil
            selectedKeyframeIDs.removeAll()
            selectedKeyframeProperty = ""
        }
        if isSelectionMode {
            if selectedAssetIDs.contains(id) {
                selectedAssetIDs.remove(id)
            } else {
                selectedAssetIDs.insert(id)
            }
            selectedAssetID = TimelineLayerSelection.primarySelection(
                layerIDs: orderedMedia.map(\.id),
                selectedIDs: selectedAssetIDs,
                preferredID: selectedAssetID == id ? nil : id
            )
        } else {
            let isCurrent = selectedAssetID == id
            selectedAssetID = isCurrent ? nil : id
            selectedAssetIDs = isCurrent ? [] : [id]
        }
    }

    private func keyframeTrackRow(layout: TimelineCoordinateSpace) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("KEYFRAMES")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(AstraTheme.secondaryText)
                Spacer(minLength: 0)
                Button(isKeyframeMultiSelectEnabled ? "DONE" : "MULTI") {
                    isKeyframeMultiSelectEnabled.toggle()
                    if !isKeyframeMultiSelectEnabled, selectedKeyframeIDs.count > 1 {
                        selectedKeyframeIDs = selectedKeyframeIDs.sorted { $0.uuidString < $1.uuidString }.first.map { Set([$0]) } ?? []
                    }
                }
                .font(.system(size: 6, weight: .bold, design: .monospaced))
                .foregroundStyle(isKeyframeMultiSelectEnabled ? AstraTheme.accent : AstraTheme.secondaryText)
            }
            .frame(width: labelWidth, alignment: .leading)
            .padding(.leading, 12)
            .padding(.trailing, 6)
            ZStack(alignment: .leading) {
                Rectangle().fill(AstraTheme.accent.opacity(0.22)).frame(height: 1)
                ForEach(keyframes) { keyframe in
                    Button {
                        onSeek(TimelineTimebase.seconds(for: layout.compositionFrame(forLocalFrame: keyframe.frame, layerStartFrame: selectedAssetID.flatMap { layerStartFrames[$0] } ?? 0), frameRate: frameRate))
                    } label: {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(AstraTheme.accent)
                            .frame(width: 14, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: layout.centeredX(forFrame: layout.compositionFrame(forLocalFrame: keyframe.frame, layerStartFrame: selectedAssetID.flatMap { layerStartFrames[$0] } ?? 0), frameRate: frameRate, itemWidth: 14))
                    .accessibilityLabel("\(keyframe.property) keyframe at frame \(keyframe.frame)")
                }
            }
            .frame(width: layout.laneWidth, height: 22)
            .clipped()
        }
        .background(AstraTheme.surface.opacity(0.65))
    }

    private var emptyState: some View {
        VStack(spacing: 9) {
            Image(systemName: "rectangle.stack").font(.system(size: 23, weight: .light)).foregroundStyle(AstraTheme.accent.opacity(0.7))
            Text("Your timeline is empty").font(.system(size: 11, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
            Text("Import media to create your first layer").font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func rulerTickInterval(for pointsPerSecond: CGFloat) -> Double {
        let fps = Double(TimelineTimebase.normalizedFrameRate(frameRate))
        let candidates = [
            1 / fps, 2 / fps, 3 / fps, 5 / fps, 10 / fps, 15 / fps,
            0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600
        ].sorted()
        let minimumSpacing = 64 / Double(max(pointsPerSecond, 0.001))
        return candidates.first(where: { $0 >= minimumSpacing }) ?? 600
    }

    private func markerTint(_ value: String) -> Color {
        switch value.lowercased() {
        case "orange": return .orange
        case "yellow": return .yellow
        case "green": return .green
        case "blue": return .blue
        case "purple": return .purple
        case "red": return .red
        case "white": return .white
        default: return AstraTheme.accent
        }
    }

    private func rulerLabel(_ seconds: Double) -> String {
        if pointsPerSecond >= 100 {
            let frame = TimelineTimebase.frame(for: seconds, frameRate: frameRate)
            return TimelineTimebase.timecode(for: frame, frameRate: frameRate)
        }
        let wholeSeconds = max(Int(seconds.rounded()), 0)
        return String(format: "%02d:%02d", wholeSeconds / 60, wholeSeconds % 60)
    }

    private func emitFrameBoundaryHaptic(_ frame: Int, frameRate: Int) {
        let fps = TimelineTimebase.normalizedFrameRate(frameRate)
        guard frame >= 0, frame % fps == 0, frame != lastFrameBoundaryHaptic else { return }
        lastFrameBoundaryHaptic = frame
        let generator = UISelectionFeedbackGenerator()
        generator.prepare()
        generator.selectionChanged()
    }

    private func setActiveSnapFrame(_ frame: Int?) {
        if frame != activeSnapFrame, frame != nil {
            emitTimelineHaptic(.light)
        }
        activeSnapFrame = frame
    }

    private func emitTimelineHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }

    private func frameAlignedTime(_ seconds: Double) -> Double {
        let frame = TimelineTimebase.frame(for: seconds, frameRate: frameRate)
        return TimelineTimebase.seconds(for: max(frame, 0), frameRate: frameRate)
    }

    private func color(for name: String) -> Color {
        switch name {
        case "Blue": return .blue
        case "Purple": return .purple
        case "Orange": return .orange
        case "Red": return .red
        case "Yellow": return .yellow
        case "Grey": return .gray
        default: return AstraTheme.accent
        }
    }

    private func icon(for kind: MediaKind) -> String {
        switch kind {
        case .video: return "video.fill"
        case .image: return "photo.fill"
        case .audio: return "waveform"
        case .unknown: return "doc.fill"
        case .precomposition: return "square.stack.3d.up.fill"
        case .shape: return "shapes"
        case .text: return "textformat"
        case .null: return "scope"
        case .adjustment: return "slider.horizontal.3"
        case .group: return "square.stack.3d.up"
        case .camera: return "camera"
        }
    }
}

private struct AudioWaveformShape: Shape {
    let samples: [Float]
    let startFraction: Double
    let endFraction: Double
    let reversed: Bool

    func path(in rect: CGRect) -> Path {
        guard !samples.isEmpty, endFraction > startFraction else { return Path() }
        let start = min(max(Int((startFraction * Double(samples.count)).rounded(.down)), 0), samples.count - 1)
        let end = min(max(Int((endFraction * Double(samples.count)).rounded(.up)), start + 1), samples.count)
        var visible = Array(samples[start..<end])
        if reversed { visible.reverse() }
        let step = rect.width / CGFloat(max(visible.count, 1))
        var path = Path()
        for (index, value) in visible.enumerated() {
            let amplitude = max(CGFloat(min(max(value, 0), 1)), 0.025) * rect.height * 0.46
            let x = rect.minX + (CGFloat(index) + 0.5) * step
            path.move(to: CGPoint(x: x, y: rect.midY - amplitude))
            path.addLine(to: CGPoint(x: x, y: rect.midY + amplitude))
        }
        return path
    }
}


private struct TimelinePinchZoomModifier: ViewModifier {
    @Binding var viewport: TimelineViewportModel
    @Binding var gestureArbiter: TimelineGestureArbiter
    let leadingInset: Double
    let trailingInset: Double
    @State private var lastMagnification: CGFloat?
    @State private var pinchViewportSnapshot: TimelineViewportModel?
    @GestureState private var isMagnifying = false

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content
                .simultaneousGesture(
                    MagnifyGesture()
                        .updating($isMagnifying) { _, state, _ in state = true }
                        .onChanged { value in
                            if gestureArbiter.owner == nil {
                                guard gestureArbiter.begin(.pinchZoom) else { return }
                                pinchViewportSnapshot = viewport
                            }
                            guard gestureArbiter.owner == .pinchZoom else { return }
                            let previous = lastMagnification ?? 1
                            let magnification = max(value.magnification, 0.01)
                            let panelWidth = viewport.laneWidth + leadingInset + trailingInset
                            let anchorX = Double(value.startAnchor.x) * panelWidth - leadingInset
                            viewport.zoom(by: Double(magnification / max(previous, 0.01)), anchorX: anchorX)
                            lastMagnification = magnification
                        }
                        .onEnded { _ in
                            _ = gestureArbiter.commit(.pinchZoom)
                            pinchViewportSnapshot = nil
                            lastMagnification = nil
                        }
                )
                .onChange(of: isMagnifying) { active in
                    guard !active, let snapshot = pinchViewportSnapshot else { return }
                    viewport = snapshot
                    pinchViewportSnapshot = nil
                    lastMagnification = nil
                    _ = gestureArbiter.cancel(.pinchZoom)
                }
        } else {
            content.background {
                TimelinePinchZoomRecognizer(
                    viewport: $viewport,
                    gestureArbiter: $gestureArbiter,
                    leadingInset: leadingInset
                )
                .allowsHitTesting(false)
            }
        }
    }
}

private struct TimelinePinchZoomRecognizer: UIViewRepresentable {
    @Binding var viewport: TimelineViewportModel
    @Binding var gestureArbiter: TimelineGestureArbiter
    let leadingInset: Double

    func makeCoordinator() -> Coordinator {
        Coordinator(viewport: $viewport, gestureArbiter: $gestureArbiter, leadingInset: leadingInset)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        context.coordinator.surfaceView = view
        DispatchQueue.main.async {
            context.coordinator.attachRecognizer()
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.viewport = $viewport
        context.coordinator.gestureArbiter = $gestureArbiter
        context.coordinator.leadingInset = leadingInset
        context.coordinator.surfaceView = uiView
        context.coordinator.attachRecognizer()
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.detachRecognizer()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var viewport: Binding<TimelineViewportModel>
        var gestureArbiter: Binding<TimelineGestureArbiter>
        var leadingInset: Double
        weak var surfaceView: UIView?
        weak var recognizerHost: UIView?
        private var pinchRecognizer: UIPinchGestureRecognizer?
        private var previousScale: CGFloat = 1
        private var viewportSnapshot: TimelineViewportModel?
        private var acquiredGesture = false

        init(
            viewport: Binding<TimelineViewportModel>,
            gestureArbiter: Binding<TimelineGestureArbiter>,
            leadingInset: Double
        ) {
            self.viewport = viewport
            self.gestureArbiter = gestureArbiter
            self.leadingInset = leadingInset
        }

        func attachRecognizer() {
            guard let surfaceView, let host = surfaceView.superview else { return }
            guard recognizerHost !== host else { return }
            detachRecognizer()

            let recognizer = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            recognizer.delegate = self
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            host.addGestureRecognizer(recognizer)
            pinchRecognizer = recognizer
            recognizerHost = host
        }

        func detachRecognizer() {
            cancelActivePinch()
            if let pinchRecognizer {
                recognizerHost?.removeGestureRecognizer(pinchRecognizer)
            }
            pinchRecognizer = nil
            recognizerHost = nil
            previousScale = 1
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            guard let surfaceView else { return false }
            return surfaceView.bounds.contains(touch.location(in: surfaceView))
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
            switch recognizer.state {
            case .began:
                previousScale = 1
                acquiredGesture = gestureArbiter.wrappedValue.begin(.pinchZoom)
                if acquiredGesture {
                    viewportSnapshot = viewport.wrappedValue
                }
            case .changed:
                guard acquiredGesture,
                      gestureArbiter.wrappedValue.owner == .pinchZoom,
                      factorIsValid(recognizer.scale),
                      let surfaceView else { return }
                let currentScale = max(recognizer.scale, 0.01)
                let factor = currentScale / max(previousScale, 0.01)
                previousScale = currentScale
                let location = recognizer.location(in: surfaceView)
                viewport.wrappedValue.zoom(by: Double(factor), anchorX: Double(location.x) - leadingInset)
            case .ended:
                if acquiredGesture {
                    _ = gestureArbiter.wrappedValue.commit(.pinchZoom)
                    viewportSnapshot = nil
                }
                acquiredGesture = false
                previousScale = 1
            case .cancelled, .failed:
                cancelActivePinch()
            default:
                break
            }
        }

        private func factorIsValid(_ scale: CGFloat) -> Bool {
            scale.isFinite && scale > 0
        }

        private func cancelActivePinch() {
            guard acquiredGesture else { return }
            if let viewportSnapshot {
                viewport.wrappedValue = viewportSnapshot
            }
            _ = gestureArbiter.wrappedValue.cancel(.pinchZoom)
            viewportSnapshot = nil
            acquiredGesture = false
            previousScale = 1
        }
    }
}
