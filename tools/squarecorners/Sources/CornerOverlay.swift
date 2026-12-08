import AppKit

enum Corner: CaseIterable { case topLeft, topRight, bottomLeft, bottomRight }
enum Edge: CaseIterable { case top, bottom, left, right }

typealias Run = (color: NSColor, weight: CGFloat)

struct Paint {
    var corners: [Corner: NSColor]
    var edges: [Edge: [Run]]  // top/bottom left→right, left/right top→bottom

    static func solid(_ c: NSColor) -> Paint {
        let run: Run = (c, 1)
        return Paint(corners: Dictionary(uniqueKeysWithValues: Corner.allCases.map { ($0, c) }),
                     edges: Dictionary(uniqueKeysWithValues: Edge.allCases.map { ($0, [run]) }))
    }
}

final class CornerView: NSView {
    let corner: Corner
    var curveRadius: CGFloat = 10 { didSet { needsDisplay = true } }
    var color: NSColor = .clear { didSet { needsDisplay = true } }

    init(corner: Corner) {
        self.corner = corner
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let s = bounds.width
        // Arc center is the square's corner opposite to the window corner
        let c: CGPoint
        switch corner {
        case .topLeft: c = CGPoint(x: s, y: 0)
        case .topRight: c = CGPoint(x: 0, y: 0)
        case .bottomLeft: c = CGPoint(x: s, y: s)
        case .bottomRight: c = CGPoint(x: 0, y: s)
        }
        let r = curveRadius
        let path = NSBezierPath(rect: bounds)
        path.appendOval(in: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        path.windingRule = .evenOdd
        color.setFill()
        path.fill()
    }
}

// Covers WindowServer's 1pt outline with weighted colour runs matching the content beneath
final class EdgeView: NSView {
    let horizontal: Bool
    var runs: [Run] = [] { didSet { needsDisplay = true } }

    init(horizontal: Bool) {
        self.horizontal = horizontal
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let total = runs.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return }
        let length = horizontal ? bounds.width : bounds.height
        var pos: CGFloat = 0
        for run in runs where run.weight > 0 {
            let a = pos / total * length, b = (pos + run.weight) / total * length
            pos += run.weight
            let rect = horizontal ? NSRect(x: a, y: 0, width: b - a, height: bounds.height)
                                  : NSRect(x: 0, y: a, width: bounds.width, height: b - a)
            run.color.setFill()
            NSBezierPath(rect: backingAlignedRect(rect, options: .alignAllEdgesNearest)).fill()
        }
    }
}

final class OverlayWindow: NSWindow {
    init(view: NSView) {
        super.init(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        if Config.floatingFallback { level = .floating }
        contentView = view
    }
}

final class WindowOverlay {
    let windowID: CGWindowID
    let rule: AppRule
    private var cornerViews: [Corner: CornerView] = [:]
    private var edgeViews: [Edge: EdgeView] = [:]
    private var windows: [NSWindow] = []
    private var current: [Corner: RGB] = [:]
    private(set) var frame: CGRect = .null
    private(set) var cgFrame: CGRect = .null
    var report: BrowserReport? { didSet { repaint() } }
    private var lastZ = -1
    var lastSample = Date.distantPast
    var sampling = false

    init(windowID: CGWindowID, rule: AppRule) {
        self.windowID = windowID
        self.rule = rule
        for c in Corner.allCases {
            let v = CornerView(corner: c)
            v.curveRadius = rule.radius - rule.inset
            v.color = Config.debug ? .systemRed : .clear
            cornerViews[c] = v
            windows.append(OverlayWindow(view: v))
        }
        for e in Edge.allCases {
            let v = EdgeView(horizontal: e == .top || e == .bottom)
            if Config.debug { v.runs = [(.systemGreen, 1)] }
            edgeViews[e] = v
            windows.append(OverlayWindow(view: v))
        }
    }

    private var parked = false

    // Off-screen (AeroSpace-hidden) windows keep their overlay, so coming back is just a move
    func park() {
        guard !parked else { return }
        parked = true
        lastZ = -1  // forces reorder(), which orders the windows back in, on return
        windows.forEach { $0.orderOut(nil) }
    }

    func update(frame f: CGRect, cgFrame cg: CGRect, z: Int) {
        parked = false
        cgFrame = cg
        if f != frame {
            frame = f
            layout()
            repaint()
            lastSample = .distantPast
        }
        if z != lastZ {
            lastZ = z
            reorder()
            lastSample = .distantPast
        }
    }

    private func layout() {
        let r = rule.radius, t = Config.rimWidth
        for (c, v) in cornerViews {
            let origin: CGPoint
            switch c {
            case .topLeft: origin = CGPoint(x: frame.minX, y: frame.maxY - r)
            case .topRight: origin = CGPoint(x: frame.maxX - r, y: frame.maxY - r)
            case .bottomLeft: origin = CGPoint(x: frame.minX, y: frame.minY)
            case .bottomRight: origin = CGPoint(x: frame.maxX - r, y: frame.minY)
            }
            v.window?.setFrame(NSRect(origin: origin, size: CGSize(width: r, height: r)), display: true)
        }
        for (e, v) in edgeViews {
            let rect: NSRect
            switch e {
            case .top: rect = NSRect(x: frame.minX + r, y: frame.maxY - t, width: frame.width - 2 * r, height: t)
            case .bottom: rect = NSRect(x: frame.minX + r, y: frame.minY, width: frame.width - 2 * r, height: t)
            case .left: rect = NSRect(x: frame.minX, y: frame.minY + r, width: t, height: frame.height - 2 * r)
            case .right: rect = NSRect(x: frame.maxX - t, y: frame.minY + r, width: t, height: frame.height - 2 * r)
            }
            v.window?.setFrame(rect, display: true)
        }
    }

