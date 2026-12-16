// pick: a keyboard picker in monokai-whyyor (the Surfingkeys look).
//   printf 'a\nb\n' | pick [-p prompt]   list: chosen 0-based index on stdout; exit 0 picked, 1 cancelled,
//                                         3 ⌘N (new), 4 ⌘E (edit), 5 ⌘C (copy), 6 ⌘D (delete) the selected row;
//                                         4 to 6 print the row's index like a pick
//   pick -i [-p prompt] [-v default]       text prompt: typed text on stdout
//   pick -s [-p prompt]                    hidden prompt (passwords): typed text on stdout, may be empty;
//                                         ⌘R fills in a random 24-character password
// Keys: type to fuzzy-filter, ↑/↓ or ctrl+p/ctrl+n or ctrl+k/ctrl+j to move, enter picks, esc cancels.
// Built into ~/.local/bin/pick by nix/modules/home.nix (like fileclip).
import AppKit

let bg = NSColor(srgbRed: 0x0b / 255, green: 0x0e / 255, blue: 0x13 / 255, alpha: 1)
let rowBg = NSColor(srgbRed: 0x1c / 255, green: 0x1a / 255, blue: 0x22 / 255, alpha: 1)
let line = NSColor(srgbRed: 0x3a / 255, green: 0x35 / 255, blue: 0x40 / 255, alpha: 1)
let text = NSColor(srgbRed: 0xde / 255, green: 0xde / 255, blue: 0xde / 255, alpha: 1)
let muted = NSColor(srgbRed: 0x72 / 255, green: 0x69 / 255, blue: 0x6a / 255, alpha: 1)
let pink = NSColor(srgbRed: 0xfd / 255, green: 0x68 / 255, blue: 0x83 / 255, alpha: 1)
// the field that had focus in the app we opened over; given back on every exit (some pages, e.g. Apple's sign-in,
// re-render on losing key status and the caret ends up nowhere)
// only text fields: in copy mode the focus is a whole web page, and Chromium can stall on AX calls for it.
// 0.3s cap on every AX call, so a slow app never keeps the picker from drawing or exiting
var previousFocus: AXUIElement?
// the app we opened over: switching away hides the picker, coming back to it shows it again
let originPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
let myPID = ProcessInfo.processInfo.processIdentifier
// the picker itself becoming the active app (AeroSpace focusing it) is not leaving: it counts like the origin app
func isHome(_ pid: pid_t?) -> Bool { pid == originPID || pid == myPID }
if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.3)
    var value: CFTypeRef?, role: CFTypeRef?
    if AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &value) == .success,
       let v = value, CFGetTypeID(v) == AXUIElementGetTypeID() {
        let el = v as! AXUIElement
        AXUIElementSetMessagingTimeout(el, 0.3)
        if AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &role) == .success,
           let r = role as? String, ["AXTextField", "AXComboBox", "AXSecureTextField"].contains(r) {
            previousFocus = el
        }
    }
}
var currentPanel: NSPanel?
var finishing = false
func note(_ s: String) { FileHandle.standardError.write("pick: \(s)\n".data(using: .utf8)!) }
func finish(_ code: Int32, _ why: String = "") -> Never {
    if !why.isEmpty { note("closing (\(code)): \(why)") }
    // hiding the panel makes it resign key, which would call finish(1) and lose the real exit code
    finishing = true
    currentPanel?.orderOut(nil)
    if let f = previousFocus { AXUIElementSetAttributeValue(f, kAXFocusedAttribute as CFString, kCFBooleanTrue) }
    exit(code)
}

let mono = NSFont(name: "JetBrainsMono Nerd Font Mono", size: 14) ?? .monospacedSystemFont(ofSize: 14, weight: .regular)
let inputFont = NSFont(name: "JetBrainsMono Nerd Font Mono", size: 16) ?? .monospacedSystemFont(ofSize: 16, weight: .regular)

var prompt = "search", initial = "", inputMode = false, secret = false
var args = CommandLine.arguments.dropFirst().makeIterator()
while let a = args.next() {
    switch a {
    case "-p": prompt = args.next() ?? prompt
    case "-v": initial = args.next() ?? ""
    case "-i": inputMode = true
    case "-s": inputMode = true; secret = true
    default: break
    }
}
// prompts read nothing: stdin may be a terminal that never ends
let items = inputMode ? [] : (String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? "")
    .split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
if !inputMode && items.isEmpty { exit(1) }

// fuzzy: all query chars in order; earlier and tighter matches rank higher, ties keep input order
func score(_ item: String, _ query: String) -> Int? {
    if query.isEmpty { return 0 }
    let hay = Array(item.lowercased()), needle = Array(query.lowercased())
    var i = 0, first = -1, last = 0
    for (j, c) in hay.enumerated() where i < needle.count && c == needle[i] {
        if first < 0 { first = j }
        last = j; i += 1
    }
    guard i == needle.count else { return nil }
    let substring = item.lowercased().contains(query.lowercased()) ? 1000 : 0
    return substring - first * 2 - (last - first)
}

