import CoreGraphics
import Foundation

public final class DisplayBrightnessController: ContinuousControl, @unchecked Sendable {
    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private let frameworkHandle: UnsafeMutableRawPointer?
    private let getBrightness: GetBrightnessFn?
    private let setBrightness: SetBrightnessFn?

    public init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        let handle = dlopen(path, RTLD_LAZY)
        self.frameworkHandle = handle
        if let handle {
            self.getBrightness = dlsym(handle, "DisplayServicesGetBrightness").map {
                unsafeBitCast($0, to: GetBrightnessFn.self)
            }
            self.setBrightness = dlsym(handle, "DisplayServicesSetBrightness").map {
                unsafeBitCast($0, to: SetBrightnessFn.self)
            }
        } else {
            self.getBrightness = nil
            self.setBrightness = nil
        }
    }

    deinit {
        if let frameworkHandle {
            dlclose(frameworkHandle)
        }
    }

    public var currentLevel: Float? {
        guard let getBrightness else { return nil }
        var level: Float = 0
        guard getBrightness(CGMainDisplayID(), &level) == 0 else { return nil }
        return min(max(level, 0), 1)
    }

    public func setLevel(_ level: Float) {
        guard let setBrightness else { return }
        _ = setBrightness(CGMainDisplayID(), min(max(level, 0), 1))
    }
}
