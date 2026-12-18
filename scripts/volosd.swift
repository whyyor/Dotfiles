// volosd: native macOS volume HUD (OSDUIHelper) at a given level; used by scripts/ddc
//   volosd <0-100> [muted]
import Foundation
import CoreGraphics

@objc protocol OSDManagerP {
  func showImage(_ image: Int64, onDisplayID: CGDirectDisplayID, priority: UInt32, msecUntilFade: UInt32,
                 filledChiclets: UInt32, totalChiclets: UInt32, locked: Bool)
}

let args = CommandLine.arguments
guard args.count > 1, let level = UInt32(args[1]),
      Bundle(path: "/System/Library/PrivateFrameworks/OSD.framework")?.load() == true,
      let cls = NSClassFromString("OSDManager"),
      let mgr = (cls as AnyObject).perform(NSSelectorFromString("sharedManager"))?.takeUnretainedValue()
else { exit(1) }

let muted = args.count > 2 && args[2] == "muted"
let osd = unsafeBitCast(mgr, to: OSDManagerP.self)
osd.showImage(muted ? 4 : 3, onDisplayID: CGMainDisplayID(), priority: 0x1F4, msecUntilFade: 1000,  // 3 speaker, 4 muted
              filledChiclets: muted ? 0 : min(level, 100), totalChiclets: 100, locked: false)
RunLoop.current.run(until: Date().addingTimeInterval(0.05))  // let the XPC message flush before exit
