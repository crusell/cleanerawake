import Darwin

/// How hard the Mac has worked since the last sample: CPU load and network traffic. Only read while a session waits for quiet.
struct ActivityMeter {
    private static let host = mach_host_self()
    private var ticks: host_cpu_load_info?
    private var bytes: [String: UInt32] = [:]
    private var time = ContinuousClock.now

    /// CPU in percent of all cores together, network in bytes a second (0 without `network`, which then is not read).
    /// nil for the first call, which has nothing to compare with.
    mutating func sample(network: Bool) -> (cpu: Double, network: Double)? {
        let now = ContinuousClock.now
        let newTicks = Self.cpuTicks(), newBytes = network ? Self.networkBytes() : [:]
        defer { (ticks, bytes, time) = (newTicks, newBytes, now) }
        guard let ticks, let newTicks else { return nil }
        // The counters are 32 bits wide and wrap, so the differences are taken wrapping too.
        let (a, b) = (ticks.cpu_ticks, newTicks.cpu_ticks)
        let busy = Double(b.0 &- a.0) + Double(b.1 &- a.1) + Double(b.3 &- a.3)   // user, system, nice
        let total = busy + Double(b.2 &- a.2)                                      // idle
        let moved = newBytes.reduce(0.0) { sum, entry in sum + (bytes[entry.key].map { Self.moved(from: $0, to: entry.value) } ?? 0) }
        let seconds = max(1, (now - time) / .seconds(1))
        return (total > 0 ? busy / total * 100 : 0, moved / seconds)
    }

    /// Bytes between two readings of one interface. A counter that wrapped has moved on a little;
    /// one that looks to have moved 2 GB or more in a sample was set back to zero (the interface came up anew), and counts as nothing.
    static func moved(from old: UInt32, to new: UInt32) -> Double {
        let delta = new &- old
        return delta < 1 << 31 ? Double(delta) : 0
    }

    private static func cpuTicks() -> host_cpu_load_info? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        return result == KERN_SUCCESS ? info : nil
    }

    /// Bytes received and sent per interface, without loopback. A VPN is counted twice, which only makes busy look busier.
    private static func networkBytes() -> [String: UInt32] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [:] }
        defer { freeifaddrs(list) }
        var result: [String: UInt32] = [:]
        var next = list
        while let entry = next?.pointee {
            next = entry.ifa_next
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                  entry.ifa_flags & UInt32(IFF_LOOPBACK) == 0, let data = entry.ifa_data else { continue }
            let counters = data.assumingMemoryBound(to: if_data.self).pointee
            result[String(cString: entry.ifa_name)] = counters.ifi_ibytes &+ counters.ifi_obytes
        }
        return result
    }
}
