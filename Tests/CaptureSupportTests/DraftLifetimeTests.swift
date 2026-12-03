import Testing
import CaptureSupport

struct DraftLifetimeTests {
    @Test func firstOpenHasNoStaleDraft() {
        var lifetime = DraftLifetime()
        let expired1 = lifetime.reopen()
        #expect(!expired1)
    }

    @Test(arguments: [0.0, 30.0, 119.0, 120.0])
    func quickReturnKeepsDraft(seconds: Double) {
        var lifetime = DraftLifetime()
        let start = ContinuousClock.now
        lifetime.dismiss(at: start)
        let expired2 = lifetime.reopen(at: start.advanced(by: .seconds(seconds)))
        #expect(!expired2)
    }

    @Test(arguments: [120.001, 121.0, 3600.0])
    func longAbsenceClearsDraft(seconds: Double) {
        var lifetime = DraftLifetime()
        let start = ContinuousClock.now
        lifetime.dismiss(at: start)
        let expired3 = lifetime.reopen(at: start.advanced(by: .seconds(seconds)))
        #expect(expired3)
    }

    @Test func repeatedDismissalsDoNotRenewTheTimeout() {
        var lifetime = DraftLifetime()
        let start = ContinuousClock.now
        lifetime.dismiss(at: start)
        lifetime.dismiss(at: start.advanced(by: .seconds(100)))
        let expired4 = lifetime.reopen(at: start.advanced(by: .seconds(121)))
        #expect(expired4)
    }

    @Test func eachVisitStartsANewRetentionPeriod() {
        var lifetime = DraftLifetime()
        let start = ContinuousClock.now
        lifetime.dismiss(at: start)
        let expired5 = lifetime.reopen(at: start.advanced(by: .seconds(121)))
        #expect(expired5)
        let expired6 = lifetime.reopen(at: start.advanced(by: .seconds(500)))
        #expect(!expired6)
        lifetime.dismiss(at: start.advanced(by: .seconds(600)))
        let expired7 = lifetime.reopen(at: start.advanced(by: .seconds(610)))
        #expect(!expired7)
    }
}
