// edgecover: hides the 1pt outline macOS draws around windows, with a line on each screen edge a window touches.
// The lines stay put and only turn on or off, so they never trail behind a window; an empty workspace shows none.
// AeroSpace posts dev.whyyor.edgecover on every workspace switch (exec-on-workspace-change in aerospace.toml).
// Usage: edgecover   started at login by launchd (nix/modules/services.nix)
import AppKit
import notify

let color = NSColor(srgbRed: 11 / 255, green: 14 / 255, blue: 19 / 255, alpha: 1)   // Rex background, #0b0e13
let line: CGFloat = 1
let edgeLine: CGFloat = 2   // top and bottom: windows can sit 1pt short of the edge, so cover that gap too

struct Strip { let window: NSWindow; let area: CGRect; let touches: (CGRect) -> Bool }
var strips: [Strip] = []

func makeWindow(_ r: NSRect) -> NSWindow {
    let w = NSWindow(contentRect: r, styleMask: .borderless, backing: .buffered, defer: false)
    w.level = .floating   // above windows, below the menu bar
    w.backgroundColor = color
    w.hasShadow = false
    w.ignoresMouseEvents = true
    w.isReleasedWhenClosed = false
    w.animationBehavior = .none
    w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    w.alphaValue = 0
    w.setFrame(r, display: true)
    w.orderFrontRegardless()
    return w
}

func build() {
    strips.forEach { $0.window.orderOut(nil) }
    let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
    strips = NSScreen.screens.flatMap { s -> [Strip] in
        let a = s.visibleFrame
        // window list coordinates start at the top left of the primary screen
        let q = CGRect(x: a.minX, y: primaryHeight - a.maxY, width: a.width, height: a.height)
        return [
            Strip(window: makeWindow(NSRect(x: a.minX, y: a.maxY - edgeLine, width: a.width, height: edgeLine)), area: q) { abs($0.minY - q.minY) <= 2 },
            Strip(window: makeWindow(NSRect(x: a.minX, y: a.minY, width: a.width, height: edgeLine)), area: q) { abs($0.maxY - q.maxY) <= 2 },
            Strip(window: makeWindow(NSRect(x: a.minX, y: a.minY, width: line, height: a.height)), area: q) { abs($0.minX - q.minX) <= 2 },
            Strip(window: makeWindow(NSRect(x: a.maxX - line, y: a.minY, width: line, height: a.height)), area: q) { abs($0.maxX - q.maxX) <= 2 },
        ]
    }
    update()
}

func appWindows() -> [CGRect] {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return [] }
    return list.compactMap { w in
        guard (w[kCGWindowLayer as String] as? Int) == 0, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
              let b = w[kCGWindowBounds as String] as? NSDictionary,
              let r = CGRect(dictionaryRepresentation: b as CFDictionary), r.width > 100, r.height > 100 else { return nil }
        return r
    }
}

func update() {
    let windows = appWindows()
    for s in strips {
        // mostly on this screen: AeroSpace parks hidden windows in a corner with 1pt showing
        let on = windows.contains { r in
            let i = r.intersection(s.area)
            return !i.isNull && i.width * i.height > r.width * r.height * 0.9 && s.touches(r)
        }
        let alpha: CGFloat = on ? 1 : 0
        if s.window.alphaValue != alpha { s.window.alphaValue = alpha }
    }
}

// windows move a few frames after the event, so look every 8ms for 300ms
var burst: DispatchSourceTimer?
func follow() {
    burst?.cancel()
    let end = Date().addingTimeInterval(0.3)
    let t = DispatchSource.makeTimerSource(queue: .main)
    t.schedule(deadline: .now(), repeating: .milliseconds(8))
    t.setEventHandler { update(); if Date() > end { t.cancel() } }
    t.resume()
    burst = t
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
build()
NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                       object: nil, queue: .main) { _ in build() }
for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
             NSWorkspace.activeSpaceDidChangeNotification] {
    NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in follow() }
}
var token: Int32 = 0
notify_register_dispatch("dev.whyyor.edgecover", &token, DispatchQueue.main) { _ in follow() }
// catches what sends no event, like closing one of an app's windows
let slow = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in update() }
slow.tolerance = 0.3
app.run()
