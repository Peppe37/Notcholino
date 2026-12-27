// SPDX-License-Identifier: GPL-3.0-only
import Darwin
import Foundation

/// Reads what the Mac is doing, straight from the kernel: no commands, no admin rights
struct PulseMeter {
    struct Reading: Equatable {
        /// 0 to 1
        var cpu = 0.0, memory = 0.0, disk = 0.0
        /// Bytes
        var memoryUsed: UInt64 = 0, diskFree: Int64 = 0
        /// Bytes a second
        var down = 0.0, up = 0.0
    }

    private var ticks: (busy: UInt64, all: UInt64)?
    private var traffic: (down: UInt64, up: UInt64, at: Date)?

    /// The processor and the network are counters: what counts is how much they moved since the last time
    mutating func read(now: Date = Date()) -> Reading {
        var r = Reading()
        if let new = Self.cpuTicks() {
            if let old = ticks, new.all > old.all { r.cpu = Double(new.busy &- old.busy) / Double(new.all - old.all) }
            ticks = new
        }
        let total = ProcessInfo.processInfo.physicalMemory
        r.memoryUsed = Self.memoryUsed() ?? 0
        r.memory = min(Double(r.memoryUsed) / Double(total), 1)
        if let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
           let free = v.volumeAvailableCapacityForImportantUsage, let size = v.volumeTotalCapacity, size > 0 {
            r.diskFree = free
            r.disk = min(max(1 - Double(free) / Double(size), 0), 1)
        }
        if let new = Self.networkBytes() {
            if let old = traffic { (r.down, r.up) = Self.speed(from: old, to: (new.down, new.up, now)) }
            traffic = (new.down, new.up, now)
        }
        return r
    }

    /// An interface that goes away takes its bytes with it: a counter that went back is a pause, not a negative speed
    static func speed(from old: (down: UInt64, up: UInt64, at: Date), to new: (down: UInt64, up: UInt64, at: Date)) -> (Double, Double) {
        let t = new.at.timeIntervalSince(old.at)
        guard t > 0 else { return (0, 0) }
        return (new.down >= old.down ? Double(new.down - old.down) / t : 0, new.up >= old.up ? Double(new.up - old.up) / t : 0)
    }

    private static func cpuTicks() -> (busy: UInt64, all: UInt64)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks, busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3)     // user, system, nice
        return (busy, busy + UInt64(t.2))
    }

    /// The same sum as Activity Monitor's "Memory Used": apps, wired and compressed
    private static func memoryUsed() -> UInt64? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let app = UInt64(info.internal_page_count) - min(UInt64(info.purgeable_count), UInt64(info.internal_page_count))
        return (app + UInt64(info.wire_count) + UInt64(info.compressor_page_count)) * UInt64(vm_kernel_page_size)
    }

    /// Everything that went through the Wi-Fi and the cables, in 64 bits (the plain counters start again every 4 GB)
    private static func networkBytes() -> (down: UInt64, up: UInt64)? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var data = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 6, &data, &length, nil, 0) == 0 else { return nil }
        var down: UInt64 = 0, up: UInt64 = 0, at = 0
        data.withUnsafeBytes { raw in
            while at + MemoryLayout<if_msghdr>.size <= length {
                let size = Int(raw.loadUnaligned(fromByteOffset: at, as: UInt16.self))
                guard size > 0 else { return }
                if raw[at + 3] == UInt8(RTM_IFINFO2), at + MemoryLayout<if_msghdr2>.size <= length {
                    let m = raw.loadUnaligned(fromByteOffset: at, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    // en0, en1…: a VPN goes through one of these, and would count twice
                    if if_indextoname(UInt32(m.ifm_index), &name) != nil, String(cString: name).hasPrefix("en") {
                        down += m.ifm_data.ifi_ibytes; up += m.ifm_data.ifi_obytes
                    }
                }
                at += size
            }
        }
        return (down, up)
    }

    /// The three apps that use the processor most. Slow (a tenth of a second), so only with the page open and away from the main thread.
    static func busiest() -> [(name: String, percent: Double)] {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-Aceo", "pcpu=,comm=", "-r"]
        p.standardOutput = out; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return parse(text)
    }

    static func parse(_ text: String) -> [(name: String, percent: Double)] {
        text.split(separator: "\n").prefix(8).compactMap { line -> (String, Double)? in
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            // Some languages write 12,5
            guard parts.count == 2, let n = Double(parts[0].replacingOccurrences(of: ",", with: ".")) else { return nil }
            return (parts[1].trimmingCharacters(in: .whitespaces), n)
        }.filter { $0.0 != "ps" && $0.1 >= 1 }.prefix(3).map { $0 }
    }

    static func size(_ bytes: Double) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var n = max(bytes, 0), i = 0
        while n >= 1000, i < units.count - 1 { n /= 1000; i += 1 }
        return (n < 10 && i > 1 ? String(format: "%.1f", n) : String(format: "%.0f", n)) + " " + units[i]
    }
}