// random password from the system CSPRNG; no look-alikes (0/O, 1/l/I), rejection sampling keeps it unbiased
func randomPassword(_ length: Int = 24) -> String {
    let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%^&*-_=+?")
    var out = "", byte: UInt8 = 0
    let limit = UInt8(256 - 256 % chars.count)
    while out.count < length {
        guard SecRandomCopyBytes(kSecRandomDefault, 1, &byte) == errSecSuccess else { continue }
        if byte < limit { out.append(chars[Int(byte) % chars.count]) }
    }
    return out
}

let rowH: CGFloat = 32, maxRows = 9, width: CGFloat = 780, inputH: CGFloat = 52

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class List: NSView {
    var shown: [Int] = [], selected = 0
    override var isFlipped: Bool { true }
    override func draw(_ dirty: NSRect) {
        bg.setFill(); bounds.fill()
        for (row, idx) in shown.prefix(maxRows).enumerated() {
            let r = NSRect(x: 6, y: CGFloat(row) * rowH + 4, width: bounds.width - 12, height: rowH)
            if row == selected {
                rowBg.setFill(); r.fill()
                pink.setFill(); NSRect(x: r.minX, y: r.minY, width: 2, height: rowH).fill()
            }
            let attrs: [NSAttributedString.Key: Any] = [.font: mono, .foregroundColor: row == selected ? text : text.withAlphaComponent(0.8)]
            let s = NSAttributedString(string: items[idx], attributes: attrs)
            let y = r.minY + (rowH - s.size().height) / 2
            s.draw(with: NSRect(x: r.minX + 14, y: y, width: r.width - 24, height: s.size().height),
                   options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }
}

final class Controller: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    let panel: Panel, field: NSTextField = secret ? NSSecureTextField() : NSTextField()
    let list = List(), count = NSTextField(labelWithString: "")

    override init() {
        panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        currentPanel = panel
        // like Spotlight/Alfred: shown and typed into without activating, so a background launch (Karabiner)
        // still appears, and the app you came from keeps focus
        panel.level = .popUpMenu
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.backgroundColor = bg
        panel.hasShadow = true
        panel.delegate = self
        let content = NSView()
        content.wantsLayer = true
        content.layer?.backgroundColor = bg.cgColor
        content.layer?.borderColor = line.cgColor
        content.layer?.borderWidth = 1
        panel.contentView = content

        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = inputFont
        field.textColor = text
        field.placeholderAttributedString = NSAttributedString(string: prompt, attributes: [.font: inputFont, .foregroundColor: muted])
        field.delegate = self
        field.stringValue = initial
        count.font = mono
        count.textColor = muted
        count.alignment = .right
        let sep = NSBox()
        sep.boxType = .custom
        sep.borderColor = line
        sep.borderWidth = 1
        sep.fillColor = line
        let arrow = NSTextField(labelWithString: "›")
        arrow.font = inputFont
        arrow.textColor = pink
        for v in [arrow, field, count, sep, list] { content.addSubview(v) }
        layout(arrow: arrow, sep: sep)
        if inputMode {
            sep.isHidden = true; list.isHidden = true
            count.stringValue = initial.isEmpty ? "enter ok · esc cancel" : "\(prompt) · enter ok"
        } else { refilter() }
    }

    func layout(arrow: NSView, sep: NSView) {
        let rows = CGFloat(min(maxRows, max(1, items.count)))
        let h = inputMode ? inputH : inputH + 1 + rows * rowH + 8
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!
        let f = screen.visibleFrame
        panel.setFrame(NSRect(x: f.midX - width / 2, y: f.maxY - f.height * 0.25 - h, width: width, height: h), display: false)
        arrow.frame = NSRect(x: 18, y: h - inputH + 14, width: 16, height: 24)
        let side: CGFloat = inputMode ? 190 : 370
        field.frame = NSRect(x: 40, y: h - inputH + 14, width: width - 60 - side, height: 24)
        count.frame = NSRect(x: width - side - 18, y: h - inputH + 16, width: side, height: 20)
        sep.frame = NSRect(x: 0, y: h - inputH - 1, width: width, height: 1)
        list.frame = NSRect(x: 0, y: 0, width: width, height: h - inputH - 1)
    }

    func refilter() {
        let q = field.stringValue
        list.shown = items.indices.compactMap { i in score(items[i], q).map { (i, $0) } }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.map(\.0)
        list.selected = 0
        count.stringValue = "⌘C copy  ⌘N new  ⌘E edit  ⌘D del  \(list.shown.count)/\(items.count)"
        list.needsDisplay = true
    }

    func controlTextDidChange(_ obj: Notification) { if !inputMode { refilter() } }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        let visible = min(list.shown.count, maxRows)
        switch sel {
        case #selector(NSResponder.moveDown(_:)): move(1, visible)
        case #selector(NSResponder.moveUp(_:)): move(-1, visible)
        case #selector(NSResponder.insertNewline(_:)):
            if inputMode { print(field.stringValue); finish(0) }
            guard list.selected < list.shown.count else { return true }
            print(list.shown[list.selected]); finish(0)
        case #selector(NSResponder.cancelOperation(_:)): finish(1, "escape (\(NSApp.currentEvent.map { "key \($0.type == .keyDown ? Int($0.keyCode) : -1)" } ?? "no event"))")
        default: return false
        }
        return true
    }

    func move(_ d: Int, _ visible: Int) {
        guard visible > 0 else { return }
        list.selected = (list.selected + d + visible) % visible
        list.needsDisplay = true
    }

    // clicking elsewhere cancels, but only once the panel has had focus (opening can briefly report a resign)
    var hadKey = false, away = false, clickedAway = false, reclaims = 0
    func windowDidBecomeKey(_ n: Notification) { hadKey = true; clickedAway = false }
    // another app activating hides it until you come back (goAway, from the workspace observer). Focus lost with no
    // app switch: a real click elsewhere cancels, like Spotlight; anything else (Helium or a page taking focus back
    // right after the picker opened, which closed it within a second) gets focus taken back instead
    func windowDidResignKey(_ n: Notification) {
        note("resigned key; frontmost \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")")
        guard hadKey && !finishing else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            guard !finishing, !away, !panel.isKeyWindow else { return }
            guard isHome(NSWorkspace.shared.frontmostApplication?.processIdentifier) else { return goAway() }
            if clickedAway || reclaims >= 5 { finish(1, clickedAway ? "clicked elsewhere" : "focus taken 5 times") }
            reclaims += 1
            note("focus taken without a click, taking it back (\(reclaims))")
            panel.orderFrontRegardless()
            panel.makeKey()
            panel.makeFirstResponder(field)
            field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.count, length: 0)
        }
    }
    func goAway() {
        guard !finishing, !away else { return }
        away = true
        panel.orderOut(nil)
        let left = Date()
        // forgotten for 10 minutes: cancel quietly, without pulling focus back into that app
        DispatchQueue.main.asyncAfter(deadline: .now() + 600) { [self] in
            if away && Date().timeIntervalSince(left) >= 599 { previousFocus = nil; finish(1) }
        }
    }
    func comeBack() {
        guard away else { return }
        away = false
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(field)
        // caret at the end, not a select-all that the next key would replace
        field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.count, length: 0)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller()
