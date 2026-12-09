import Foundation
import Testing
@testable import ColShell

/// Settings, Live Activities, Connect Zen: the native messaging manifest Zen and Firefox read to start `colctl`.
@MainActor
@Suite struct BrowserBridgeTests {
    private func temporaryHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("col-browser-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home
    }

    private let command = URL(fileURLWithPath: "/Applications/Col.app/Contents/Helpers/colctl")

    @Test func theManifestNamesTheCommandAndOnlyColsExtension() throws {
        let object = try #require(try JSONSerialization.jsonObject(with: BrowserBridge.manifest(command: command)) as? [String: Any])
        #expect(object["name"] as? String == "ch.rubencatalao.col")
        #expect(object["path"] as? String == command.path)
        #expect(object["type"] as? String == "stdio")
        #expect(object["allowed_extensions"] as? [String] == ["col@rubencatalao.ch"])
    }

    @Test func zensFolderOnlyWhereZenKeepsItsProfiles() throws {
        let home = try temporaryHome()
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(BrowserBridge.manifestFolders(home: home).map(\.lastPathComponent) == ["NativeMessagingHosts"])
        #expect(BrowserBridge.manifestFolders(home: home)[0].path.hasSuffix("Application Support/Mozilla/NativeMessagingHosts"))
        try FileManager.default.createDirectory(at: home.appendingPathComponent("Library/Application Support/zen"), withIntermediateDirectories: true)
        #expect(BrowserBridge.manifestFolders(home: home).count == 2)
        #expect(BrowserBridge.manifestFolders(home: home)[1].path.hasSuffix("Application Support/zen/NativeMessagingHosts"))
    }

    @Test func connectedOnlyWhileAManifestNamesThisCommand() throws {
        let home = try temporaryHome()
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home.appendingPathComponent("Library/Application Support/zen"), withIntermediateDirectories: true)
        #expect(!BrowserBridge.isConnected(home: home, command: command))
        try BrowserBridge.writeManifests(home: home, command: command)
        #expect(BrowserBridge.isConnected(home: home, command: command))
        for folder in BrowserBridge.manifestFolders(home: home) {
            #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("ch.rubencatalao.col.json").path))
        }
        // A Col moved elsewhere is not the one the manifest names.
        #expect(!BrowserBridge.isConnected(home: home, command: URL(fileURLWithPath: "/Users/someone/Applications/Col.app/Contents/Helpers/colctl")))
        BrowserBridge.removeManifests(home: home)
        #expect(!BrowserBridge.isConnected(home: home, command: command))
    }
}
