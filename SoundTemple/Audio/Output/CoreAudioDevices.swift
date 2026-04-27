import Foundation
import CoreAudio

/// Thin Core Audio HAL wrapper for enumerating and resolving output devices.
public enum CoreAudioDevices {

    public struct DeviceInfo: Identifiable, Hashable {
        public let id: AudioDeviceID
        public let uid: String
        public let name: String
        public let outputChannelCount: Int
        public let manufacturer: String
    }

    /// All current output-capable devices.
    public static func outputDevices() -> [DeviceInfo] {
        let devices = allDevices()
        return devices.compactMap { id in
            let outs = outputChannelCount(deviceID: id)
            guard outs > 0 else { return nil }
            return DeviceInfo(
                id: id,
                uid: deviceUID(id) ?? "unknown",
                name: deviceName(id) ?? "Unknown",
                outputChannelCount: outs,
                manufacturer: deviceManufacturer(id) ?? "Unknown"
            )
        }
    }

    public static func findDeviceID(byUID uid: String) -> AudioDeviceID? {
        for id in allDevices() {
            if deviceUID(id) == uid { return id }
        }
        return nil
    }

    // MARK: - Private HAL

    private static func allDevices() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size)
        guard sizeStatus == noErr else { return [] }

        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = Array<AudioDeviceID>(repeating: 0, count: count)
        let dataStatus = ids.withUnsafeMutableBufferPointer { buf -> OSStatus in
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size,
                buf.baseAddress!)
        }
        return dataStatus == noErr ? ids : []
    }

    public static func outputChannelCount(deviceID: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size)
        guard sizeStatus == noErr, size > 0 else { return 0 }

        let bufferList = UnsafeMutablePointer<AudioBufferList>.allocate(capacity: Int(size))
        defer { bufferList.deallocate() }
        let dataStatus = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, bufferList)
        guard dataStatus == noErr else { return 0 }

        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func deviceUID(_ id: AudioDeviceID) -> String? {
        return stringProperty(id, selector: kAudioDevicePropertyDeviceUID)
    }

    private static func deviceName(_ id: AudioDeviceID) -> String? {
        return stringProperty(id, selector: kAudioObjectPropertyName)
    }

    private static func deviceManufacturer(_ id: AudioDeviceID) -> String? {
        return stringProperty(id, selector: kAudioObjectPropertyManufacturer)
    }

    private static func stringProperty(_ id: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cf: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        let status = withUnsafeMutablePointer(to: &cf) { ptr -> OSStatus in
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, ptr)
        }
        return status == noErr ? (cf as String) : nil
    }
}
