import AppKit
import FilmSimCore
import Foundation
import SwiftUI
import Testing
@testable import Latent

extension WorkSafetyTests {
@MainActor @Suite struct WelcomeAndHelpTests {
    private final class OtherCopy {
        private let fd: Int32
        init(_ dir: URL) throws {
            fd = open(dir.path, O_RDONLY)
            try #require(fd >= 0)
            try #require(flock(fd, LOCK_EX | LOCK_NB) == 0)
        }
        deinit { close(fd) }
    }

    private func makeFrame(name: String = "photo.tif") -> CatalogFrame {
        CatalogFrame(
            id: UUID(),
            name: name,
            file: CatalogFileRef(path: "/nowhere/\(name)", bookmark: nil),
            addedAt: Date(timeIntervalSince1970: 1_700_000_000),
            fullWidth: 600,
            fullHeight: 400
        )
    }

    private func writeJSON(_ catalog: LatentCatalog, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(catalog).write(to: url)
    }

    private func menuItems(_ menu: NSMenu) -> [NSMenuItem] {
        menu.update()
        return menu.items.filter { !$0.isSeparatorItem }
    }

    @Test func shownOnFirstStartAndNotOnSecondStartEvenIfUndismissed() async throws {
        let first = try await TestApp()
        #expect(first.model.showWelcome)
        #expect(first.exportTabDefaults.object(forKey: DarkroomViewModel.hasShownWelcomeKey) as? Bool == true)

        // Simulates quitting while the welcome popup is still open.
        let second = try await TestApp(reusing: first)
        #expect(!second.model.showWelcome)
    }

    @Test func welcomeSheetDoesNotBlockApplicationTermination() async throws {
        let app = try await TestApp()
        let window = NSWindow(
            contentRect: NSRect(x: -20000, y: -20000, width: 400, height: 300),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.close() }
        #expect(window.preventsApplicationTerminationWhenModal)
        window.contentView = NSHostingView(rootView: WelcomeView(model: app.model))
        window.layoutIfNeeded()
        #expect(!window.preventsApplicationTerminationWhenModal)
    }

    @Test func startClosesAndOpenGuideOpensExpectedURLAndCloses() async throws {
        let first = try await TestApp()
        var opened: [URL] = []
        first.model.openURL = { opened.append($0) }
        #expect(first.model.showWelcome)
        first.model.dismissWelcome()
        #expect(!first.model.showWelcome)
        #expect(opened.isEmpty)

        let second = try await TestApp()
        second.model.openURL = { opened.append($0) }
        #expect(second.model.showWelcome)
        second.model.openGuideFromWelcome()
        #expect(!second.model.showWelcome)
        #expect(opened == [URL(string: "https://teotzeshuen.github.io/latent/guide/")!])
    }

    @Test func notShownWithPhotosNorAfterRemovingThemAll() async throws {
        let app = try await TestApp { dir in
            try writeJSON(
                LatentCatalog(schemaVersion: 5, frames: [makeFrame()]),
                to: dir.appendingPathComponent("catalog-v2.json")
            )
        }
        #expect(app.model.frames.count == 1)
        #expect(!app.model.showWelcome)
        #expect(app.exportTabDefaults.object(forKey: DarkroomViewModel.hasShownWelcomeKey) as? Bool == true)

        app.model.frames.removeAll()
        app.model.library.refresh()
        #expect(app.model.saveCatalogNow() == nil)

        let relaunched = try await TestApp(reusing: app)
        #expect(relaunched.model.frames.isEmpty)
        #expect(!relaunched.model.showWelcome)
    }

    @Test func notShownDuringCatalogUpdateAndDefaultsUntouched() async throws {
        let app = try await TestApp { dir in
            try writeJSON(
                LatentCatalog(schemaVersion: 4, frames: []),
                to: dir.appendingPathComponent("catalog-v2.json")
            )
        }
        #expect(app.model.pendingCatalogUpdate != nil)
        #expect(!app.model.showWelcome)
        #expect(app.exportTabDefaults.object(forKey: DarkroomViewModel.hasShownWelcomeKey) == nil)
    }

