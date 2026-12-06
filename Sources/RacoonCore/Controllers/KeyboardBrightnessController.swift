import Foundation
import os

public final class KeyboardBrightnessController: ContinuousControl, @unchecked Sendable {
    private typealias CopyIDsFn = @convention(c) (AnyObject, Selector) -> Unmanaged<NSArray>?
    private typealias GetBrightnessFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetBrightnessFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private let lock = OSAllocatedUnfairLock<Void>(initialState: ())
    private var frameworkHandle: UnsafeMutableRawPointer?
    private var client: NSObject?

    private let selCopyIDs = NSSelectorFromString("copyKeyboardBacklightIDs")
    private let selGetBrightness = NSSelectorFromString("brightnessForKeyboard:")
    private let selSetBrightness = NSSelectorFromString("setBrightness:forKeyboard:")

    public init() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        self.frameworkHandle = dlopen(path, RTLD_LAZY)
        if let clientClass = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type {
            self.client = clientClass.init()
        }
    }

    deinit {
        if let frameworkHandle {
            dlclose(frameworkHandle)
        }
    }

    public var currentLevel: Float? {
        lock.withLock {
            guard let client, client.responds(to: selGetBrightness) else { return nil }
            let kbID = resolveKeyboardID(client: client)
            let imp = client.method(for: selGetBrightness)
            let getter = unsafeBitCast(imp, to: GetBrightnessFn.self)
            let value = getter(client, selGetBrightness, kbID)
            guard value.isFinite else { return nil }
            return min(max(value, 0), 1)
        }
    }

    public func setLevel(_ level: Float) {
        lock.withLock {
            guard let client, client.responds(to: selSetBrightness) else { return }
            let kbID = resolveKeyboardID(client: client)
            let clamped = min(max(level, 0), 1)
            let imp = client.method(for: selSetBrightness)
            let setter = unsafeBitCast(imp, to: SetBrightnessFn.self)
            _ = setter(client, selSetBrightness, clamped, kbID)
        }
    }

    private func resolveKeyboardID(client: NSObject) -> UInt64 {
        if client.responds(to: selCopyIDs) {
            let imp = client.method(for: selCopyIDs)
            let copyIDs = unsafeBitCast(imp, to: CopyIDsFn.self)
            if let ids = copyIDs(client, selCopyIDs)?.takeRetainedValue() as? [NSNumber],
               let first = ids.first {
                return first.uint64Value
            }
        }
        return 1
    }
}
