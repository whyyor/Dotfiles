import Foundation
import CoreGraphics

// Private SkyLight window-server events, the same mechanism JankyBorders uses; works with SIP on
enum SkyLight {
    static let move: UInt32 = 806, resize: UInt32 = 807, reorder: UInt32 = 808, close: UInt32 = 804
    static let unhide: UInt32 = 815, hide: UInt32 = 816
    static let create: UInt32 = 1325, destroy: UInt32 = 1326, spaceChange: UInt32 = 1401, frontApp: UInt32 = 1508

    typealias NotifyProc = @convention(c) (UInt32, UnsafeMutableRawPointer?, Int, UnsafeMutableRawPointer?) -> Void
    private typealias MainConnFn = @convention(c) () -> Int32
    private typealias RegisterFn = @convention(c) (NotifyProc, UInt32, UnsafeMutableRawPointer?) -> Int32
    private typealias RequestFn = @convention(c) (Int32, UnsafePointer<UInt32>?, Int32) -> Int32
    private typealias UpdateFn = @convention(c) (Int32) -> Int32

    private static let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static func sym<T>(_ name: String, _: T.Type) -> T? {
        guard let lib, let p = dlsym(lib, name) else { return nil }
        return unsafeBitCast(p, to: T.self)
    }
    private static let mainConn = sym("SLSMainConnectionID", MainConnFn.self)
    private static let register = sym("SLSRegisterNotifyProc", RegisterFn.self)
    private static let request = sym("SLSRequestNotificationsForWindows", RequestFn.self)
    private static let disableUpdate = sym("SLSDisableUpdate", UpdateFn.self)
    private static let reenableUpdate = sym("SLSReenableUpdate", UpdateFn.self)
    private static var cid: Int32 { mainConn?() ?? 0 }

    private typealias SpacesForWindowsFn = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias SpaceTypeFn = @convention(c) (Int32, UInt64) -> Int32
    private static let spacesForWindows = sym("SLSCopySpacesForWindows", SpacesForWindowsFn.self)
    private static let spaceType = sym("SLSSpaceGetType", SpaceTypeFn.self)

    // Native fullscreen windows sit on their own space (type 4); they're already square
    static func isOnFullscreenSpace(_ id: CGWindowID) -> Bool {
        guard let spacesForWindows, let spaceType,
              let spaces = spacesForWindows(cid, 0x7, [id] as CFArray)?.takeRetainedValue() as? [NSNumber]
        else { return false }
        return spaces.contains { spaceType(cid, $0.uint64Value) == 4 }
    }

    static var onEvent: (() -> Void)?

    static func start(_ handler: @escaping () -> Void) {
        onEvent = handler
        let proc: NotifyProc = { _, _, _, _ in SkyLight.onEvent?() }
        for e in [move, resize, reorder, close, unhide, hide, create, destroy, spaceChange, frontApp] {
            _ = register?(proc, e, nil)
        }
    }

    // Per-window events (move/resize/hide…) only arrive for windows we subscribe to
    static func watch(_ ids: [CGWindowID]) {
        ids.withUnsafeBufferPointer { _ = request?(cid, $0.baseAddress, Int32($0.count)) }
    }

    // Lands all overlay moves in the same WindowServer frame
    static func batched(_ body: () -> Void) {
        _ = disableUpdate?(cid)
        body()
        _ = reenableUpdate?(cid)
    }
}
