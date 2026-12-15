import Foundation

enum TimelineEngine {
    static func nextAvailableTrackIndex(occupied: Set<Int>) -> Int {
        if let maximum = occupied.max(), maximum < Int.max {
            return max(maximum + 1, 0)
        }
        var candidate = 0
        while occupied.contains(candidate), candidate < Int.max {
            candidate += 1
        }
        return candidate
    }

    static func nextAvailableAudioTrackIndex(occupied: Set<Int>) -> Int {
        guard let minimum = occupied.min() else { return 0 }
        if minimum > Int.min { return minimum - 1 }
        var candidate = -1
        while occupied.contains(candidate), candidate > Int.min {
            candidate -= 1
        }
        return candidate
    }

    static func ensureClips(
        media: [MediaAsset],
        existing: [TimelineClip],
        frameRate: Int,
        defaultDurationFrames: Int,
        startFrame: Int = 0,
        reservedTrackIndices: Set<Int> = []
    ) -> [TimelineClip] {
        let fps = TimelineTimebase.normalizedFrameRate(frameRate)
        let duration = max(defaultDurationFrames, fps)
        let validMediaIDs = Set(media.map(\.id))
        let retained = existing.filter { validMediaIDs.contains($0.mediaID) }
        let grouped = Dictionary(grouping: retained, by: \.mediaID)
        var occupied = reservedTrackIndices.union(retained.map(\.trackIndex))

        return media.flatMap { asset -> [TimelineClip] in
            guard let existingClips = grouped[asset.id], !existingClips.isEmpty else {
                let trackIndex = nextAvailableTrackIndex(occupied: occupied)
                occupied.insert(trackIndex)
                return [TimelineClip(
                    mediaID: asset.id,
                    trackIndex: trackIndex,
                    startFrame: max(startFrame, 0),
                    durationFrames: duration
                )]
            }
            return existingClips.map { clip in
                var normalized = clip
                normalized.durationFrames = max(normalized.durationFrames, 1)
                normalized.playbackRate = normalized.playbackRate.isFinite
                    ? min(max(normalized.playbackRate, 0.05), 16)
                    : 1
                return normalized
            }
        }
    }

    static func toggleMarker(_ markers: [TimelineMarker], at frame: Int) -> [TimelineMarker] {
        let target = max(frame, 0)
        if markers.contains(where: { $0.frame == target }) {
            return markers.filter { $0.frame != target }.sorted { $0.frame < $1.frame }
        }
        return (markers + [TimelineMarker(frame: target)]).sorted { $0.frame < $1.frame }
    }

    static func isPreviewFrameFresh(renderedFrame: Int, playheadFrame: Int, frameRate: Int) -> Bool {
        guard renderedFrame >= 0, renderedFrame <= playheadFrame else { return false }
        return playheadFrame - renderedFrame <= max(frameRate / 15, 1)
    }

    static func timelineDurationFrames(for composition: TimelineComposition, minimumFrames: Int = 0) -> Int {
        let layerEnd = composition.layers.map(\.endFrame).max() ?? 0
        let clipEnd = composition.layers.flatMap(\.clips).map(\.endFrame).max() ?? 0
        return max(max(composition.durationFrames, layerEnd), max(clipEnd, max(minimumFrames, 1)))
    }

    static func insertionIndex(before targetID: UUID, movingLayerID: UUID, in displayOrder: [UUID]) -> Int? {
        guard let sourceIndex = displayOrder.firstIndex(of: movingLayerID),
              let targetIndex = displayOrder.firstIndex(of: targetID) else { return nil }
        return targetIndex - (sourceIndex < targetIndex ? 1 : 0)
    }

