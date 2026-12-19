import Foundation

enum IdleAnimation: CaseIterable {
    case nod
    case apron
    case tilt
    case sway

    static let frameRate: TimeInterval = 12
    static let returnDuration: TimeInterval = 0.24

    var frameCount: Int {
        switch self {
        case .nod: return 53
        case .apron: return 40
        case .tilt: return 48
        case .sway: return 48
        }
    }

    var weight: Double {
        switch self {
        case .tilt, .sway: return 2.2
        case .apron: return 1.5
        case .nod: return 0.8
        }
    }

    var duration: TimeInterval { Double(frameCount) / Self.frameRate }
    var playbackDuration: TimeInterval { duration + Self.returnDuration }

    func standbyFraction(at elapsed: TimeInterval) -> Double {
        let t = min(1, max(0, (elapsed - duration) / Self.returnDuration))
        return t * t * (3 - 2 * t)
    }
}

struct IdlePlayback {
    private(set) var current: (animation: IdleAnimation, started: TimeInterval)?
    private var lastAnimation: IdleAnimation?
    private var nextStart: TimeInterval?
    private let wait: ClosedRange<TimeInterval>
    private let firstWait: ClosedRange<TimeInterval>

    init(wait: ClosedRange<TimeInterval> = 5...5, firstWait: ClosedRange<TimeInterval> = 3...5) {
        self.wait = wait
        self.firstWait = firstWait
    }

    private func pickAnimation() -> IdleAnimation? {
        let candidates = IdleAnimation.allCases.filter { $0 != lastAnimation }
        let total = candidates.reduce(0.0) { $0 + $1.weight }
        guard total > 0 else { return candidates.first }
        var roll = Double.random(in: 0..<total)
        for animation in candidates {
            roll -= animation.weight
            if roll <= 0 { return animation }
        }
        return candidates.last
    }

    mutating func playNow(at now: TimeInterval) {
        guard let animation = pickAnimation() else { return }
        lastAnimation = animation
        current = (animation, now)
        nextStart = nil
    }

    /// Returns whether the desktop pet needs to redraw this tick.
    mutating func update(at now: TimeInterval, canPlay: Bool) -> Bool {
        guard canPlay else {
            let wasPlaying = current != nil
            current = nil
            nextStart = nil
            return wasPlaying
        }

        if let current {
            if now - current.started >= current.animation.playbackDuration {
                self.current = nil
                nextStart = now + .random(in: wait)
            }
            return true
        }

        guard let nextStart else {
            self.nextStart = now + .random(in: lastAnimation == nil ? firstWait : wait)
            return false
        }
        guard now >= nextStart else { return false }
        playNow(at: now)
        return true
    }
}
