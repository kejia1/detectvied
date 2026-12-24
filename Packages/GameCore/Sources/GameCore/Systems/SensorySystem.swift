import Foundation

// MARK: - Universal Sensory Propagation & Decal Decay Engine (Map-Agnostic)

public struct AudibleCheck: Sendable, Equatable {
    public let audible: Bool
    public let throughClosedDoor: Bool
    public let strength: Double
}

public enum SensorySystem {
    /// Universal opacity decay per second for floor traces on any map.
    /// Fake prints fade fastest so deceptive trails reward speed; true blood lingers longest until scrubbed.
    public static func decalDecayPerSecond(kind: String, isFakeFootprint: Bool) -> Double {
        if isFakeFootprint { return 0.018 }
        switch kind {
        case "footprint":
            return 0.0085
        case "fakeBlood":
            return 0.0050
        case "powder", "wine":
            return 0.0035
        case "bloodPool":
            return 0.0010
        default:
            return 0.0040
        }
    }

    /// Checks whether a sound emitted at `origin` reaches `listener` across arbitrary map doors.
    /// Closed/locked doors dampen reach by 38% and mark the sound as muffled (`throughClosedDoor`).
    public static func checkAudibility(
        origin: Point2D,
        listener: Point2D,
        radius: Double,
        doorDefs: [DoorDef],
        doorStates: [String: DoorState]
    ) -> AudibleCheck {
        let dist = origin.distance(to: listener)
        if dist > radius {
            return AudibleCheck(audible: false, throughClosedDoor: false, strength: 0)
        }

        var crossedClosedDoor = false
        for def in doorDefs {
            guard doorStates[def.id]?.isLocked == true else { continue }
            let halfW = max(14.0, def.width * 0.5)
            let halfH = max(14.0, def.height * 0.5)
            let p1 = Point2D(x: def.x - (def.isHorizontal ? halfW : 0), y: def.y - (def.isHorizontal ? 0 : halfH))
            let p2 = Point2D(x: def.x + (def.isHorizontal ? halfW : 0), y: def.y + (def.isHorizontal ? 0 : halfH))
            if segmentsIntersect(origin, listener, p1, p2) {
                crossedClosedDoor = true
                break
            }
        }

        let effectiveRadius = crossedClosedDoor ? radius * 0.68 : radius
        if dist > effectiveRadius {
            return AudibleCheck(audible: false, throughClosedDoor: crossedClosedDoor, strength: 0)
        }
        let strength = max(0.0, min(1.0, 1.0 - dist / max(1.0, effectiveRadius)))
        return AudibleCheck(audible: true, throughClosedDoor: crossedClosedDoor, strength: strength)
    }

    /// Filters SoundRipples per recipient so hearing depends on real map geometry, never omniscient leaks.
    public static func visibleRipples(
        ripples: [SoundRipple],
        listenerPos: Point2D,
        isOmniListener: Bool,
        doorDefs: [DoorDef],
        doorStates: [String: DoorState]
    ) -> [SoundRipple] {
        if isOmniListener { return ripples }
        return ripples.compactMap { ripple in
            let check = checkAudibility(
                origin: Point2D(x: ripple.x, y: ripple.y),
                listener: listenerPos,
                radius: max(180.0, ripple.radius * 1.45),
                doorDefs: doorDefs,
                doorStates: doorStates
            )
            guard check.audible else { return nil }
            if check.throughClosedDoor && !ripple.label.hasPrefix("隔门·") {
                return SoundRipple(
                    id: ripple.id,
                    x: ripple.x,
                    y: ripple.y,
                    radius: ripple.radius * 0.85,
                    label: "隔门·" + ripple.label,
                    colorHex: ripple.colorHex,
                    createdAt: ripple.createdAt,
                    expiresAt: ripple.expiresAt
                )
            }
            return ripple
        }
    }

    private static func segmentsIntersect(_ a: Point2D, _ b: Point2D, _ c: Point2D, _ d: Point2D) -> Bool {
        func orient(_ p: Point2D, _ q: Point2D, _ r: Point2D) -> Double {
            (q.y - p.y) * (r.x - q.x) - (q.x - p.x) * (r.y - q.y)
        }
        let o1 = orient(a, b, c)
        let o2 = orient(a, b, d)
        let o3 = orient(c, d, a)
        let o4 = orient(c, d, b)
        return (o1 * o2 < 0) && (o3 * o4 < 0)
    }
}
