import AppKit

/// A separate WindowServer space stays outside the desktop's slide transform.
/// This optional, private API is isolated here. Keep the ordinary all-Spaces
/// panel if any entry point is unavailable or attachment cannot be verified.
@MainActor final class IslandOverlaySpace {
    private typealias Connection = Int32
    private typealias Space = UInt64
    private typealias Destroy = @convention(c) (Connection, Space) -> Void
    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    private static func symbol<T>(_ name: String, as: T.Type) -> T? {
        guard let library, let address = dlsym(library, name) else { return nil }
        return unsafeBitCast(address, to: T.self)
    }

    private let connection: Connection
    private let space: Space
    private let destroy: Destroy

    init?(panel: NSPanel) {
        guard panel.windowNumber > 0,
              let main = Self.symbol("SLSMainConnectionID", as: (@convention(c) () -> Connection).self),
              let create = Self.symbol("SLSSpaceCreate", as: (@convention(c) (Connection, Int32, CFDictionary?) -> Space).self),
              let setLevel = Self.symbol("SLSSpaceSetAbsoluteLevel", as: (@convention(c) (Connection, Space, Int32) -> Int32).self),
              let show = Self.symbol("SLSShowSpaces", as: (@convention(c) (Connection, CFArray) -> Void).self),
              let move = Self.symbol("SLSSpaceAddWindowsAndRemoveFromSpaces", as: (@convention(c) (Connection, Space, CFArray, UInt32) -> Void).self),
              let copy = Self.symbol("SLSCopySpacesForWindows", as: (@convention(c) (Connection, UInt32, CFArray) -> Unmanaged<CFArray>?).self),
              let destroy = Self.symbol("SLSSpaceDestroy", as: Destroy.self) else { return nil }

        let cid = main()
        guard cid != 0 else { return nil }
        let id = create(cid, 1, nil) // application-owned overlay
        guard id != 0 else { return nil }
        guard setLevel(cid, id, Int32(panel.level.rawValue)) == 0 else {
            destroy(cid, id)
            return nil
        }
        let windows = [NSNumber(value: panel.windowNumber)] as CFArray
        show(cid, [NSNumber(value: id)] as CFArray)
        move(cid, id, windows, 0x7)
        // Include application-owned spaces (bit 3) in the membership check.
        let membership = copy(cid, 0xf, windows)?.takeRetainedValue() as? [NSNumber]
        guard membership?.contains(NSNumber(value: id)) == true else {
            panel.orderOut(nil)
            destroy(cid, id)
            panel.orderFrontRegardless()
            return nil
        }
        self.connection = cid
        self.space = id
        self.destroy = destroy
    }

    deinit { destroy(connection, space) }
}