    static func reorderLayers(
        _ layers: [TimelineLayer],
        displayOrder: [UUID],
        movingLayerID: UUID,
        toIndex destinationIndex: Int
    ) -> [TimelineLayer] {
        let layerIDs = Set(layers.map(\.id))
        var order = displayOrder.filter { layerIDs.contains($0) }
        guard order.count == layers.count,
              let sourceIndex = order.firstIndex(of: movingLayerID) else { return layers }
        let movedID = order.remove(at: sourceIndex)
        order.insert(movedID, at: min(max(destinationIndex, 0), order.count))
        let trackIndices = Dictionary(uniqueKeysWithValues: order.enumerated().map {
            ($0.element, order.count - $0.offset - 1)
        })
        return layers.map { layer in
            var updated = layer
            guard let trackIndex = trackIndices[layer.id] else { return updated }
            updated.trackIndex = trackIndex
            updated.clips = layer.clips.map { clip in
                var updatedClip = clip
                updatedClip.trackIndex = trackIndex
                return updatedClip
            }
            return updated
        }.sorted { $0.trackIndex < $1.trackIndex }
    }

    static func destinationFrame(startFrame: Int, offset: Int) -> Int {
        let (result, overflow) = max(startFrame, 0).addingReportingOverflow(offset)
        if overflow { return offset >= 0 ? Int.max : 0 }
        return max(result, 0)
    }

    static func move(_ clip: TimelineClip, to startFrame: Int) -> TimelineClip {
        var moved = clip
        moved.startFrame = max(startFrame, 0)
        return moved
    }

    static func move(_ clip: TimelineClip, by offset: Int) -> TimelineClip {
        move(clip, to: destinationFrame(startFrame: clip.startFrame, offset: offset))
    }

    static func move(
        _ clip: TimelineClip,
        to startFrame: Int,
        adjacentClips: [TimelineClip],
        allowsOverlap: Bool = false
    ) -> TimelineClip? {
        guard !allowsOverlap else { return move(clip, to: startFrame) }
        let siblings = adjacentClips.filter { $0.id != clip.id }
        guard !siblings.contains(where: {
            $0.startFrame < clip.endFrame && $0.endFrame > clip.startFrame
        }) else { return nil }

        let previousEnd = siblings
            .filter { $0.endFrame <= clip.startFrame }
            .map(\.endFrame)
            .max() ?? 0
        let nextStart = siblings
            .filter { $0.startFrame >= clip.endFrame }
            .map(\.startFrame)
            .min() ?? Int.max
        let minimumStart = max(previousEnd, 0)
        let (maximumStart, overflow) = nextStart.subtractingReportingOverflow(max(clip.durationFrames, 1))
        guard !overflow else { return nil }
        let upperBound = max(maximumStart, 0)
        guard upperBound >= minimumStart else { return nil }
        return move(clip, to: min(max(startFrame, minimumStart), upperBound))
    }

    static func trimStart(
        _ clip: TimelineClip,
        to frame: Int,
        adjacentClips: [TimelineClip] = [],
        allowsOverlap: Bool = false
    ) -> TimelineClip? {
        let previousBoundary = allowsOverlap ? 0 : (adjacentClips
            .filter { $0.id != clip.id && $0.startFrame < clip.startFrame }
            .map(\.endFrame)
            .max() ?? 0)
        let newStartFrame = max(max(frame, 0), previousBoundary)
        guard newStartFrame >= clip.minimumStartFrame,
              newStartFrame < clip.endFrame else { return nil }
        let destinationDelta = newStartFrame - clip.startFrame
        if destinationDelta < 0, clip.reversesPlayback, clip.sourceDurationFrames == nil {
            return nil
        }
        guard let sourcePosition = clip.sourcePosition(atSignedDestinationOffset: destinationDelta) else {
            return nil
        }

        var trimmed = clip
        trimmed.startFrame = newStartFrame
        trimmed.sourceStartFrame = sourcePosition.frame
        trimmed.sourceFramePhase = sourcePosition.phase
        let requestedDuration = clip.endFrame - newStartFrame
        trimmed.durationFrames = requestedDuration
        if trimmed.sourceDurationFrames != nil {
            trimmed.durationFrames = min(requestedDuration, trimmed.maximumSourceBoundedDurationFrames)
        } else if destinationDelta >= 0 {
            trimmed.durationFrames = min(requestedDuration, max(clip.durationFrames - destinationDelta, 0))
        }
        guard trimmed.durationFrames > 0 else { return nil }
        return trimmed
    }

