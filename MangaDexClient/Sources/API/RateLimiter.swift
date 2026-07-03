import Foundation

enum RequestPriority: Int, Sendable, Comparable {
    case background = 0
    case interactive = 1

    static func < (lhs: RequestPriority, rhs: RequestPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

actor RateLimiter {
    private let rate: Double
    private let window: Duration
    private let clock = ContinuousClock()
    private var events: [ContinuousClock.Instant] = []
    private var waiters: [(priority: RequestPriority, seq: UInt64, cont: CheckedContinuation<Void, Never>)] = []
    private var seq: UInt64 = 0
    private var draining = false

    init(ratePerSecond: Double, window: Duration = .seconds(1)) {
        self.rate = ratePerSecond
        self.window = window
    }

    func acquire(priority: RequestPriority = .background) async {
        await withCheckedContinuation { continuation in
            seq &+= 1
            waiters.append((priority, seq, continuation))
            waiters.sort { $0.priority != $1.priority ? $0.priority > $1.priority : $0.seq < $1.seq }
            if !draining {
                draining = true
                Task { await drain() }
            }
        }
    }

    private func drain() async {
        defer { draining = false }
        while !waiters.isEmpty {
            let now = clock.now
            events.removeAll { $0 <= now - window }
            if Double(events.count) < rate {
                events.append(now)
                waiters.removeFirst().cont.resume()
            } else {
                try? await clock.sleep(until: events[0] + window, tolerance: nil)
            }
        }
    }
}
