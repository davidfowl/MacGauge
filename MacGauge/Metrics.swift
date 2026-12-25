import Foundation
import IOKit
import IOKit.ps

struct MemoryBreakdown {
  let app, wired, compressed, cached: Double
  var used: Double { app + wired + compressed }

  init(_ vm: vm_statistics64, pageSize: Int32 = getpagesize()) {
    let gb = Double(pageSize) / 1_073_741_824
    // Purgeable pages are reclaimable and included in anonymous pages.
    app = max(0, Double(vm.internal_page_count) - Double(vm.purgeable_count)) * gb
    wired = Double(vm.wire_count) * gb
    compressed = Double(vm.compressor_page_count) * gb
    cached = (Double(vm.external_page_count) + Double(vm.purgeable_count)) * gb
  }

  static func swapUsed() -> Double? {
    var swap = xsw_usage()
    var size = MemoryLayout.size(ofValue: swap)
    guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return nil }
    return Double(swap.xsu_used) / 1_073_741_824
  }

  static func format(_ gb: Double?) -> String {
    guard let gb else { return "—" }
    if gb > 0 && gb < 0.1 { return String(format: "%.1f MB", gb * 1024) }
    return String(format: "%.1f GB", gb)
  }
}

struct Metrics {
  var gpu: Double?
  var gpuTrend = [Double]()
  var gpuText: String { gpu.map { String(format: "%.0f%%", $0) } ?? "—" }
  var cpu: Double?
  var memory: MemoryBreakdown?
  var swap: Double?
  var used: Double? { memory?.used }
  var memoryFraction: Double? {
    guard let used, ram > 0 else { return nil }
    return min(1, max(0, used / ram))
  }
  var ram = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
  var pressure = "Unknown"
  var free: Double?
  var capacity: Double?
  var down: Double?
  var up: Double?
  var battery: Int?
  var power = "AC power"
  var thermal = "Normal"
  var cpuTrend = [Double]()
  var memoryTrend = [Double]()
  var netTrend = [Double]()
  var cpuText: String { cpu.map { String(format: "%.0f%%", $0) } ?? "—" }
  var memoryText: String { used.map { String(format: "%.1f / %.0f GB", $0, ram) } ?? "—" }
  var diskText: String { free.map { String(format: "%.0f GB free", $0) } ?? "—" }
  var batteryText: String { battery.map { "\($0)%" } ?? power }
  static func rate(_ bytes: Double?) -> String {
    guard let bytes else { return "—" }
    return bytes >= 1e6
      ? String(format: "%.1f MB/s", bytes / 1e6) : String(format: "%.0f KB/s", bytes / 1e3)
  }
}

final class Sampler {
  private var ticks: [UInt32]?
  private var lastNet = [String: (UInt32, UInt32)]()
  private var lastTime: Double?
  private var m = Metrics()
  private let host = mach_host_self()
  deinit { mach_port_deallocate(mach_task_self_, host) }