    static func trimEnd(
        _ clip: TimelineClip,
        to frame: Int,
        adjacentClips: [TimelineClip] = [],
        allowsOverlap: Bool = false
    ) -> TimelineClip? {
        let nextBoundary = allowsOverlap ? Int.max : (adjacentClips
            .filter { $0.id != clip.id && $0.startFrame > clip.startFrame }
            .map(\.startFrame)
            .min() ?? Int.max)
        let boundedFrame = min(frame, nextBoundary)
        let (newDuration, overflow) = boundedFrame.subtractingReportingOverflow(max(clip.startFrame, 0))
        guard !overflow, newDuration > 0 else { return nil }
        if newDuration > clip.durationFrames,
           clip.sourceDurationFrames == nil,
           !clip.reversesPlayback,
           !clip.holdsSourceFrame {
            return nil
        }

        let boundedDuration = min(newDuration, clip.maximumSourceBoundedDurationFrames)
        guard boundedDuration > 0 else { return nil }
        var trimmed = clip
        trimmed.durationFrames = boundedDuration
        return trimmed
    }

    static func split(_ clip: TimelineClip, at frame: Int) -> (TimelineClip, TimelineClip)? {
        guard frame > clip.startFrame, frame < clip.endFrame else { return nil }
        let (leftDuration, overflow) = frame.subtractingReportingOverflow(max(clip.startFrame, 0))
        guard !overflow, leftDuration > 0,
              leftDuration <= clip.maximumPlayableDurationFrames,
              let rightSourcePosition = clip.sourcePosition(atSignedDestinationOffset: leftDuration) else { return nil }

        var left = clip
        left.durationFrames = leftDuration
        var right = clip
        right.id = UUID()
        right.startFrame = frame
        right.sourceStartFrame = rightSourcePosition.frame
        right.sourceFramePhase = rightSourcePosition.phase
        let remainingDuration = max(clip.durationFrames - leftDuration, 0)
        right.durationFrames = min(remainingDuration, right.maximumPlayableDurationFrames)
        guard right.durationFrames > 0 else { return nil }
        return (left, right)
    }

