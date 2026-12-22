import AppKit
import WebKit
import XCTest
@testable import Search

@MainActor
final class SitePanelPrivacySignalTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testOpenPanelFollowsGlobalPrivacyControlOnItsNextLoad() async throws {
        try XCTSkipUnless(PrivacySignal.possible, "WebKit does not support Global Privacy Control")
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        let panels = SidePanelPages.shared
        let wasOn = browser.prefs.sendsPrivacySignal
        defer {
            panels.drop(in: browser)
            browser.closeAll()
            browser.prefs.sendsPrivacySignal = wasOn
        }

        let probe = try PrivacySignalProbe()
        let server = probe.server
        defer { server.stop() }

        browser.prefs.sendsPrivacySignal = true
        let tab = browser.benchOpen(server.url("/tab"))
        browser.activeID = tab.id
        let shy = browser.benchOpen(server.url("/private"), shy: true)
        panels.loadSite(server.url("/panel"), space: browser.spaceID, in: browser)
        let panel = try XCTUnwrap(panels.web(in: browser))
        let views: [(web: WKWebView, path: String, shy: Bool)] = [
            (tab.web, "/tab", false),
            (panel, "/panel", false),
            (shy.web, "/private", true),
        ]

        for view in views {
            try await probe.waitForLoad(view.web, at: view.path)
            try await probe.check(view.web, at: view.path, enabled: true)
        }

        for enabled in [false, true] {
            let previous = views.map { (probe.count($0.path), probe.count($0.path + "/frame")) }
            for view in views {
                _ = try await view.web.evaluateJavaScript("window.beforePrivacyReload = true")
            }
            browser.prefs.sendsPrivacySignal = enabled
            // The document and its requests keep the value they loaded with.
            for (view, requests) in zip(views, previous) {
                try await probe.check(view.web, at: view.path, enabled: !enabled || view.shy)
                let marker = try await view.web.evaluateJavaScript("window.beforePrivacyReload")
                XCTAssertEqual(marker as? Bool, true, view.path)
                XCTAssertEqual(probe.count(view.path), requests.0, view.path)
            }

            tab.reload()
            panel.reload()
            shy.reload()
            for (view, requests) in zip(views, previous) {
                try await probe.waitForLoad(view.web, at: view.path, after: requests.0, frames: requests.1)
                try await probe.check(view.web, at: view.path, enabled: enabled || view.shy)
            }
            XCTAssertTrue(panels.web(in: browser) === panel)
        }

        // A link to another page in the same panel picks up the switch too.
        browser.prefs.sendsPrivacySignal = false
        panel.load(URLRequest(url: server.url("/next")))
        try await probe.waitForLoad(panel, at: "/next")
        try await probe.check(panel, at: "/next", enabled: false)
        XCTAssertTrue(panels.web(in: browser) === panel)
    }
}

/// The local pages the views load, and what each of them saw and sent.
@MainActor
private struct PrivacySignalProbe {
    let server: LocalPageServer

    init() throws {
        // Separate paths let the server tell which view sent each header.
        let noCache = ["Cache-Control": "no-store"]
        var pages: [String: LocalPageServer.Page] = [:]
        for path in ["/tab", "/panel", "/private", "/next"] {
            pages[path] = .init(
                type: "text/html",
                body: "<!doctype html><iframe src='\(path)/frame'></iframe>",
                headers: noCache
            )
            pages[path + "/frame"] = .init(type: "text/html", body: "<!doctype html><p>Frame</p>", headers: noCache)
            pages[path + "/resource"] = .init(type: "text/plain", body: "resource", headers: noCache)
        }
        server = try LocalPageServer(pages)
    }

    func count(_ path: String) -> Int {
        server.requests.filter { $0 == path }.count
    }

    func waitForLoad(_ web: WKWebView, at path: String, after requests: Int = 0, frames: Int = 0) async throws {
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if count(path) > requests,
               count(path + "/frame") > frames,
               web.url == server.url(path),
               !web.isLoading,
               let ready = try? await web.evaluateJavaScript("""
               document.readyState === 'complete' && frames[0].document.readyState === 'complete' &&
               window.beforePrivacyReload === undefined
               """),
               ready as? Bool == true {
                return
            }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTFail("The requested page did not finish loading at \(path)")
        throw NSError(domain: "SitePanelPrivacySignalTests", code: 1)
    }

    func check(_ web: WKWebView, at path: String, enabled: Bool) async throws {
        let main = try await web.evaluateJavaScript("navigator.globalPrivacyControl")
        let frame = try await web.evaluateJavaScript("frames[0].navigator.globalPrivacyControl")
        XCTAssertEqual(main as? Bool, enabled, "\(path) document")
        XCTAssertEqual(frame as? Bool, enabled, "\(path) frame")

        let resource = path + "/resource"
        let before = count(resource)
        let response = try await web.callAsyncJavaScript(
            "return await (await fetch(path, {cache: 'no-store'})).text()",
            arguments: ["path": resource],
            in: nil,
            contentWorld: .page
        )
        XCTAssertEqual(response as? String, "resource", resource)
        XCTAssertGreaterThan(count(resource), before, resource)
        for request in [path, path + "/frame", resource] {
            XCTAssertEqual(server.header("Sec-GPC", of: request), enabled ? "1" : nil, request)
        }
    }
}
