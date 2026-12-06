import CMultitouchShim
import Foundation
import os

public final class MultitouchBridge: @unchecked Sendable {
    public typealias FrameHandler = @Sendable (_ deviceID: UInt64, _ samples: [TouchSample]) -> Void

    private typealias MTDeviceCreateDefaultFn = @convention(c) () -> UnsafeMutableRawPointer?
    private typealias MTDeviceGetDeviceIDFn = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias MTContactFrameCallbackFn = @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<MTTouch>?, Int32, Double, Int32) -> Int32
    private typealias MTRegisterContactFrameCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactFrameCallbackFn) -> Void
    private typealias MTUnregisterContactFrameCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactFrameCallbackFn) -> Void
    private typealias MTDeviceStartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
    private typealias MTDeviceStopFn = @convention(c) (UnsafeMutableRawPointer) -> Int32

    private static let sharedHandler = OSAllocatedUnfairLock<FrameHandler?>(initialState: nil)
    private static let sharedDeviceID = OSAllocatedUnfairLock<UInt64>(initialState: 0)

    private var frameworkHandle: UnsafeMutableRawPointer?
    private var device: UnsafeMutableRawPointer?
    private var isRunning = false

    private var fnRegisterCallback: MTRegisterContactFrameCallbackFn?
    private var fnUnregisterCallback: MTUnregisterContactFrameCallbackFn?
    private var fnStart: MTDeviceStartFn?
    private var fnStop: MTDeviceStopFn?

    public init() {}

    deinit {
        stop()
        if let frameworkHandle {
            dlclose(frameworkHandle)
        }
    }

    public var currentDeviceID: UInt64 {
        Self.sharedDeviceID.withLock { $0 }
    }

    @discardableResult
    public func start(handler: @escaping FrameHandler) -> Bool {
        if isRunning { return true }

        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = frameworkHandle ?? dlopen(path, RTLD_NOW) else {
            return false
        }
        frameworkHandle = handle

        guard
            let createSym = dlsym(handle, "MTDeviceCreateDefault"),
            let registerSym = dlsym(handle, "MTRegisterContactFrameCallback"),
            let startSym = dlsym(handle, "MTDeviceStart"),
            let stopSym = dlsym(handle, "MTDeviceStop")
        else {
            return false
        }

        let fnCreate = unsafeBitCast(createSym, to: MTDeviceCreateDefaultFn.self)
        let fnRegister = unsafeBitCast(registerSym, to: MTRegisterContactFrameCallbackFn.self)
        let fnStart = unsafeBitCast(startSym, to: MTDeviceStartFn.self)
        let fnStop = unsafeBitCast(stopSym, to: MTDeviceStopFn.self)
        let fnUnregister = dlsym(handle, "MTUnregisterContactFrameCallback").map {
            unsafeBitCast($0, to: MTUnregisterContactFrameCallbackFn.self)
        }

        guard let mtDevice = fnCreate() else {
            return false
        }

        var deviceID: UInt64 = 0
        if let getIDSym = dlsym(handle, "MTDeviceGetDeviceID") {
            let fnGetID = unsafeBitCast(getIDSym, to: MTDeviceGetDeviceIDFn.self)
            _ = fnGetID(mtDevice, &deviceID)
        }

        let resolvedDeviceID = deviceID
        Self.sharedDeviceID.withLock { $0 = resolvedDeviceID }
        Self.sharedHandler.withLock { $0 = handler }

        self.device = mtDevice
        self.fnRegisterCallback = fnRegister
        self.fnUnregisterCallback = fnUnregister
        self.fnStart = fnStart
        self.fnStop = fnStop

        fnRegister(mtDevice, Self.contactFrameTrampoline)
        let status = fnStart(mtDevice, 0)
        guard status == 0 else {
            Self.sharedHandler.withLock { $0 = nil }
            return false
        }

        isRunning = true
        return true
    }

    public func stop() {
        guard isRunning, let device else { return }
        fnUnregisterCallback?(device, Self.contactFrameTrampoline)
        _ = fnStop?(device)
        Self.sharedHandler.withLock { $0 = nil }
        self.device = nil
        isRunning = false
    }

    private static let contactFrameTrampoline: MTContactFrameCallbackFn = { _, touchesPtr, count, timestamp, _ in
        let handler = sharedHandler.withLock { $0 }
        guard let handler else { return 0 }

        var samples: [TouchSample] = []
        if count > 0, let touchesPtr {
            let buffer = UnsafeBufferPointer(start: touchesPtr, count: Int(count))
            samples.reserveCapacity(buffer.count)
            for raw in buffer {
                let phase = TouchPhase(rawValue: raw.state) ?? .notTouching
                samples.append(
                    TouchSample(
                        id: raw.fingerID,
                        x: raw.normalizedVector.position.x,
                        y: raw.normalizedVector.position.y,
                        phase: phase,
                        majorAxis: raw.majorAxis,
                        minorAxis: raw.minorAxis,
                        zTotal: raw.zTotal,
                        timestamp: timestamp
                    )
                )
            }
        }

        let devID = sharedDeviceID.withLock { $0 }
        handler(devID, samples)
        return 0
    }
}
