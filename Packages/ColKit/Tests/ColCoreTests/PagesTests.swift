import Foundation
import Testing
@testable import ColCore

struct PagesTests {
    @Test func aStackShowsItsFirstWidgetWithSomethingToShow() {
        let stack = WidgetStack([.music, .clock])
        #expect(stack.shown { $0 == .music || $0 == .clock } == .music)
        #expect(stack.shown { $0 == .clock } == .clock)
    }

    @Test func aStackFallsBackOnItsLastWidget() {
        #expect(WidgetStack([.music]).shown { _ in false } == .music)
        #expect(WidgetStack([]).shown { _ in true } == nil)
    }

    @Test func islet1PagesBecomePagesInTheSameOrder() {
        let deck = PageDeck.migrating(enabledPages: ["tools", "shelf", "unknown", "tools"])
        // The prompter and the AI apps, new in 2.0, come right after Home.
        #expect(deck.pages.map(\.id) == [PageDeck.homeID, "prompter", "ai", "tools", "shelf"])
        #expect(deck.pages[1].stacks == [WidgetStack([.prompter])])
        #expect(deck.pages[2].stacks == [WidgetStack([.ai])])
        #expect(deck.pages[3].stacks == [WidgetStack([.tools])])
        #expect(deck.validated() == deck)
    }

    @Test func islet1WithoutASavedListKeepsItsDefaultPages() {
        let deck = PageDeck.migrating(enabledPages: nil)
        #expect(deck.pages.map(\.id) == [PageDeck.homeID, "prompter", "ai", "shelf", "clipboard", "tools", "system"])
        // Every page turned off in Islet: Home, and what 2.0 brings.
        #expect(PageDeck.migrating(enabledPages: []).pages.map(\.id) == [PageDeck.homeID, "prompter", "ai"])
    }

    @Test func validationDropsWhatAPlaceCannotHold() {
        let deck = PageDeck(pages: [
            // The clock cannot fill a page; a repeated widget appears once.
            PageLayout(id: "a", stacks: [WidgetStack([.clock, .agenda, .agenda])]),
            // The shelf cannot share a page; left alone, the clock cannot fill one: nothing is left, the page goes.
            PageLayout(id: "b", stacks: [WidgetStack([.shelf]), WidgetStack([.clock])]),
            // The agenda can do both: it stays, across the page.
            PageLayout(id: "c", stacks: [WidgetStack([.system]), WidgetStack([.agenda])]),
            // A repeated id goes.
            PageLayout(id: "a", stacks: [WidgetStack([.system])]),
        ]).validated()
        #expect(deck.pages.map(\.id) == ["a", "c"])
        #expect(deck.pages[0].stacks == [WidgetStack([.agenda])])
        #expect(deck.pages[1].stacks == [WidgetStack([.agenda])])
    }

    @Test func aDeckKeepsAtLeastOnePage() {
        #expect(PageDeck(pages: []).validated().pages.map(\.id) == [PageDeck.homeID])
        var deck = PageDeck(pages: [PageLayout(id: "only", stacks: [WidgetStack([.system])])])
        deck.remove("only")
        #expect(deck.pages.count == 1)
    }

    @Test func columnsSplitAndMergeKeepingWhatFits() {
        var page = PageLayout(id: "p", stacks: [WidgetStack([.music, .clock]), WidgetStack([.agenda])])
        page.setColumns(1)
        #expect(page.stacks == [WidgetStack([.music, .agenda])])
        page.setColumns(2)
        #expect(page.stacks == [WidgetStack([.music]), WidgetStack([.agenda])])
        var shelf = PageLayout(id: "s", stacks: [WidgetStack([.shelf])])
        shelf.setColumns(2)
        #expect(shelf.stacks == [WidgetStack([.clock]), WidgetStack([.agenda])])
    }

    @Test func pagesMoveAndAreFoundByWidget() {
        var deck = PageDeck.standard
        deck.move("system", by: -10)
        #expect(deck.pages.first?.id == "system")
        #expect(deck.firstPage(holding: .shelf)?.id == "shelf")
        #expect(deck.firstPage(holding: .clock)?.id == PageDeck.homeID)
    }

    @Test func aDeckSurvivesItsOwnEncoding() throws {
        let data = try JSONEncoder().encode(PageDeck.standard)
        #expect(try JSONDecoder().decode(PageDeck.self, from: data) == PageDeck.standard)
    }

    @Test func everyPageKeepsItsIconBesideTheCamera() {
        // A small island (about 90 points a side): seven pages, Settings.
        let seven = TabRow.plan(pages: 7, buttons: 1, room: 90.5)
        #expect(seven?.left == 4 && seven?.right == 3)
        #expect(seven.map { abs($0.cell - 22.625) < 0.001 } == true)
        // With Live too, the tabs tighten rather than disappear.
        let live = TabRow.plan(pages: 7, buttons: 2, room: 90.5)
        #expect(live?.left == 5 && live?.right == 2)
        #expect(live.map { abs($0.cell - 18.1) < 0.001 } == true)
        #expect(TabRow.iconSize(in: 18.1) < 12.5 && TabRow.iconSize(in: 22.6) == 12.5)
        // Room enough: all on the left, at their roomiest.
        #expect(TabRow.plan(pages: 3, buttons: 1, room: 90.5) == TabRow.Plan(left: 3, right: 0, cell: 24))
        // Too many for the tightest tab: the page menu.
        #expect(TabRow.plan(pages: 9, buttons: 2, room: 90.5) == nil)
        #expect(TabRow.plan(pages: 0, buttons: 1, room: 90.5) == nil)
    }

    @Test func theOpenIslandAnswersItsOwnKeys() {
        #expect(IslandKey.action(keyCode: 123, characters: nil, command: false, otherModifiers: false) == .previousPage)
        #expect(IslandKey.action(keyCode: 124, characters: nil, command: false, otherModifiers: false) == .nextPage)
        #expect(IslandKey.action(keyCode: 53, characters: nil, command: false, otherModifiers: false) == .close)
        #expect(IslandKey.action(keyCode: 18, characters: "1", command: true, otherModifiers: false) == .page(0))
        #expect(IslandKey.action(keyCode: 25, characters: "9", command: true, otherModifiers: false) == .page(8))
        #expect(IslandKey.action(keyCode: 43, characters: ",", command: true, otherModifiers: false) == .settings)
        // Typing, ⌘0, and arrows with Shift or Option stay with whatever else wants them.
        #expect(IslandKey.action(keyCode: 0, characters: "a", command: false, otherModifiers: false) == nil)
        #expect(IslandKey.action(keyCode: 29, characters: "0", command: true, otherModifiers: false) == nil)
        #expect(IslandKey.action(keyCode: 124, characters: nil, command: false, otherModifiers: true) == nil)
        #expect(IslandKey.action(keyCode: 124, characters: nil, command: true, otherModifiers: false) == nil)
    }
}