    @Test func notShownWithReadOnlyCatalogAndDefaultsUntouched() async throws {
        var other: OtherCopy?
        let locked = try await TestApp { dir in
            other = try OtherCopy(dir)
        }
        #expect(!locked.model.showWelcome)
        #expect(locked.exportTabDefaults.object(forKey: DarkroomViewModel.hasShownWelcomeKey) == nil)
        withExtendedLifetime(other) {}

        var unreadableURL: URL?
        defer {
            if let unreadableURL {
                try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: unreadableURL.path)
            }
        }
        let unreadable = try await TestApp { dir in
            let url = dir.appendingPathComponent("catalog-v2.json")
            unreadableURL = url
            try writeJSON(LatentCatalog(schemaVersion: 5, frames: []), to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
        }
        #expect(!unreadable.model.showWelcome)
        #expect(unreadable.exportTabDefaults.object(forKey: DarkroomViewModel.hasShownWelcomeKey) == nil)
    }

    @Test func openingFilesFromFinderOnFirstLaunchStillImportsThem() async throws {
        let app = try await TestApp()
        #expect(app.model.showWelcome)
        let incoming = try app.photo("finder.tif", width: 600, height: 40)
        let delegate = LatentAppDelegate()
        delegate.application(NSApplication.shared, open: [incoming])
        delegate.onOpenURLs = { urls in
            app.model.importFiles(urls: urls, fromFinder: true)
        }
        try await app.wait("Finder photo to import") {
            app.model.frames.contains { $0.sourceURL?.lastPathComponent == "finder.tif" }
        }
        #expect(app.model.frames.contains { $0.sourceURL?.lastPathComponent == "finder.tif" })
    }

    @Test func helpCommandsHaveExpectedItemsStayEnabledAndOpenExactURLs() async throws {
        let expected: [(title: String, url: String)] = [
            ("Latent Guide", "https://teotzeshuen.github.io/latent/guide/"),
            ("Latent Help", "https://teotzeshuen.github.io/latent/help/"),
            ("Keyboard Shortcuts", "https://teotzeshuen.github.io/latent/help/#shortcuts"),
            ("Report a Problem…", "https://github.com/TeoTzeShuen/latent/issues"),
        ]

        let app = try await TestApp { dir in
            var frame = makeFrame()
            frame.agentMayEdit = true
            try writeJSON(
                LatentCatalog(schemaVersion: 5, frames: [frame]),
                to: dir.appendingPathComponent("catalog-v2.json")
            )
        }
        var opened: [URL] = []
        app.model.openURL = { opened.append($0) }

        let menu = NSHostingMenu(rootView: HelpCommands(model: app.model))
        let items = menuItems(menu)
        #expect(items.map(\.title) == expected.map(\.title))
        let helpItem = try #require(items.first { $0.title == "Latent Help" })
        #expect(helpItem.keyEquivalent == "?")
        #expect(helpItem.keyEquivalentModifierMask == .command)
        let reportIndex = try #require(menu.items.firstIndex { $0.title == "Report a Problem…" })
        #expect(reportIndex > 0 && menu.items[reportIndex - 1].isSeparatorItem)
        for item in items {
            #expect(item.isEnabled, "\(item.title)")
            menu.performActionForItem(at: menu.index(of: item))
        }
        #expect(opened == expected.map { URL(string: $0.url)! })

        // Stays enabled during agent lock.
        app.model.agent.isAllowed = true
        app.model.agent.hasOpenDialog = { false }
        let answer = await app.model.agent.call("start_session", [:], from: UUID())
        #expect(!answer.isError, "\(answer)")
        try #require(app.model.isAgentLocked)
        for item in menuItems(menu) { #expect(item.isEnabled, "agent lock: \(item.title)") }
        app.model.agent.stop()

        // Stays enabled during catalog update.
        let updating = try await TestApp { dir in
            try writeJSON(
                LatentCatalog(schemaVersion: 4, frames: [makeFrame()]),
                to: dir.appendingPathComponent("catalog-v2.json")
            )
        }
        try #require(updating.model.pendingCatalogUpdate != nil)
        let updateMenu = NSHostingMenu(rootView: HelpCommands(model: updating.model))
        for item in menuItems(updateMenu) { #expect(item.isEnabled, "catalog update: \(item.title)") }
    }
}
}
