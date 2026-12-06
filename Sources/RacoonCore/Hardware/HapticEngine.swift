import AppKit
import Foundation
import IOKit
import os

public final class HapticEngine: @unchecked Sendable {
    public enum FeedbackKind: Sendable {
        case tick
        case endStop
    }

    private typealias MTActuatorCreateFromDeviceIDFn = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias MTActuatorOpenFn = @convention(c) (CFTypeRef) -> Int32
    private typealias MTActuatorCloseFn = @convention(c) (CFTypeRef) -> Int32
    private typealias MTActuatorActuateFn = @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32

    private struct Functions {
        let createFromDeviceID: MTActuatorCreateFromDeviceIDFn
        let open: MTActuatorOpenFn
        let close: MTActuatorCloseFn
        let actuate: MTActuatorActuateFn
    }

    private let lock = OSAllocatedUnfairLock<Void>(initialState: ())
    private var frameworkHandle: UnsafeMutableRawPointer?
    private var functions: Functions?
    private var cachedDeviceID: UInt64 = 0
    private var cachedActuator: CFTypeRef?
    private var isOpen = false

    public init() {
        loadFunctions()
    }

    deinit {
        lock.withLock {
            if isOpen, let actuator = cachedActuator {
                _ = functions?.close(actuator)
            }
            cachedActuator = nil
            isOpen = false
        }
        if let frameworkHandle {
            dlclose(frameworkHandle)
        }
    }

    public func play(_ kind: FeedbackKind, deviceID: UInt64) {
        let actuationID: Int32 = switch kind {
        case .tick: 3
        case .endStop: 6
        }

        let acted: Bool = lock.withLock {
            guard let functions else { return false }
            let targetID = deviceID != 0 ? deviceID : resolveBuiltInTrackpadDeviceID()
            guard targetID != 0 else { return false }

            if cachedActuator == nil || cachedDeviceID != targetID {
                if isOpen, let previous = cachedActuator {
                    _ = functions.close(previous)
                }
                isOpen = false
                cachedActuator = nil
                cachedDeviceID = targetID
                guard let created = functions.createFromDeviceID(targetID) else {
                    return false
                }
                let actuator = created.takeRetainedValue()
                guard functions.open(actuator) == 0 else {
                    return false
                }
                cachedActuator = actuator
                isOpen = true
            }

            guard let actuator = cachedActuator else { return false }
            return functions.actuate(actuator, actuationID, 0, 0, 0) == 0
        }

        if !acted {
            let pattern: NSHapticFeedbackManager.FeedbackPattern = kind == .endStop ? .levelChange : .alignment
            DispatchQueue.main.async {
                NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
            }
        }
    }

    private func loadFunctions() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_LAZY) else { return }
        frameworkHandle = handle

        guard
            let createSym = dlsym(handle, "MTActuatorCreateFromDeviceID"),
            let openSym = dlsym(handle, "MTActuatorOpen"),
            let closeSym = dlsym(handle, "MTActuatorClose"),
            let actuateSym = dlsym(handle, "MTActuatorActuate")
        else {
            return
        }

        functions = Functions(
            createFromDeviceID: unsafeBitCast(createSym, to: MTActuatorCreateFromDeviceIDFn.self),
            open: unsafeBitCast(openSym, to: MTActuatorOpenFn.self),
            close: unsafeBitCast(closeSym, to: MTActuatorCloseFn.self),
            actuate: unsafeBitCast(actuateSym, to: MTActuatorActuateFn.self)
        )
    }

    private func resolveBuiltInTrackpadDeviceID() -> UInt64 {
        guard let matching = IOServiceMatching("AppleMultitouchDevice") else { return 0 }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return 0
        }
        defer { IOObjectRelease(iterator) }

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            if let prop = IORegistryEntryCreateCFProperty(service, "Multitouch ID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber {
                return prop.uint64Value
            }
        }
        return 0
    }
}
