// SPDX-License-Identifier: GPL-3.0-only
import CoreBluetooth
import Foundation
import IOKit

/// Asks macOS for what is connected, everywhere it may be. Slow (a second or more): never on the main thread.
enum DevicesReader {
    static func read() -> [Device] {
        let inputs = inputDevices()
        let report = DevicesList.report(run("/usr/sbin/system_profiler", ["-json", "SPBluetoothDataType"]), caseName: String(localized: "Case"))
        let accessories = DevicesList.accessories(String(decoding: run("/usr/bin/pmset", ["-g", "accps"]), as: UTF8.self))
        // Asked one by one, only when one of them has not said it already
        let known = DevicesList.merge(report, accessories, inputs)
        let asked = known.contains { $0.parts.isEmpty } && CBCentralManager.authorization == .allowedAlways ? BatteryService().read() : []
        return DevicesList.merge(report, accessories, inputs, asked)
    }

    private static func run(_ path: String, _ arguments: [String]) -> Data {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return Data() }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return data
    }

    /// Only their description is read. Nothing is opened, so no key and no movement can be seen, and macOS asks for nothing.
    private static func inputDevices() -> [Device] {
        [("IOHIDDevice", false), ("AppleDeviceManagementHIDEventService", true)].flatMap { name, onlyCharged -> [Device] in
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(name), &iterator) == KERN_SUCCESS else { return [] }
            defer { IOObjectRelease(iterator) }
            var found: [Device] = []
            while case let service = IOIteratorNext(iterator), service != 0 {
                defer { IOObjectRelease(service) }
                var p: Unmanaged<CFMutableDictionary>?
                guard IORegistryEntryCreateCFProperties(service, &p, kCFAllocatorDefault, 0) == KERN_SUCCESS, let all = p?.takeRetainedValue() as? [String: Any] else { continue }
                if let d = DevicesList.input(all), !onlyCharged || !d.parts.isEmpty { found.append(d) }
            }
            return found
        }
    }
}

/// The standard Battery Service of Bluetooth Low Energy, read from devices already connected to this Mac. It searches for nothing
/// and pairs with nothing; the link of the device stays as it is.
private final class BatteryService: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private static let battery = CBUUID(string: "180F"), level = CBUUID(string: "2A19")

    private let queue = DispatchQueue(label: "com.giuseppe.Notcholino.plugin.devices")
    private let done = DispatchSemaphore(value: 0)
    private var central: CBCentralManager?
    private var waiting: [CBPeripheral] = []
    private var found: [Device] = []

    /// At most six seconds, for those that do not answer
    func read() -> [Device] {
        queue.sync { central = CBCentralManager(delegate: self, queue: queue, options: [CBCentralManagerOptionShowPowerAlertKey: false]) }
        _ = done.wait(timeout: .now() + 6)
        return queue.sync {
            waiting.forEach { central?.cancelPeripheralConnection($0) }
            central?.delegate = nil
            central = nil
            return found
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central.state == .poweredOn else { if central.state != .unknown && central.state != .resetting { done.signal() }; return }
        waiting = central.retrieveConnectedPeripherals(withServices: [Self.battery])
        if waiting.isEmpty { done.signal() }
        for p in waiting { p.delegate = self; central.connect(p) }
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) { p.discoverServices([Self.battery]) }
    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { finish(p) }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = p.services?.first(where: { $0.uuid == Self.battery }) else { return finish(p) }
        p.discoverCharacteristics([Self.level], for: service)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let c = service.characteristics?.first(where: { $0.uuid == Self.level }) else { return finish(p) }
        p.readValue(for: c)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        if let name = p.name, let percent = c.value?.first, percent <= 100 {
            found.append(Device(name: name, kind: Device.kind(of: name), parts: [.init(label: "", percent: Int(percent))]))
        }
        finish(p)
    }

    private func finish(_ p: CBPeripheral) {
        guard let i = waiting.firstIndex(of: p) else { return }
        waiting.remove(at: i)
        central?.cancelPeripheralConnection(p)
        if waiting.isEmpty { done.signal() }
    }
}