    static func splitClipIntoNewLayer(_ clipID: UUID, at frame: Int, in composition: inout TimelineComposition) -> UUID? {
        guard let sourceIndex = composition.layers.firstIndex(where: { $0.clips.contains(where: { $0.id == clipID }) }),
              let clipIndex = composition.layers[sourceIndex].clips.firstIndex(where: { $0.id == clipID }) else {
            return nil
        }

        let sourceLayer = composition.layers[sourceIndex]
        guard TimelineFrameScheduler.canEditLayer(sourceLayer.id, in: composition) else { return nil }
        let originalClip = sourceLayer.clips[clipIndex]
        let carriesLayerFadeOut = originalClip.endFrame >= (sourceLayer.clips.map(\.endFrame).max() ?? originalClip.endFrame)
        guard let (leftClip, rightClip) = split(originalClip, at: frame) else { return nil }
        let splitLocalFrame = TimelineKeyframeEditing.localFrame(
            compositionFrame: frame,
            layerStartFrame: sourceLayer.startFrame
        )

        var updatedSource = sourceLayer
        updatedSource.clips[clipIndex] = leftClip
        if carriesLayerFadeOut, var audioSettings = updatedSource.audioSettings {
            audioSettings.fadeOutFrames = 0
            updatedSource.audioSettings = audioSettings
        }
        let sourceStart = updatedSource.clips.map(\.startFrame).min() ?? leftClip.startFrame
        let sourceEnd = updatedSource.clips.map(\.endFrame).max() ?? leftClip.endFrame
        updatedSource.startFrame = sourceStart
        updatedSource.durationFrames = max(sourceEnd - sourceStart, 1)

        let newTrackIndex = sourceLayer.trackIndex < Int.max
            ? sourceLayer.trackIndex + 1
            : nextAvailableTrackIndex(occupied: Set(composition.layers.map(\.trackIndex)))
        for index in composition.layers.indices where index != sourceIndex && composition.layers[index].trackIndex >= newTrackIndex {
            let shiftedTrackIndex = composition.layers[index].trackIndex + 1
            composition.layers[index].trackIndex = shiftedTrackIndex
            composition.layers[index].clips = composition.layers[index].clips.map { clip in
                var updated = clip
                updated.trackIndex = shiftedTrackIndex
                return updated
            }
        }

        let newLayerID = UUID()
        var right = rightClip
        right.mediaID = newLayerID
        right.trackIndex = newTrackIndex
        var splitLayer = TimelineLayer(
            id: newLayerID,
            name: "\(sourceLayer.name) Split",
            trackIndex: newTrackIndex,
            source: sourceLayer.source,
            sourceMediaID: newLayerID,
            precompositionID: sourceLayer.precompositionID,
            shape: sourceLayer.shape.map { shape in
                var updatedShape = shape
                updatedShape.operators = shape.operators?.map { operation in
                    var updatedOperation = operation
                    updatedOperation.keyframes = operation.keyframes.map {
                        TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                    }
                    return updatedOperation
                }
                return updatedShape
            },
            text: sourceLayer.text,
            clips: [right],
            transform: sourceLayer.transform,
            keyframes: TimelineGraphEngine.rebasedKeyframes(
                sourceLayer.keyframes,
                after: splitLocalFrame
            ),
            timeRemapKeyframes: sourceLayer.timeRemapKeyframes.map {
                TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
            },
            timeRemapInterpolation: sourceLayer.timeRemapInterpolation,
            textAnimators: sourceLayer.textAnimators?.map { animator in
                var updated = animator
                updated.keyframes = animator.keyframes.map {
                    TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                }
                return updated
            },
            startFrame: right.startFrame,
            durationFrames: right.durationFrames,
            isVisible: sourceLayer.isVisible,
            isLocked: sourceLayer.isLocked,
            parentLayerID: sourceLayer.parentLayerID,
            matteSourceLayerID: sourceLayer.matteSourceLayerID,
            matteMode: sourceLayer.matteMode,
            effects: sourceLayer.effects?.map { effect in
                var updated = effect
                updated.keyframes = effect.keyframes.map {
                    TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                }
                return updated
            },
            packageEffects: sourceLayer.packageEffects?.map { effect in
                var updated = effect
                updated.keyframes = effect.keyframes.map {
                    TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                }
                return updated
            },
            audioSettings: sourceLayer.audioSettings.map { settings in
                var updated = settings
                updated.fadeInFrames = 0
                if !carriesLayerFadeOut {
                    updated.fadeOutFrames = 0
                }
                updated.volumeKeyframes = settings.volumeKeyframes.map {
                    TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                }
                return updated
            },
            textStyle: sourceLayer.textStyle,
            blendMode: sourceLayer.blendMode,
            border: sourceLayer.border,
            shadow: sourceLayer.shadow
        )
        splitLayer.regenerateKeyframeIDs()

        updatedSource.clips = updatedSource.clips.map { clip in
            var updated = clip
            updated.trackIndex = sourceLayer.trackIndex
            return updated
        }
        composition.layers[sourceIndex] = updatedSource
        composition.layers.append(splitLayer)
        composition.layers = TimelineComposition.stableTrackOrder(composition.layers)
        return newLayerID
    }

    static func pullToPlayhead(_ clips: [TimelineClip], frame: Int, preserveSpacing: Bool) -> [TimelineClip] {
        guard let earliest = clips.map(\.startFrame).min() else { return clips }
        let delta = max(frame, 0) - earliest
        return clips.map { clip in
            move(clip, to: preserveSpacing ? clip.startFrame + delta : frame)
        }
    }

