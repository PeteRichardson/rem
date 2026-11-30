import Testing
@testable import RemCore

struct TitleParserTests {
    @Test func tagWordsLeaveTheTitle() {
        let split = TitleParser.split("Buy cereal #Groceries")
        #expect(split.title == "Buy cereal")
        #expect(split.tags == ["groceries"])
    }

    @Test func tagsAnywhereAndSpacesCollapse() {
        let split = TitleParser.split("  Buy #home  milk   #urgent ")
        #expect(split.title == "Buy milk")
        #expect(split.tags == ["home", "urgent"])
    }

    @Test func aLoneHashAndAMidWordHashStayInTheTitle() {
        let split = TitleParser.split("Learn C# # now ##")
        #expect(split.title == "Learn C# # now ##")
        #expect(split.tags.isEmpty)
    }

    @Test func onlyTagWordsGiveAnEmptyTitle() {
        let split = TitleParser.split("#groceries")
        #expect(split.title.isEmpty)
        #expect(split.tags == ["groceries"])
    }

    @Test func aRepeatedTagIsGivenOnce() {
        #expect(TitleParser.split("Milk #Home #home").tags == ["home"])
    }
}
