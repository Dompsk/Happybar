import AudioToolbox
import CoreAudio
import Foundation

@MainActor
final class SystemVolumeController: ObservableObject {
    static let shared = SystemVolumeController()

    @Published var volume: Double = 0.5
    @Published var isMuted: Bool = false

    private init() {
        refresh()
    }

    func refresh() {
        guard let deviceID = defaultOutputDeviceID() else { return }
        if let vol = readVolume(deviceID: deviceID) {
            volume = vol
        }
        if let muted = readMute(deviceID: deviceID) {
            isMuted = muted
        }
    }

    func setVolume(_ value: Double) {
        let clamped = min(1.0, max(0.0, value))
        volume = clamped
        guard let deviceID = defaultOutputDeviceID() else { return }

        var floatVol = Float32(clamped)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        let size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectHasProperty(deviceID, &address),
              AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &floatVol) == noErr else { return }
        if clamped > 0.01 && isMuted {
            setMute(false, deviceID: deviceID)
        }
        OSDManager.shared.show(.volume(level: volume, isMuted: isMuted))
    }

    func toggleMute() {
        guard let deviceID = defaultOutputDeviceID() else { return }
        let wasMuted = isMuted
        setMute(!isMuted, deviceID: deviceID)
        if wasMuted != isMuted { OSDManager.shared.show(.volume(level: volume, isMuted: isMuted)) }
    }

    // MARK: - CoreAudio Helpers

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
        return status == noErr && deviceID != kAudioObjectUnknown ? deviceID : nil
    }

    private func readVolume(deviceID: AudioDeviceID) -> Double? {
        var floatVol: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &floatVol)
        return status == noErr ? Double(min(1.0, max(0.0, floatVol))) : nil
    }

    private func readMute(deviceID: AudioDeviceID) -> Bool? {
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted)
        return status == noErr ? (muted != 0) : nil
    }

    private func setMute(_ mute: Bool, deviceID: AudioDeviceID) {
        var val: UInt32 = mute ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &address) {
            let status = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &val)
            if status == noErr {
                isMuted = mute
            }
        }
    }
}
