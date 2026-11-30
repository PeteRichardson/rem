import Foundation
import Testing
@testable import RemCore

/// Move and reprioritize, as the widget buttons, the app's drop on a sidebar quadrant and
/// the app's keys do it.
struct ReprioritizeTests {
    // MARK: - Move to a quadrant

    @Test func moveToQuadrantKeepsTheRank() throws {
        let f = try Fixture()
        let call = try f.add("Call", .uih)
        let mow = try f.add("Mow", .uil)
        try f.repo.moveToQuadrant([call, mow], .plan)
        #expect(call.tPriority == .nuih)
        #expect(mow.tPriority == .nuil)
    }

    @Test func aMovedSubItemBecomesATopLevelItemOfTheQuadrant() throws {
        let f = try Fixture()
        let trip = try f.add("Trip", .nui)
        let book = try f.add("Book hotel", under: trip)
        try f.repo.moveToQuadrant([book], .doFirst)
        #expect(book.parent == nil)
        #expect(try f.repo.grid()[.doFirst]?.map(\.title) == ["Book hotel"])
        #expect(try f.repo.grid()[.plan]?.map(\.title) == ["Trip"])
    }

    @Test func anItemUnderAnotherSelectedItemMovesWithIt() throws {
        let f = try Fixture()
        let trip = try f.add("Trip", .nui)
        let book = try f.add("Book hotel", under: trip)
        try f.repo.moveToQuadrant([trip, book], .doFirst)
        #expect(book.parent === trip)
        #expect(try f.repo.grid()[.doFirst]?.map(\.title) == ["Trip"])
    }

    // MARK: - Rank and order

    private func doTitles(_ f: Fixture) throws -> [String] {
        try f.repo.grid()[.doFirst]?.map(\.title) ?? []
    }

    @Test func setRankKeepsTheQuadrant() throws {
        let f = try Fixture()
        let call = try f.add("Call", .ui)
        try f.repo.setRank([call], .high)
        #expect(call.tPriority == .uih)
    }

    @Test func stepRankStopsAtTheEndRanks() throws {
        let f = try Fixture()
        let high = try f.add("high", .uih)
        let normal = try f.add("normal", .ui)
        try f.repo.stepRank([high, normal], up: true)
        #expect([high.rank, normal.rank] == [.high, .high])
        try f.repo.stepRank([high, normal], up: false)
        try f.repo.stepRank([high, normal], up: false)
        try f.repo.stepRank([high, normal], up: false)
        #expect([high.rank, normal.rank] == [.low, .low])
        #expect(high.quadrant == .doFirst)
    }

    @Test func moveUpPassesTheItemAbove() throws {
        let f = try Fixture()
        try f.add("a", .ui)
        let b = try f.add("b", .ui)
        try f.repo.moveInQuadrant([b], up: true)
        #expect(try doTitles(f) == ["b", "a"])
    }

    @Test func movePastAnItemOfAnotherRankTakesItsRank() throws {
        let f = try Fixture()
        try f.add("high", .uih)
        let normal = try f.add("normal", .ui)
        try f.repo.moveInQuadrant([normal], up: true)
        #expect(try doTitles(f) == ["normal", "high"])
        #expect(normal.rank == .high)
    }

    @Test func aBlockOfSelectedItemsMovesTogether() throws {
        let f = try Fixture()
        try f.add("a", .ui)
        let b = try f.add("b", .ui)
        let c = try f.add("c", .ui)
        try f.repo.moveInQuadrant([b, c], up: true)
        #expect(try doTitles(f) == ["b", "c", "a"])
        try f.repo.moveInQuadrant([b, c], up: true)
        #expect(try doTitles(f) == ["b", "c", "a"])
        try f.repo.moveInQuadrant([c, b], up: false)
        #expect(try doTitles(f) == ["a", "b", "c"])
    }

    @Test func aSubItemMovesAmongItsOpenSiblings() throws {
        let f = try Fixture()
        let trip = try f.add("Trip", .ui)
        try f.add("Book", under: trip)
        try f.repo.complete(try f.add("Paid", under: trip))
        let pack = try f.add("Pack", under: trip)
        try f.repo.moveInQuadrant([pack], up: true)
        #expect(trip.sortedChildren.filter { !$0.isCompleted }.map(\.title) == ["Pack", "Book"])
    }
}
