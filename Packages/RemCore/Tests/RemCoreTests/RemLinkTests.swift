import Foundation
import Testing
@testable import RemCore

/// The `rem://` links that the desktop widget opens.
struct RemLinkTests {
    let id = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!

    @Test func itemLinkRoundTrips() {
        let url = RemLink.item(id).url
        #expect(url.absoluteString == "rem://item/6F9619FF-8B86-D011-B42D-00C04FC964FF")
        #expect(RemLink(url: url) == .item(id))
    }

    @Test func appLink() {
        #expect(RemLink.app.url.absoluteString == "rem://open")
        #expect(RemLink(url: URL(string: "rem://open")!) == .app)
    }

    @Test func otherURLsAreNotLinks() {
        for text in ["https://item/6F9619FF-8B86-D011-B42D-00C04FC964FF", "rem://item/nope", "rem://item", "rem://other"] {
            #expect(RemLink(url: URL(string: text)!) == nil, "\(text)")
        }
    }
}
