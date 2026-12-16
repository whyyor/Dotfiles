import AppKit

enum ColorSource {
    case fixed(NSColor)                                // solid-background apps (terminals)
    case browser(toolbar: NSColor, fallback: NSColor)  // page edges reported by the Helium extension
    case capture                                       // ScreenCaptureKit sampling, needs Screen Recording
}

struct AppRule {
    let radius: CGFloat
    let inset: CGFloat
    let source: ColorSource
}

func rgb(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

enum Config {
    static let apps: [String: AppRule] = [
        // toolbar: the monokai-whyyor theme's frame and toolbar colour (helium/theme/manifest.json);
        // fallback covers chrome:// pages, PDFs, new tab
        "net.imput.helium": AppRule(radius: 12, inset: 2,
                                    source: .browser(toolbar: rgb(0x0B0E13), fallback: rgb(0x1F1F1F))),
        // Rex theme background (rex/monokai-whyyor), drawn in sRGB like Rex does
        "com.superlogical.rex": AppRule(radius: 12, inset: 2, source: .fixed(rgb(0x0B0E13))),
    ]
    static let tickInterval: TimeInterval = 0.05
    static let sampleInterval: TimeInterval = 1.0
    static let minWindowSize = CGSize(width: 200, height: 150)
    static let sampleInset: CGFloat = 4
    static let rimWidth: CGFloat = 1
    static let feedbackGain: CGFloat = 0.7
    static let edgeSegment: CGFloat = 8
    static let edgeDepth: CGFloat = 2.5
    static let browserNotification = Notification.Name("dev.whyyor.squarecorners.edges")
    static let debug = CommandLine.arguments.contains("--debug")
    // above every normal window: ordered just above their own window, a click in Helium raised it over them for a
    // frame or two (a corner flash) until the next tick re-stacked them. --stacked for the old behaviour
    static let floatingFallback = !CommandLine.arguments.contains("--stacked")

    static var usesCapture: Bool {
        apps.values.contains { if case .capture = $0.source { return true } else { return false } }
    }
}
