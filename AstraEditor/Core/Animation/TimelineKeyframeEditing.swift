import Foundation

enum TimelineKeyframeEditing {
    static func compositionFrame(localFrame: Int, layerStartFrame: Int) -> Int {
        let (sum, overflow) = localFrame.addingReportingOverflow(layerStartFrame)
        if !overflow { return sum }
        return localFrame >= 0 && layerStartFrame >= 0 ? Int.max : Int.min
    }

    static func localFrame(compositionFrame: Int, layerStartFrame: Int) -> Int {
        let (difference, overflow) = compositionFrame.subtractingReportingOverflow(layerStartFrame)
        if overflow { return compositionFrame >= 0 && layerStartFrame < 0 ? Int.max : 0 }
        return max(difference, 0)
    }

    static func canonicalized(
        _ keyframes: [TimelineKeyframe],
        preferring preferredIDs: Set<UUID> = []
    ) -> [TimelineKeyframe] {
        let groups = Dictionary(grouping: keyframes, by: { "\($0.property)|\($0.frame)" })
        return groups.values.compactMap { group in
            group.sorted { lhs, rhs in
                let lhsPreferred = preferredIDs.contains(lhs.id)
                let rhsPreferred = preferredIDs.contains(rhs.id)
                if lhsPreferred != rhsPreferred { return lhsPreferred }
                return lhs.id.uuidString < rhs.id.uuidString
            }.first
        }.sorted {
            if $0.frame != $1.frame { return $0.frame < $1.frame }
            if $0.property != $1.property { return $0.property < $1.property }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    static func moving(
        _ keyframes: [TimelineKeyframe],
        ids: Set<UUID>,
        by requestedDelta: Int
    ) -> [TimelineKeyframe] {
        let moving = keyframes.filter { ids.contains($0.id) }
        guard !moving.isEmpty, requestedDelta != 0 else {
            return canonicalized(keyframes, preferring: ids)
        }

        let minimumFrame = moving.map(\.frame).min() ?? 0
        let maximumFrame = max(moving.map(\.frame).max() ?? 0, 0)
        let lowerBound = -Int64(max(minimumFrame, 0))
        let upperBound = Int64(Int.max) - Int64(maximumFrame)
        let requested = min(max(Int64(requestedDelta), lowerBound), upperBound)
        let movingIDs = Set(moving.map(\.id))
        let occupiedByProperty = Dictionary(grouping: keyframes.filter { !movingIDs.contains($0.id) }, by: \.property)
            .mapValues { Set($0.map(\.frame)) }

        func isCollisionFree(_ delta: Int64) -> Bool {
            moving.allSatisfy { keyframe in
                let destination = Int(Int64(keyframe.frame) + delta)
                return occupiedByProperty[keyframe.property]?.contains(destination) != true
            }
        }

        var resolvedDelta = requested
        if !isCollisionFree(resolvedDelta) {
            let direction: Int64 = requested >= 0 ? 1 : -1
            let searchLimit = Int64(keyframes.count) + 1
            var distance: Int64 = 1
            while distance <= searchLimit {
                let (forward, forwardOverflow) = requested.addingReportingOverflow(direction * distance)
                if !forwardOverflow, forward >= lowerBound, forward <= upperBound, isCollisionFree(forward) {
                    resolvedDelta = forward
                    break
                }
                let (backward, backwardOverflow) = requested.subtractingReportingOverflow(direction * distance)
                if !backwardOverflow, backward >= lowerBound, backward <= upperBound, isCollisionFree(backward) {
                    resolvedDelta = backward
                    break
                }
                distance += 1
            }
        }

        guard resolvedDelta != 0 else { return canonicalized(keyframes, preferring: ids) }
        var updated = TimelineGraphEngine.offsetKeyframes(
            keyframes,
            ids: movingIDs,
            frameDelta: Int(resolvedDelta),
            valueDelta: 0,
            dimension: 0
        )

        let affectedProperties = Set(moving.map(\.property))
        for property in affectedProperties.sorted() {
            updated = TimelineGraphEngine.reflowRovingKeyframes(updated, property: property)
            for mode in [TimelineSpatialBezierMode.continuous, .auto] {
                let affectedIDs = Set(updated.filter {
                    $0.property == property && $0.spatialBezierMode == mode
                }.map(\.id))
                if !affectedIDs.isEmpty {
                    updated = TimelineGraphEngine.applySpatialBezierMode(
                        mode,
                        to: updated,
                        property: property,
                        keyframeIDs: affectedIDs
                    )
                }
            }
            for mode in [TimelineTemporalBezierMode.continuous, .auto] {
                let affectedIDs = Set(updated.filter {
                    $0.property == property && $0.temporalBezierMode == mode
                }.map(\.id))
                if !affectedIDs.isEmpty {
                    updated = TimelineGraphEngine.applyTemporalBezierMode(
                        mode,
                        to: updated,
                        property: property,
                        keyframeIDs: affectedIDs
                    )
                }
            }
        }
        return canonicalized(updated, preferring: movingIDs)
    }
}