  private func gpuUsage() -> Double? {
    let device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
    guard device != 0 else { return nil }
    defer { IOObjectRelease(device) }
    guard
      let stats = IORegistryEntryCreateCFProperty(
        device, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        as? [String: Any],
      let value = stats["Device Utilization %"] as? NSNumber,
      (0...100).contains(value.doubleValue)
    else { return nil }
    return value.doubleValue
  }

  // These counters are 32-bit, so a reset looks like a rollover unless the jump is implausibly large.
  // shortcut: a reset from above 2 GiB still passes; read 64-bit NET_RT_IFLIST2 counters if it matters.
  static func traffic(from old: UInt32, to new: UInt32) -> UInt32 {
    let delta = new &- old
    return new < old && delta > 1 << 31 ? 0 : delta
  }

  func sample() -> Metrics {
    let now = ProcessInfo.processInfo.systemUptime
    let elapsed = now - (lastTime ?? now)
    if elapsed > 6 {
      ticks = nil
      m.gpuTrend = []
      lastNet.removeAll()
      m.cpuTrend = []
      m.netTrend = []
      m.memoryTrend = []
    }
    lastTime = now
    m.gpu = gpuUsage()
    if let gpu = m.gpu {
      m.gpuTrend = Array((m.gpuTrend + [gpu]).suffix(30))
    } else {
      m.gpuTrend = []
    }
    var cpu = host_cpu_load_info()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: cpu) / 4)
    m.cpu = nil
    if withUnsafeMutablePointer(
      to: &cpu,
      { ptr in
        ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
          host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
        }
      }) == KERN_SUCCESS
    {
      let t = cpu.cpu_ticks
      let current = [t.0, t.1, t.2, t.3]
      if let ticks {
        let delta = zip(current, ticks).map { Double($0 &- $1) }
        let total = delta.reduce(0, +)
        if total > 0 { m.cpu = 100 * (1 - delta[2] / total) }
      }
      ticks = current
    }
    var vm = vm_statistics64()
    count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
    m.memory = nil
    m.swap = MemoryBreakdown.swapUsed()
    if withUnsafeMutablePointer(
      to: &vm,
      { ptr in
        ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
          host_statistics64(host, HOST_VM_INFO64, $0, &count)
        }
      }) == KERN_SUCCESS
    {
      m.memory = MemoryBreakdown(vm)
    }
    var level: Int32 = 0
    var size = MemoryLayout.size(ofValue: level)
    sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0)
    m.pressure = [1: "Normal", 2: "Elevated", 4: "Critical"][level] ?? "Unknown"
    var disk = statfs()
    m.free = nil
    m.capacity = nil
    if statfs("/System/Volumes/Data", &disk) == 0 || statfs("/", &disk) == 0 {
      m.free = Double(disk.f_bavail) * Double(disk.f_bsize) / 1e9
      m.capacity = Double(disk.f_blocks) * Double(disk.f_bsize) / 1e9
    }
    var head: UnsafeMutablePointer<ifaddrs>?
    var current = [String: (UInt32, UInt32)]()
    var rx = 0.0
    var tx = 0.0
    var matched = false
    if getifaddrs(&head) == 0 {
      defer { freeifaddrs(head) }
      var entry = head
      while let node = entry {
        let item = node.pointee
        entry = item.ifa_next
        let name = String(cString: item.ifa_name)
        guard name.hasPrefix("en"), item.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
          item.ifa_flags & UInt32(IFF_UP) != 0, let data = item.ifa_data
        else { continue }
        let info = data.assumingMemoryBound(to: if_data.self).pointee
        current[name] = (info.ifi_ibytes, info.ifi_obytes)
        if let old = lastNet[name], elapsed > 0 {
          matched = true
          rx += Double(Self.traffic(from: old.0, to: info.ifi_ibytes)) / elapsed
          tx += Double(Self.traffic(from: old.1, to: info.ifi_obytes)) / elapsed
        }
      }
    }
    lastNet = current
    m.down = matched ? rx : nil
    m.up = matched ? tx : nil
    m.battery = nil
    m.power = "AC power"
    if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
    {
      for source in sources {
        guard
          let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
            as? [String: Any],
          d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
          let value = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int,
          max > 0
        else { continue }
        m.battery = value * 100 / max
        m.power =
          d[kIOPSIsChargingKey] as? Bool == true
          ? "Charging"
          : (d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            ? "Plugged in" : "On battery")
      }
    }
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: m.thermal = "Normal"
    case .fair: m.thermal = "Warm"
    case .serious: m.thermal = "Hot"
    case .critical: m.thermal = "Critical"
    @unknown default: m.thermal = "Unknown"
    }
    if let cpu = m.cpu { m.cpuTrend = Array((m.cpuTrend + [cpu]).suffix(30)) }
    if let used = m.used, m.ram > 0 {
      m.memoryTrend = Array((m.memoryTrend + [100 * used / m.ram]).suffix(30))
    }
    if let down = m.down { m.netTrend = Array((m.netTrend + [down]).suffix(30)) }
    return m
  }
}
