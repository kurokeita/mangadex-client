import Foundation

actor RateLimiter {
    private let rate: Double
    private let window: Duration
    private let clock = ContinuousClock()
    private var events: [ContinuousClock.Instant] = []

    init(ratePerSecond: Double, window: Duration = .seconds(1)) {
        self.rate = ratePerSecond
        self.window = window
    }

    func acquire() async {
        while true {
            let now = clock.now
            let cutoff = now - window
            events.removeAll { $0 <= cutoff }
            if Double(events.count) < rate {
                events.append(now)
                return
            }
            let releaseAt = events[0] + window
            if now < releaseAt {
                try? await clock.sleep(until: releaseAt, tolerance: nil)
            }
        }
    }
}
