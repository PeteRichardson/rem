import Foundation
import SwiftData
import Testing
@testable import RemCore

struct QuadrantNamesStoreTests {
    @Test func aNewStoreHasTheDefaults() throws {
        let f = try Fixture()
        #expect(try f.repo.quadrantNames() == QuadrantNames())
    }

    @Test func setTextIsKeptInTheStore() throws {
        let f = try Fixture()
        try f.repo.setQuadrantText("Now", .doFirst, .title)
        try f.repo.setQuadrantText("Hot", .doFirst, .heading)
        try f.repo.setQuadrantText("Bin it.", .eliminate, .action)

        // A second repository on the same store, as another process sees it.
        let other = ItemRepository(container: f.container)
        let names = try other.quadrantNames()
        #expect(names.title(.doFirst) == "Now")
        #expect(names.heading(.doFirst) == "Hot")
        #expect(names.action(.eliminate) == "Bin it.")
        #expect(names.title(.eliminate) == "ELIMINATE")
    }

    @Test func setRejectsADuplicateTitleAndKeepsTheOldOne() throws {
        let f = try Fixture()
        try f.repo.setQuadrantText("Later", .plan, .title)
        #expect(throws: RemError.self) { try f.repo.setQuadrantText("later", .doFirst, .title) }
        #expect(try f.repo.quadrantNames().title(.doFirst) == "DO")
    }

    @Test func resetOneTextOrAllTextsOfAQuadrant() throws {
        let f = try Fixture()
        try f.repo.setQuadrantText("Now", .doFirst, .title)
        try f.repo.setQuadrantText("Hot", .doFirst, .heading)
        try f.repo.resetQuadrantText(.doFirst, .title)
        var names = try f.repo.quadrantNames()
        #expect(names.title(.doFirst) == "DO")
        #expect(names.heading(.doFirst) == "Hot")

        try f.repo.resetQuadrantText(.doFirst)
        names = try f.repo.quadrantNames()
        #expect(names == QuadrantNames())
    }

    @Test func mergeDuplicatesKeepsOneRecordForEachQuadrant() throws {
        let f = try Fixture()
        // Two devices set texts of DO at the same time: CloudKit gives two records.
        let older = QuadrantLabel(quadrant: .doFirst, modifiedAt: f.clock)
        older.title = "Now"
        older.heading = "Old heading"
        let newer = QuadrantLabel(quadrant: .doFirst, modifiedAt: f.clock + 10)
        newer.heading = "New heading"
        f.repo.context.insert(older)
        f.repo.context.insert(newer)
        try f.repo.context.save()

        #expect(try f.repo.mergeDuplicates() == 1)
        #expect(try f.repo.context.fetchCount(FetchDescriptor<QuadrantLabel>()) == 1)
        let names = try f.repo.quadrantNames()
        #expect(names.heading(.doFirst) == "New heading")
        #expect(names.title(.doFirst) == "Now")
    }
}
