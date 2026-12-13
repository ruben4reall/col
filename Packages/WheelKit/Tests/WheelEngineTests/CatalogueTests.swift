import Foundation
import Testing
@testable import WheelEngine

@Suite struct CatalogueTests {
    private let ids = WheelEngine.catalogue.map(\.id)

    @Test func everyPetalHasItsSwitch() {
        #expect(Set(ids).count == ids.count)
        for format in OutputFormat.allCases { #expect(ids.contains("convert.\(format.rawValue)"), "\(format)") }
        for tool in FileTool.allCases { #expect(ids.contains(PetalNames.id(of: tool)), "\(tool)") }
        for action in FileAction.allCases { #expect(ids.contains("actions.\(action)"), "\(action)") }
        for command in Registry.commands { #expect(ids.contains(PetalNames.id(of: command)), "\(command.id)") }
    }

    @Test func everySwitchHasItsPetal() {
        let known = Set(OutputFormat.allCases.map { "convert.\($0.rawValue)" }).union(FileTool.allCases.map(PetalNames.id(of:)))
            .union(FileAction.allCases.map { "actions.\($0)" }).union(Registry.commands.map { PetalNames.id(of: $0) })
            .union(["convert.photos-pptx"])
        for id in ids { #expect(known.contains(id), "\(id)") }
        for id in WheelEngine.offAtFirst { #expect(known.contains(id), "\(id)") }
    }

    @Test func toolsAndActionsAllHaveAPicture() {
        for choice in WheelEngine.catalogue where choice.mode != .convert { #expect(choice.symbol != nil, "\(choice.id)") }
    }

    @Test func aPetalTurnedOffLeavesTheWheel() {
        let note = URL(fileURLWithPath: "/tmp/note.md")
        let all = WheelEngine.petals(.convert, for: [note]) { _ in true }.map(\.id)
        #expect(all.first == "convert.pdf")
        #expect(all.contains("convert.docx"))
        let fewer = WheelEngine.petals(.convert, for: [note]) { $0 != "convert.docx" }.map(\.id)
        #expect(fewer == all.filter { $0 != "convert.docx" })
        #expect(WheelEngine.petals(.convert, for: []) { _ in true }.isEmpty)
    }
}
