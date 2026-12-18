// volosd: native macOS volume HUD (OSDUIHelper) at a given level; used by scripts/ddc
//   volosd <0-100> [muted]
//   volosd key up|down|mute   press the real volume key: macOS handles it natively (headphones, MacBook speakers).
//                             Karabiner only intercepts the physical keyboard, so this doesn't loop back into scripts/ddc
import AppKit
import CoreGraphics

@objc protocol OSDManagerP {
  func showImage(_ image: Int64, onDisplayID: CGDirectDisplayID, priority: UInt32, msecUntilFade: UInt32,
                 filledChiclets: UInt32, totalChiclets: UInt32, locked: Bool)
}

let args = CommandLine.arguments

if args.count > 2, args[1] == "key" {
  // NX_KEYTYPE_SOUND_UP 0, SOUND_DOWN 1, MUTE 7, sent as a system-defined (media key) event, down then up
  guard let code = ["up": 0, "down": 1, "mute": 7][args[2]] else { exit(1) }
  for down in [true, false] {
    let state = down ? 0xA : 0xB
    let ev = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0,
                                windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | (state << 8), data2: -1)
    ev?.cgEvent?.post(tap: .cghidEventTap)
    usleep(30_000)   // without a gap between down and up macOS ignored the press
  }
  exit(0)
}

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
