import Foundation
import RemCore
import Testing
@testable import Rem

/// A new window gets its inspector state from the setting, and the user's changes are recorded.
@MainActor
struct WorkspaceInspectorTests {
    /// An app store on a new store file, as at a new launch.
    private func makeStore(_ url: URL) -> AppStore {
        AppStore(environment: [StoreLocation.overrideVariable: url.path])
    }

    private func newStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: "rem-tests-\(UUID().uuidString)")
            .appending(path: "Rem.store")
    }

    @Test func aNewWindowShowsTheInspectorByDefault() {
        let store = makeStore(newStoreURL())
        #expect(store.inspectorStart == .shown)
        #expect(Workspace(store: store).showInspector)
    }

    @Test func aNewWindowHidesTheInspectorWhenTheSettingIsHidden() {
        let store = makeStore(newStoreURL())
        store.setInspectorStart(.hidden)
        #expect(Workspace(store: store).showInspector == false)
    }

    @Test func asLastTimeUsesTheStateTheUserLeftAfterARelaunch() {
        let url = newStoreURL()
        let store = makeStore(url)
        store.setInspectorStart(.lastState)
        let window = Workspace(store: store)
        window.toggleInspector()
        #expect(window.showInspector == false)

        let relaunched = makeStore(url)
        #expect(relaunched.inspectorStart == .lastState)
        #expect(Workspace(store: relaunched).showInspector == false)
    }

    @Test func closingTheInspectorWithoutTheToggleIsRecordedToo() {
        let url = newStoreURL()
        let store = makeStore(url)
        store.setInspectorStart(.lastState)
        // The user drags the inspector closed: SwiftUI sets the binding directly.
        Workspace(store: store).showInspector = false
        #expect(Workspace(store: makeStore(url)).showInspector == false)
    }

    @Test func aChangeOfTheSettingDoesNotChangeAnOpenWindow() {
        let store = makeStore(newStoreURL())
        let window = Workspace(store: store)
        store.setInspectorStart(.hidden)
        #expect(window.showInspector)
    }
}