    var anchorNumber: Int { windows[0].windowNumber }

    func reorder() {
        for w in windows {
            if Config.floatingFallback { w.orderFrontRegardless() }
            else { w.order(.above, relativeTo: Int(windowID)) }
        }
    }

    func paint(_ p: Paint) {
        for (c, color) in p.corners { cornerViews[c]?.color = color }
        for (e, runs) in p.edges {
            edgeViews[e]?.runs = (e == .left || e == .right) ? Array(runs.reversed()) : runs  // view y runs bottom-up
        }
    }

    private func repaint() {
        guard !Config.debug, !frame.isNull else { return }
        switch rule.source {
        case .fixed(let c): paint(.solid(c))
        case .browser(let toolbar, let fallback): paint(browserPaint(toolbar: toolbar, fallback: fallback))
        case .capture: break
        }
    }

    // Maps the page's reported edge colours onto the window: toolbar above the viewport, page below
    private func browserPaint(toolbar: NSColor, fallback: NSColor) -> Paint {
        let w = frame.width, h = frame.height, r = rule.radius
        guard let rep = report, rep.view.count == 3 else {
            var p = Paint.solid(fallback)
            let run: Run = (toolbar, 1)
            p.corners[.topLeft] = toolbar
            p.corners[.topRight] = toolbar
            p.edges[.top] = [run]
            return p
        }
        let scale = NSScreen.screens.first { $0.frame.intersects(frame) }?.backingScaleFactor ?? 2
        let ptPerCSS = CGFloat(rep.view[2]) / scale
        let vw = CGFloat(rep.view[0]) * ptPerCSS, vh = CGFloat(rep.view[1]) * ptPerCSS
        let top = max(0, h - vh)

        // Clip evenly spaced samples covering [start, start+span) to the strip between the corner squares
        func runs(_ samples: [String], start: CGFloat, span: CGFloat, length: CGFloat) -> [Run] {
            let lo = r, hi = length - r, n = CGFloat(max(samples.count, 1))
            return samples.enumerated().map { (i, s) -> Run in
                let a = max(start + CGFloat(i) / n * span, lo)
                let b = min(start + CGFloat(i + 1) / n * span, hi)
                return (hexColor(s) ?? fallback, max(b - a, 0))
            }
        }
        func side(_ samples: [String]) -> [Run] {
            let head: Run = (toolbar, max(min(top, h - r) - r, 0))
            return [head] + runs(samples, start: top, span: vh, length: h)
        }
        func end(_ samples: [String], last: Bool) -> NSColor {
            (last ? samples.last : samples.first).flatMap(hexColor) ?? fallback
        }
        // Toolbar only if the viewport doesn't reach the window top (Helium can hide it)
        let pageTop = rep.top ?? []
        let fallbackRun: Run = (fallback, 1)
        let hasToolbar = top >= 1
        let toolbarRun: Run = (toolbar, 1)
        let pageTopRuns = runs(pageTop, start: 0, span: vw, length: w)
        let topEdge: [Run] = hasToolbar ? [toolbarRun] : (pageTopRuns.isEmpty ? [fallbackRun] : pageTopRuns)
        return Paint(
            corners: [.topLeft: hasToolbar ? toolbar : end(pageTop, last: false),
                      .topRight: hasToolbar ? toolbar : end(pageTop, last: true),
                      .bottomLeft: end(rep.bottom, last: false), .bottomRight: end(rep.bottom, last: true)],
            edges: [.top: topEdge, .bottom: runs(rep.bottom, start: 0, span: vw, length: w),
                    .left: side(rep.left), .right: side(rep.right)])
    }

    func apply(_ m: Measurement) {
        guard !Config.debug else { return }
        var p = Paint(corners: [:], edges: [:])
        var bias = RGB(0, 0, 0)
        for (c, s) in m.corners {
            let next = current[c].map { correct($0, target: s.fill, ours: s.ourFill) } ?? s.fill
            current[c] = next
            p.corners[c] = next.color
            bias += next - s.fill
        }
        // Edges reuse the corrections the corner feedback learned, so strips and wedges match
        if !m.corners.isEmpty { bias /= Double(m.corners.count) }
        let lo = RGB(repeating: 0), hi = RGB(repeating: 1)
        for (e, cols) in m.edges {
            p.edges[e] = cols.map { (color: ($0 + bias).clamped(lowerBound: lo, upperBound: hi).color, weight: 1) }
        }
        paint(p)
    }

    // Nudge our color so its captured value converges on the real neighbour's captured value
    private func correct(_ cur: RGB, target: RGB, ours: RGB) -> RGB {
        var out = cur
        for k in 0..<3 {
            let t: Double = target[k], o: Double = ours[k], c: Double = cur[k]
            guard abs(t - o) > 1.0 / 255 else { continue }
            let ideal: Double = o > 0.004 ? c * t / o : c + t - o
            let step: Double = (ideal - c) * Double(Config.feedbackGain)
            out[k] = min(max(c + step, 0), 1)
        }
        return out
    }

    func close() {
        windows.forEach { $0.orderOut(nil) }
    }
}
