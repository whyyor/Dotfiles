import AppKit

// Payload from the Helium extension; colours are #rrggbb sampled evenly along each viewport edge
struct BrowserReport: Decodable {
    let win: [Double]   // screenX, screenY, outerWidth, outerHeight
    let view: [Double]  // innerWidth, innerHeight, devicePixelRatio
    let left: [String]
    let right: [String]
    let bottom: [String]
    let top: [String]?
}

func hexColor(_ s: String) -> NSColor? {
    guard s.count == 7, s.hasPrefix("#"), let v = Int(s.dropFirst(), radix: 16) else { return nil }
    return rgb(v)
}

enum NativeHost {
    // Chrome launches the host with the calling extension's origin as an argument
    static var isRequested: Bool {
        CommandLine.arguments.dropFirst().contains { $0.hasPrefix("chrome-extension://") }
    }

    // Native messaging framing: 4-byte native-endian length + UTF-8 JSON on stdin; stdout must stay silent
    static func run() -> Never {
        let input = FileHandle.standardInput
        let center = DistributedNotificationCenter.default()
        // a loop that never returns to a run loop never drains autoreleased reads: each ~36KB report stayed forever
        while true {
            autoreleasepool {
                let head = input.readData(ofLength: 4)
                guard head.count == 4 else { exit(0) }
                let len = Int(head.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
                let body = input.readData(ofLength: len)
                guard body.count == len, let json = String(data: body, encoding: .utf8) else { exit(0) }
                center.postNotificationName(Config.browserNotification, object: json, userInfo: nil,
                                            deliverImmediately: true)
            }
        }
    }
}