    static func align(_ clips: [TimelineClip], edge: String) -> [TimelineClip] {
        guard !clips.isEmpty else { return clips }
        let overallLeft = clips.map(\.startFrame).min() ?? 0
        let overallRight = clips.map(\.endFrame).max() ?? overallLeft
        let overallCenter = (overallLeft + overallRight) / 2
        let groups = Dictionary(grouping: clips, by: \.mediaID)
        var result: [TimelineClip] = []

        for layerClips in groups.values {
            let left = layerClips.map(\.startFrame).min() ?? 0
            let right = layerClips.map(\.endFrame).max() ?? left
            let center = (left + right) / 2
            var offset = 0
            if edge == "left" { offset = overallLeft - left }
            if edge == "center" { offset = overallCenter - center }
            if edge == "right" { offset = overallRight - right }
            offset = max(offset, -left)

            for clip in layerClips {
                result.append(move(clip, to: clip.startFrame + offset))
            }
        }

        result.sort { first, second in
            if first.trackIndex != second.trackIndex { return first.trackIndex < second.trackIndex }
            return first.startFrame < second.startFrame
        }
        return result
    }

    static func nearestSnapCandidateFrame(_ frame: Int, candidates: [Int], tolerance: Int) -> Int? {
        let threshold = max(tolerance, 0)
        let nearest = candidates
            .filter { $0 >= 0 }
            .min { left, right in
                let leftDistance = abs(left - frame)
                let rightDistance = abs(right - frame)
                return leftDistance == rightDistance ? left < right : leftDistance < rightDistance
            }
        guard let nearest, abs(nearest - frame) <= threshold else { return nil }
        return nearest
    }

    static func snappedFrame(_ frame: Int, candidates: [Int], tolerance: Int) -> Int {
        nearestSnapCandidateFrame(frame, candidates: candidates, tolerance: tolerance) ?? max(frame, 0)
    }
    static func hasEmptyGaps(in clips: [TimelineClip]) -> Bool {
        let ordered = clips.sorted {
            if $0.startFrame == $1.startFrame { return $0.id.uuidString < $1.id.uuidString }
            return $0.startFrame < $1.startFrame
        }
        guard ordered.count > 1 else { return false }
        return zip(ordered, ordered.dropFirst()).contains { pair in
            pair.1.startFrame > pair.0.endFrame
        }
    }

    static func removeEmptyGaps(from clips: [TimelineClip]) -> [TimelineClip] {
        var ordered = clips.sorted {
            if $0.startFrame == $1.startFrame { return $0.id.uuidString < $1.id.uuidString }
            return $0.startFrame < $1.startFrame
        }
        guard ordered.count > 1 else { return ordered }

        var cursor = ordered[0].endFrame
        for index in 1..<ordered.count {
            if ordered[index].startFrame > cursor {
                ordered[index].startFrame = cursor
            }
            cursor = max(cursor, ordered[index].endFrame)
        }
        return ordered
    }

    static func addTransformKeyframes(
        to layer: TimelineLayer,
        at frame: Int,
        interpolation: TimelineInterpolation = .easeInOut
    ) -> TimelineLayer {
        var updated = layer
        let transform = layer.transform
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "anchor",
            frame: frame,
            values: [transform.anchorX, transform.anchorY],
            interpolation: interpolation
        )
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "position",
            frame: frame,
            values: [transform.positionX, transform.positionY],
            interpolation: interpolation
        )
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "scale",
            frame: frame,
            values: [transform.scaleX, transform.scaleY],
            interpolation: interpolation
        )
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "rotation",
            frame: frame,
            values: [transform.rotation],
            interpolation: interpolation
        )
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "opacity",
            frame: frame,
            values: [transform.opacity],
            interpolation: interpolation
        )
        return updated
    }

}