// ctrl+n/p and ctrl+j/k move like the arrows
NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
    // ⌘N in a list: the caller makes something new (bw-fill.sh: save a login)
    if !inputMode && e.modifierFlags.contains(.command) {
        switch e.charactersIgnoringModifiers {
        case "n": finish(3)
        case "e", "c", "d":
            guard controller.list.selected < controller.list.shown.count else { return nil }
            print(controller.list.shown[controller.list.selected])
            finish(["e": 4, "c": 5, "d": 6][e.charactersIgnoringModifiers!]!)
        default: break
        }
    }
    // no Edit menu in a background panel, so ⌘V/⌘X/⌘C/⌘A/⌘Z never reach the field by themselves
    // (in a list, ⌘C was taken above: copy the password)
    if e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
       let editor = controller.field.currentEditor() as? NSTextView {
        switch e.charactersIgnoringModifiers {
        case "v":
            // a password copied from a terminal or a note often carries a trailing newline
            let text = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .newlines)
            editor.insertText(text, replacementRange: editor.selectedRange())
            if secret { controller.count.stringValue = "pasted \(text.count) · enter ok" }
            return nil
        case "x": editor.cut(nil); return nil
        case "c": editor.copy(nil); return nil
        case "a": editor.selectAll(nil); return nil
        case "z": editor.undoManager?.undo(); return nil
        default: break
        }
    }
    // ⌘R in a hidden prompt: a random password (masked, so the hint says it's there)
    if secret && e.modifierFlags.contains(.command) && e.charactersIgnoringModifiers == "r" {
        controller.field.stringValue = randomPassword()
        controller.count.stringValue = "random 24 · enter ok"
        // caret to the end instead of the blue select-all (secure fields ignore the pink selection colour)
        controller.field.currentEditor()?.selectedRange = NSRange(location: controller.field.stringValue.count, length: 0)
        return nil
    }
    guard !inputMode, e.modifierFlags.contains(.control) else { return e }
    let visible = min(controller.list.shown.count, maxRows)
    switch e.charactersIgnoringModifiers {
    case "n", "j": controller.move(1, visible); return nil
    case "p", "k": controller.move(-1, visible); return nil
    default: return e
    }
}
// a click in another app's window (global monitors see only those): the one way focus loss cancels
NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in
    controller.clickedAway = true
}
NSWorkspace.shared.notificationCenter.addObserver(
    forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
    let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    if isHome(app?.processIdentifier) { controller.comeBack() } else { controller.goAway() }
}
controller.panel.orderFrontRegardless()
controller.panel.makeKey()
controller.panel.makeFirstResponder(controller.field)
if let editor = controller.panel.fieldEditor(true, for: controller.field) as? NSTextView {
    editor.insertionPointColor = pink
    editor.selectedTextAttributes = [.backgroundColor: line, .foregroundColor: text]
}
controller.panel.makeFirstResponder(controller.field)
app.run()
