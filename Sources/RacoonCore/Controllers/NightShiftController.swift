import Foundation
import os

public final class NightShiftController: ContinuousControl, @unchecked Sendable {
    private typealias GetStrengthFn = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<Float>) -> Bool
    private typealias SetStrengthFn = @convention(c) (AnyObject, Selector, Float, Bool) -> Bool
    private typealias SetEnabledFn = @convention(c) (AnyObject, Selector, Bool) -> Bool

    private let lock = OSAllocatedUnfairLock<Void>(initialState: ())
    private var frameworkHandle: UnsafeMutableRawPointer?
    private var client: NSObject?

    private let selGetStrength = NSSelectorFromString("getStrength:")
    private let selSetStrength = NSSelectorFromString("setStrength:commit:")
    private let selSetEnabled = NSSelectorFromString("setEnabled:")

    public init() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        self.frameworkHandle = dlopen(path, RTLD_LAZY)
        if let clientClass = NSClassFromString("CBBlueLightClient") as? NSObject.Type {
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
            guard let client, client.responds(to: selGetStrength) else { return nil }
            var strength: Float = 0
            let imp = client.method(for: selGetStrength)
            let getter = unsafeBitCast(imp, to: GetStrengthFn.self)
            guard getter(client, selGetStrength, &strength) else { return nil }
            return min(max(strength, 0), 1)
        }
    }

    public func setLevel(_ level: Float) {
        lock.withLock {
            guard let client else { return }
            let clamped = min(max(level, 0), 1)
            if client.responds(to: selSetEnabled) {
                let imp = client.method(for: selSetEnabled)
                let setEnabled = unsafeBitCast(imp, to: SetEnabledFn.self)
                _ = setEnabled(client, selSetEnabled, clamped > 0.01)
            }
            if client.responds(to: selSetStrength) {
                let imp = client.method(for: selSetStrength)
                let setStrength = unsafeBitCast(imp, to: SetStrengthFn.self)
                _ = setStrength(client, selSetStrength, clamped, true)
            }
        }
    }
}
