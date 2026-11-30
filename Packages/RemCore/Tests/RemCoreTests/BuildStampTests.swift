import Testing
@testable import RemCore

struct BuildStampTests {
    @Test func readsTheStamp() {
        let s = BuildStamp(info: [BuildStamp.key: "abc1234 2026-11-30 14:00:00"], path: "/Applications/Rem.app")
        #expect(s.stamp == "abc1234 2026-11-30 14:00:00")
        #expect(s.description == "abc1234 2026-11-30 14:00:00 at /Applications/Rem.app")
    }

    @Test func noStampIsUnstamped() {
        #expect(BuildStamp(info: [:], path: "/x").stamp == "unstamped")
        #expect(BuildStamp(info: [BuildStamp.key: ""], path: "/x").stamp == "unstamped")
    }
}
