import AppKit
import ScreenCaptureKit

typealias RGB = SIMD3<Double>

extension SIMD3 where Scalar == Double {
    var color: NSColor { NSColor(srgbRed: CGFloat(x), green: CGFloat(y), blue: CGFloat(z), alpha: 1) }
}

// All values in capture space; only ratios between them matter
struct Measurement {
    let corners: [Corner: (fill: RGB, ourFill: RGB)]
    let edges: [Edge: [RGB]]  // top/bottom left→right, left/right top→bottom
}

enum Sampler {
    static func sample(windowID: CGWindowID, rule: AppRule) async -> Measurement? {
        guard CGPreflightScreenCaptureAccess() else { return nil }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            guard let win = content.windows.first(where: { $0.windowID == windowID }),
                  let display = content.displays.first(where: {
                      $0.frame.contains(CGPoint(x: win.frame.midX, y: win.frame.midY))
                  }) else { return nil }

            // Full composite including our overlays, so we can measure our own output
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let cfg = SCStreamConfiguration()
            cfg.sourceRect = win.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
            cfg.width = max(1, Int(win.frame.width))
            cfg.height = max(1, Int(win.frame.height))
            cfg.showsCursor = false

            let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            return measure(img, size: win.frame.size, rule: rule)
        } catch {
            return nil
        }
    }

    private static func measure(_ img: CGImage, size: CGSize, rule: AppRule) -> Measurement {
        let w = size.width, h = size.height, r = rule.radius, i = Config.sampleInset
        let d: CGFloat = 2.5, k = Config.edgeDepth
        let sx = CGFloat(img.width) / w, sy = CGFloat(img.height) / h

        // Points defined for the top-left corner, mirrored for the others
        func at(_ c: Corner, _ pts: [CGPoint]) -> RGB? {
            let left = c == .topLeft || c == .bottomLeft, top = c == .topLeft || c == .topRight
            let mapped = pts.map { CGPoint(x: left ? $0.x : w - $0.x, y: top ? $0.y : h - $0.y) }
            return average(img, mapped, sx, sy)
        }

        var corners: [Corner: (fill: RGB, ourFill: RGB)] = [:]
        for c in Corner.allCases {
            guard let fill = at(c, [CGPoint(x: r + i, y: i), CGPoint(x: i, y: r + i)]),
                  let ourFill = at(c, [CGPoint(x: d, y: d)]) else { continue }
            corners[c] = (fill, ourFill)
        }

        // One sample per ~8pt segment, just inside the outline
        var edges: [Edge: [RGB]] = [:]
        for e in Edge.allCases {
            let horizontal = e == .top || e == .bottom
            let len = (horizontal ? w : h) - 2 * r
            let n = max(1, Int(len / Config.edgeSegment))
            edges[e] = (0..<n).compactMap { j in
                let t = r + (CGFloat(j) + 0.5) * len / CGFloat(n)
                let p: CGPoint
                switch e {
                case .top: p = CGPoint(x: t, y: k)
                case .bottom: p = CGPoint(x: t, y: h - k)
                case .left: p = CGPoint(x: k, y: t)
                case .right: p = CGPoint(x: w - k, y: t)
                }
                return average(img, [p], sx, sy)
            }
        }
        return Measurement(corners: corners, edges: edges)
    }

    private static func average(_ img: CGImage, _ pts: [CGPoint], _ sx: CGFloat, _ sy: CGFloat) -> RGB? {
        let px = pts.compactMap { pixel(img, x: $0.x * sx, y: $0.y * sy) }
        guard !px.isEmpty else { return nil }
        return px.reduce(RGB(0, 0, 0), +) / Double(px.count)
    }

    private static func pixel(_ img: CGImage, x: CGFloat, y: CGFloat) -> RGB? {
        let px = min(max(Int(x), 0), img.width - 1)
        let py = min(max(Int(y), 0), img.height - 1)
        guard let crop = img.cropping(to: CGRect(x: px, y: py, width: 1, height: 1)),
              let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var buf = [UInt8](repeating: 0, count: 4)
        let ok = buf.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx = CGContext(data: ptr.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                      bytesPerRow: 4, space: cs,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard ok else { return nil }
        return RGB(Double(buf[0]), Double(buf[1]), Double(buf[2])) / 255
    }
}
