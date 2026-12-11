import AppKit

if NativeHost.isRequested { NativeHost.run() }  // launched by Helium: relay only, no UI

final class Controller {
    private var overlays: [CGWindowID: WindowOverlay] = [:]
    private var bundleIDs: [pid_t: String] = [:]
    private var lastReport: BrowserReport?
    private var watched = Set<CGWindowID>()
    private var tickQueued = false
    private let myPID = ProcessInfo.processInfo.processIdentifier

    // Coalesces bursts of WindowServer events (a workspace switch moves many windows) into one tick
    private func scheduleTick() {
        guard !tickQueued else { return }
        tickQueued = true
        DispatchQueue.main.async { [weak self] in
            self?.tickQueued = false
            self?.tick()
        }
    }

    func start() {
        SkyLight.start { [weak self] in DispatchQueue.main.async { self?.scheduleTick() } }
        if Config.usesCapture && !Config.debug && !CGPreflightScreenCaptureAccess() {
            print("squarecorners: grant Screen Recording permission, then restart")
            CGRequestScreenCaptureAccess()
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Config.browserNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let json = note.object as? String, let data = json.data(using: .utf8),
                  let rep = try? JSONDecoder().decode(BrowserReport.self, from: data) else { return }
            self?.lastReport = rep
            self?.route(rep)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self?.bundleIDs[app.processIdentifier] = nil
            }
        }
        Timer.scheduledTimer(withTimeInterval: Config.tickInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    // Reports carry the browser window's screen rect; attach to the closest tracked browser window
    private func route(_ rep: BrowserReport) {
        guard rep.win.count == 4 else { return }
        let target = CGRect(x: rep.win[0], y: rep.win[1], width: rep.win[2], height: rep.win[3])
        let browsers = overlays.values.filter { if case .browser = $0.rule.source { return true } else { return false } }
        browsers.min { distance($0.cgFrame, target) < distance($1.cgFrame, target) }?.report = rep
    }

    private func distance(_ a: CGRect, _ b: CGRect) -> CGFloat {
        abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.width - b.width) + abs(a.height - b.height)
    }

    private func rule(for pid: pid_t) -> AppRule? {
        if bundleIDs[pid] == nil {
            bundleIDs[pid] = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        }
        return Config.apps[bundleIDs[pid]!]
    }

    private func tick() {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]],
              let mainH = NSScreen.screens.first?.frame.height else { return }

        // Popups (Helium's address-bar dropdown, menus, bubbles) are their own windows inside a bigger window of the
        // same app; decorating them drew a ghost frame around their transparent shadow margin
        var appRects: [pid_t: [CGRect]] = [:]
        for info in list where (info[kCGWindowLayer as String] as? Int) == 0 {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b as CFDictionary) else { continue }
            appRects[pid, default: []].append(r)
        }
        func isPopup(_ pid: pid_t, _ r: CGRect) -> Bool {
            (appRects[pid] ?? []).contains { o in
                let i = o.intersection(r)
                return o.width * o.height > r.width * r.height * 1.5 && !i.isNull && i.width * i.height >= r.width * r.height * 0.8
            }
        }

        var seen = Set<CGWindowID>(), targets = Set<CGWindowID>()
        var claimed = Set<String>()
        var z = 0
        // Where our overlay windows sit in the front-to-back list
        var ownIndex: [Int: Int] = [:]
        for (i, info) in list.enumerated() where (info[kCGWindowOwnerPID as String] as? pid_t) == myPID {
            if let n = info[kCGWindowNumber as String] as? Int { ownIndex[n] = i }
        }
        SkyLight.batched {
            for (idx, info) in list.enumerated() {
                guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != myPID else { continue }
                z += 1
                guard (info[kCGWindowLayer as String] as? Int) == 0,
                      (info[kCGWindowAlpha as String] as? Double ?? 0) > 0,
                      let rule = rule(for: pid),
                      let id = info[kCGWindowNumber as String] as? CGWindowID,
                      let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                      let cg = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                      cg.width >= Config.minWindowSize.width, cg.height >= Config.minWindowSize.height,
                      !isPopup(pid, cg),
                      // Skip windows hidden behind a same-app window with identical frame
                      claimed.insert("\(pid):\(cg)").inserted else { continue }
                targets.insert(id)
                guard isMostlyOnScreen(cg, mainH: mainH), !isFullscreen(cg, mainH: mainH),
                      !SkyLight.isOnFullscreenSpace(id) else {
                    // Pre-build overlays for windows on other workspaces so the first switch is instant too
                    let o = overlays[id] ?? WindowOverlay(windowID: id, rule: rule)
                    overlays[id] = o
                    o.park()
                    seen.insert(id)
                    continue
                }

                let ns = CGRect(x: cg.minX, y: mainH - cg.maxY, width: cg.width, height: cg.height)
                let overlay = overlays[id] ?? WindowOverlay(windowID: id, rule: rule)
                overlays[id] = overlay
                overlay.update(frame: ns, cgFrame: cg, z: z)
                // App activation (`open -a`) lifts the window above its overlays without changing order among other apps
                if let oi = ownIndex[overlay.anchorNumber], oi > idx { overlay.reorder() }
                seen.insert(id)
                // Browser window shown before any report reached it (e.g. pre-built while off-screen)
                if case .browser = rule.source, overlay.report == nil, let rep = lastReport { route(rep) }
                if case .capture = rule.source { maybeSample(overlay) }
            }
        }

        for id in Array(overlays.keys) where !seen.contains(id) {
            overlays[id]?.close()
            overlays[id] = nil
        }
        if targets != watched {
            watched = targets
            SkyLight.watch(Array(targets))
        }
    }

    private func maybeSample(_ o: WindowOverlay) {
        guard !Config.debug, !o.sampling,
              Date().timeIntervalSince(o.lastSample) >= Config.sampleInterval else { return }
        o.sampling = true
        Task { @MainActor in
            let m = await Sampler.sample(windowID: o.windowID, rule: o.rule)
            o.sampling = false
            o.lastSample = Date()
            if let m { o.apply(m) }
        }
    }

    private func screenRectsCG(mainH: CGFloat) -> [CGRect] {
        NSScreen.screens.map { CGRect(x: $0.frame.minX, y: mainH - $0.frame.maxY,
                                      width: $0.frame.width, height: $0.frame.height) }
    }

    private func isMostlyOnScreen(_ r: CGRect, mainH: CGFloat) -> Bool {
        let visible = screenRectsCG(mainH: mainH).reduce(CGFloat(0)) {
            let i = $1.intersection(r)
            return $0 + (i.isNull ? 0 : i.width * i.height)
        }
        return visible >= r.width * r.height * 0.5
    }

    private func isFullscreen(_ r: CGRect, mainH: CGFloat) -> Bool {
        screenRectsCG(mainH: mainH).contains { $0 == r }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller()
controller.start()
app.run()
