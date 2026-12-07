import AudioToolbox
import CoreAudio
import Foundation

public final class AudioVolumeController: ContinuousControl, @unchecked Sendable {
    public init() {}

    public var currentLevel: Float? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }

        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)

        var virtualMainAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        if AudioObjectHasProperty(deviceID, &virtualMainAddress),
           AudioObjectGetPropertyData(deviceID, &virtualMainAddress, 0, nil, &size, &volume) == noErr {
            return min(max(volume, 0), 1)
        }

        for element: UInt32 in [0, 1, 2] {
            var scalarAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &scalarAddress),
               AudioObjectGetPropertyData(deviceID, &scalarAddress, 0, nil, &size, &volume) == noErr {
                return min(max(volume, 0), 1)
            }
        }

        return nil
    }

    public func setLevel(_ level: Float) {
        guard let deviceID = defaultOutputDeviceID() else { return }
        var clamped = Float32(min(max(level, 0), 1))
        let size = UInt32(MemoryLayout<Float32>.size)

        var virtualMainAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        if AudioObjectHasProperty(deviceID, &virtualMainAddress) {
            var settable: DarwinBoolean = false
            AudioObjectIsPropertySettable(deviceID, &virtualMainAddress, &settable)
            if settable.boolValue {
                _ = AudioObjectSetPropertyData(deviceID, &virtualMainAddress, 0, nil, size, &clamped)
            }
        } else {
            for element: UInt32 in [0, 1, 2] {
                var scalarAddress = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: element
                )
                if AudioObjectHasProperty(deviceID, &scalarAddress) {
                    var settable: DarwinBoolean = false
                    AudioObjectIsPropertySettable(deviceID, &scalarAddress, &settable)
                    if settable.boolValue {
                        _ = AudioObjectSetPropertyData(deviceID, &scalarAddress, 0, nil, size, &clamped)
                    }
                }
            }
        }

        updateMuteIfSupported(deviceID: deviceID, muted: clamped <= 0.001)
    }

    @discardableResult
    public func toggleMute() -> Bool? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }
        var muteAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &muteAddress) else { return nil }

        var currentMute: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &muteAddress, 0, nil, &size, &currentMute) == noErr else {
            return nil
        }

        var settable: DarwinBoolean = false
        AudioObjectIsPropertySettable(deviceID, &muteAddress, &settable)
        guard settable.boolValue else { return nil }

        let nextMuted = (currentMute == 0)
        var nextValue: UInt32 = nextMuted ? 1 : 0
        guard AudioObjectSetPropertyData(deviceID, &muteAddress, 0, nil, size, &nextValue) == noErr else {
            return nil
        }
        return nextMuted
    }

    private func updateMuteIfSupported(deviceID: AudioDeviceID, muted: Bool) {
        var muteAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &muteAddress) else { return }
        var settable: DarwinBoolean = false
        AudioObjectIsPropertySettable(deviceID, &muteAddress, &settable)
        guard settable.boolValue else { return }

        var muteValue: UInt32 = muted ? 1 : 0
        _ = AudioObjectSetPropertyData(
            deviceID,
            &muteAddress,
            0,
            nil,
            UInt32(MemoryLayout<UInt32>.size),
            &muteValue
        )
    }

    private func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != 0 else { return nil }
        return deviceID
    }
}
