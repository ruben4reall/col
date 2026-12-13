import ColCore
import Foundation
import Testing

@Suite struct UpdateNoticeTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func aVersionNeverMentionedIsMentionedNow() {
        #expect(UpdateNotice.delay(for: "3.5.0", after: nil, now: now) == 0)
    }

    @Test func theSameVersionWaitsAFewDays() {
        let hour = UpdateNotice(version: "3.5.0", shown: now.addingTimeInterval(-3600))
        #expect(UpdateNotice.delay(for: "3.5.0", after: hour, now: now) == UpdateNotice.interval - 3600)
        let week = UpdateNotice(version: "3.5.0", shown: now.addingTimeInterval(-7 * 86_400))
        #expect(UpdateNotice.delay(for: "3.5.0", after: week, now: now) == 0)
    }

    @Test func aNewerVersionDoesNotWait() {
        let last = UpdateNotice(version: "3.5.0", shown: now)
        #expect(UpdateNotice.delay(for: "3.5.1", after: last, now: now) == 0)
    }

    @Test func aClockSetBackDoesNotSilenceIt() {
        let future = UpdateNotice(version: "3.5.0", shown: now.addingTimeInterval(86_400 * 400))
        #expect(UpdateNotice.delay(for: "3.5.0", after: future, now: now) == 0)
    }
}
