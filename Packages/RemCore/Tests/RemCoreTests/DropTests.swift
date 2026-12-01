import Foundation
import Testing
@testable import RemCore

/// A drag of top-level rows to a place in one quadrant section of the Priority order (issue
/// #28). The top edge of a section gives the high rank, the bottom edge the low rank, and the
/// middle of another section the normal rank. In the middle of its own section, the item takes
/// the rank of the row above, so that it stays where the user dropped it.
struct DropTests {
    /// The open rows of one quadrant, as the section shows them.
    private func rows(_ f: Fixture, _ quadrant: Quadrant) throws -> [Item] {
        (try f.repo.grid()[quadrant] ?? []).filter { !$0.isCompleted }
    }

    private func titles(_ f: Fixture, _ quadrant: Quadrant) throws -> [String] {
        try rows(f, quadrant).map(\.title)
    }

    @Test func theTopEdgeOfAnotherSectionGivesTheHighRank() throws {
        let f = try Fixture()
        try f.add("a", .ui)
        try f.add("b", .ui)
        let moved = try f.add("moved", .nuil)
        try f.repo.drop([moved], at: 0, in: .doFirst, rows: try rows(f, .doFirst))
        #expect(moved.tPriority == .uih)
        #expect(try titles(f, .doFirst) == ["moved", "a", "b"])
    }

    @Test func theBottomEdgeGivesTheLowRank() throws {
        let f = try Fixture()
        try f.add("a", .uih)
        try f.add("b", .ui)
        let moved = try f.add("moved", .nuih)
        try f.repo.drop([moved], at: 2, in: .doFirst, rows: try rows(f, .doFirst))
        #expect(moved.tPriority == .uil)
        #expect(try titles(f, .doFirst) == ["a", "b", "moved"])
    }

    @Test func theMiddleOfAnotherSectionGivesTheNormalRank() throws {
        let f = try Fixture()
        try f.add("high", .uih)
        try f.add("normal 1", .ui)
        try f.add("normal 2", .ui)
        try f.add("low", .uil)
        let moved = try f.add("moved", .nuih)
        // Between "normal 1" and "normal 2".
        try f.repo.drop([moved], at: 2, in: .doFirst, rows: try rows(f, .doFirst))
        #expect(moved.tPriority == .ui)
        #expect(try titles(f, .doFirst) == ["high", "normal 1", "moved", "normal 2", "low"])
    }

    @Test func theNormalRankGoesNextToTheNormalRowsWhenTheDropIsAmongHighRows() throws {
        let f = try Fixture()
        try f.add("high 1", .uih)
        try f.add("high 2", .uih)
        try f.add("normal", .ui)
        let moved = try f.add("moved", .nuih)
        // Between "high 1" and "high 2": a normal item cannot show there.
        try f.repo.drop([moved], at: 1, in: .doFirst, rows: try rows(f, .doFirst))
        #expect(moved.tPriority == .ui)
        #expect(try titles(f, .doFirst) == ["high 1", "high 2", "moved", "normal"])
    }

    @Test func theMiddleOfItsOwnSectionTakesTheRankOfTheRowAbove() throws {
        let f = try Fixture()
        try f.add("high 1", .uih)
        try f.add("high 2", .uih)
        try f.add("normal", .ui)
        let moved = try f.add("moved", .uil)
        try f.repo.drop([moved], at: 1, in: .doFirst, rows: try rows(f, .doFirst))
        #expect(moved.tPriority == .uih)
        #expect(try titles(f, .doFirst) == ["high 1", "moved", "high 2", "normal"])
    }

    @Test func aMoveDownInItsOwnSectionCountsThePlaceWithoutTheItem() throws {
        let f = try Fixture()
        let moved = try f.add("moved", .ui)
        try f.add("a", .ui)
        try f.add("b", .ui)
        try f.add("c", .ui)
        // The drop is between "b" and "c" (offset 3 in the rows that include "moved").
        try f.repo.drop([moved], at: 3, in: .doFirst, rows: try rows(f, .doFirst))
        #expect(moved.tPriority == .ui)
        #expect(try titles(f, .doFirst) == ["a", "b", "moved", "c"])
    }

    @Test func anEmptySectionGivesTheNormalRank() throws {
        let f = try Fixture()
        let moved = try f.add("moved", .uih)
        try f.repo.drop([moved], at: 0, in: .eliminate, rows: [])
        #expect(moved.tPriority == .nuni)
    }

    @Test func aSubItemBecomesATopLevelItem() throws {
        let f = try Fixture()
        try f.add("a", .ui)
        let trip = try f.add("Trip", .nui)
        let book = try f.add("Book", under: trip)
        try f.repo.drop([book], at: 1, in: .doFirst, rows: try rows(f, .doFirst))
        #expect(book.parent == nil)
        #expect(book.tPriority == .uil)
        #expect(try titles(f, .doFirst) == ["a", "Book"])
    }

    @Test func severalItemsKeepTheirOrderAtTheDropPlace() throws {
        let f = try Fixture()
        try f.add("a", .ui)
        try f.add("b", .ui)
        let x = try f.add("x", .nui)
        let y = try f.add("y", .uni)
        let trip = try f.add("Trip", .nuni)
        let book = try f.add("Book", under: trip)
        try f.repo.drop([x, y, trip, book], at: 1, in: .doFirst, rows: try rows(f, .doFirst))
        #expect(try titles(f, .doFirst) == ["a", "x", "y", "Trip", "b"])
        #expect(book.parent === trip)
    }

    // MARK: - Sub-items

    @Test func aDropAmongSubItemsChangesOnlyTheManualOrder() throws {
        let f = try Fixture()
        let trip = try f.add("Trip", .ui)
        let book = try f.add("Book", under: trip, .uih)
        let pack = try f.add("Pack", under: trip, .uil)
        let go = try f.add("Go", under: trip)
        try f.repo.drop([go], at: 1, among: trip.sortedChildren, of: trip)
        #expect(trip.sortedChildren == [book, go, pack])
        #expect(go.tPriority == .ui)
        try f.repo.drop([book], at: 3, among: trip.sortedChildren, of: trip)
        #expect(trip.sortedChildren == [go, pack, book])
    }

    @Test func aTopLevelItemDroppedAmongSubItemsBecomesASubItem() throws {
        let f = try Fixture()
        let trip = try f.add("Trip", .ui)
        let book = try f.add("Book", under: trip)
        let call = try f.add("Call", .nui)
        try f.repo.drop([call], at: 0, among: trip.sortedChildren, of: trip)
        #expect(trip.sortedChildren == [call, book])
    }
}
