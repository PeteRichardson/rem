import Foundation
import SwiftData
import Testing
@testable import RemCore

struct InspectorSettingTests {
    @Test func aNewStoreShowsTheInspector() throws {
        let f = try Fixture()
        #expect(try f.repo.inspectorStart() == .shown)
        #expect(try f.repo.inspectorShownInNewWindow() == true)
    }

    @Test(arguments: [
        (InspectorStart.hidden, true, false),
        (.hidden, false, false),
        (.shown, true, true),
        (.shown, false, true),
        (.lastState, true, true),
        (.lastState, false, false),
    ])
    func eachValueSetsTheNewWindow(start: InspectorStart, lastShown: Bool, expected: Bool) throws {
        let f = try Fixture()
        try f.repo.setInspectorStart(start)
        try f.repo.recordInspector(shown: lastShown)

        // A second repository on the same store, as the next launch sees it.
        let other = ItemRepository(container: f.container)
        #expect(try other.inspectorStart() == start)
        #expect(try other.inspectorShownInNewWindow() == expected)
    }

    @Test func theLastChangeOfTheStateIsKept() throws {
        let f = try Fixture()
        try f.repo.setInspectorStart(.lastState)
        try f.repo.recordInspector(shown: false)
        f.clock += 1
        try f.repo.recordInspector(shown: true)
        #expect(try f.repo.inspectorShownInNewWindow() == true)
        #expect(try f.repo.context.fetchCount(FetchDescriptor<Setting>()) == 2)
    }

    @Test func mergeDuplicatesKeepsTheNewestRecordForEachKey() throws {
        let f = try Fixture()
        // Two devices set the value at the same time: CloudKit gives two records.
        f.repo.context.insert(Setting(key: .inspectorStart, value: "hidden", modifiedAt: f.clock + 10))
        f.repo.context.insert(Setting(key: .inspectorStart, value: "lastState", modifiedAt: f.clock))
        f.repo.context.insert(Setting(key: .inspectorLastShown, value: "false", modifiedAt: f.clock))
        try f.repo.context.save()

        #expect(try f.repo.mergeDuplicates() == 1)
        #expect(try f.repo.context.fetchCount(FetchDescriptor<Setting>()) == 2)
        #expect(try f.repo.inspectorStart() == .hidden)
    }
}
