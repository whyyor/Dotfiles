// wsring: hides the corner flash when switching to workspace 1 (browser) or 2 (Rex). squarecorners' corner pieces reach a window
// a frame or two after AeroSpace moves it, so the rounded corners and light outline flash. ctrl-1/ctrl-2 send
// `notifyutil -p dev.whyyor.wsring.go.<N>`; this resident app first shows a #0b0e13 ring around each screen's window
// area, as small as it can be: a 1pt line over the window outline and, in each corner, just the part a rounded
// corner leaves bare. Then it switches, waits until the windows are still, and fades the ring out.
// Usage: wsring   started at login by launchd (nix/modules/services.nix)
// Tuning without a restart: "fade_ms checks" in ~/.config/wsring/tune, then `pkill -HUP -x wsring`
import AppKit
import notify

var fade = 0.02, checks = 2   // tuned by eye: no fade let a rare flash through, 1 check a frequent one
let line: CGFloat = 1, radius: CGFloat = 12, curve: CGFloat = 10   // squarecorners' corner geometry

func readTune() {
    guard let text = try? String(contentsOfFile: NSHomeDirectory() + "/.config/wsring/tune", encoding: .utf8) else { return }
    let v = text.split(whereSeparator: { $0 == " " || $0 == "\n" }).compactMap { Double($0) }
    if v.count > 0 { fade = v[0] / 1000 }
    if v.count > 1 { checks = Int(v[1]) }
}
readTune()
signal(SIGHUP, SIG_IGN)
let hup = DispatchSource.makeSignalSource(signal: SIGHUP, queue: .main)
hup.setEventHandler { readTune() }
hup.resume()

// the part of a corner square outside the rounded window corner (arc centred at the square's inner corner)
final class Wedge: NSView {
    let flipX: Bool, flipY: Bool
    init(flipX: Bool, flipY: Bool) { self.flipX = flipX; self.flipY = flipY; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        let s = bounds.width
        let c = CGPoint(x: flipX ? 0 : s, y: flipY ? s : 0)
        let path = NSBezierPath(rect: bounds)
        path.appendOval(in: NSRect(x: c.x - curve, y: c.y - curve, width: curve * 2, height: curve * 2))
        path.windingRule = .evenOdd
        color.setFill()
        path.fill()
    }
}
let aerospace = "/opt/homebrew/bin/aerospace"
let color = NSColor(srgbRed: 11 / 255, green: 14 / 255, blue: 19 / 255, alpha: 1)

func piece(_ r: NSRect, _ view: NSView?) -> NSWindow {
    let w = NSWindow(contentRect: r, styleMask: .borderless, backing: .buffered, defer: false)
    w.level = .screenSaver
    w.backgroundColor = view == nil ? color : .clear
    w.isOpaque = view == nil
    w.hasShadow = false
    w.ignoresMouseEvents = true
    w.isReleasedWhenClosed = false
    w.animationBehavior = .none
    w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    if let view { w.contentView = view }
    w.alphaValue = 0
    w.setFrame(r, display: true)
    w.orderFrontRegardless()
    return w
}
var strips: [NSWindow] = []
var generation = 0

// strips stay ordered in at alpha 0, so showing them is one alpha change
func build() {
    strips.forEach { $0.orderOut(nil) }
    strips = NSScreen.screens.flatMap { s -> [NSWindow] in
        let a = s.visibleFrame, r = radius, t = line
        let bottom = a.minY - 1   // windows stop 1pt short of the bottom of the area: their corners sit 1pt higher
        return [piece(NSRect(x: a.minX + r, y: a.maxY - t, width: a.width - 2 * r, height: t), nil),
                piece(NSRect(x: a.minX + r, y: a.minY, width: a.width - 2 * r, height: t + 1), nil),
                piece(NSRect(x: a.minX, y: a.minY + r, width: t, height: a.height - 2 * r), nil),
                piece(NSRect(x: a.maxX - t, y: a.minY + r, width: t, height: a.height - 2 * r), nil),
                piece(NSRect(x: a.minX, y: a.maxY - r, width: r, height: r), Wedge(flipX: false, flipY: false)),
                piece(NSRect(x: a.maxX - r, y: a.maxY - r, width: r, height: r), Wedge(flipX: true, flipY: false)),
                piece(NSRect(x: a.minX, y: bottom + 1, width: r, height: r), Wedge(flipX: false, flipY: true)),
                piece(NSRect(x: a.maxX - r, y: bottom + 1, width: r, height: r), Wedge(flipX: true, flipY: true))]
    }
}

// every normal-level window on screen (squarecorners' pieces included), by id and frame
func layout() -> String {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return "" }
    return list.compactMap { w -> String? in
        guard (w[kCGWindowLayer as String] as? Int) == 0, let id = w[kCGWindowNumber as String] as? Int,
              let b = w[kCGWindowBounds as String] as? NSDictionary,
              let r = CGRect(dictionaryRepresentation: b as CFDictionary) else { return nil }
        return "\(id):\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))"
    }.joined(separator: " ")
}

func fadeOut(_ g: Int) {
    guard g == generation else { return }
    if fade <= 0 { return strips.forEach { $0.alphaValue = 0 } }
    NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = fade
        strips.forEach { $0.animator().alphaValue = 0 }
    }
}

// fade once the layout has changed and then held still for `checks` checks 8ms apart; at most 300ms
func fadeWhenSettled(_ g: Int, before: String, started: Date = Date(), last: String = "", still: Int = 0) {
    guard g == generation else { return }
    let now = layout()
    let steady = now != before && now == last ? still + 1 : 0
    if steady >= checks || Date().timeIntervalSince(started) > 0.3 { return fadeOut(g) }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.008) {
        fadeWhenSettled(g, before: before, started: started, last: now, still: steady)
    }
}

func go(_ workspace: String) {
    generation += 1
    let g = generation, before = layout()
    strips.forEach { $0.alphaValue = 1 }
    CATransaction.flush()
    let p = Process()
    p.executableURL = URL(fileURLWithPath: aerospace)
    p.arguments = ["workspace", workspace]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    try? p.run()
    fadeWhenSettled(g, before: before)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
build()
NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                       object: nil, queue: .main) { _ in build() }
for workspace in ["1", "2"] {
    var token: Int32 = 0
    notify_register_dispatch("dev.whyyor.wsring.go." + workspace, &token, DispatchQueue.main) { _ in go(workspace) }
}
app.run()
