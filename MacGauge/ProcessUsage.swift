import Foundation

enum Ranking: String, Sendable {
  case cpu = "CPU"
  case memory = "Memory"
}

struct ProcessUsage: Sendable {
  let process: Row
  let app: Row
  var cpu: Double?
  var footprint: UInt64

  init(pid: pid_t, name: String, path: String?, cpu: Double?, footprint: UInt64) {
    // A renderer may be nested inside a helper .app. Use the outer bundle.
    let bundle = path.flatMap { path in
      path.range(of: ".app/").map { String(path[..<$0.upperBound].dropLast()) }
    }
    let identity = "pid:\(pid)"
    process = Row(id: identity, name: name, bundlePath: bundle, pid: pid, value: 0)
    let appName = bundle.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
    app = Row(
      id: bundle ?? path ?? identity, name: appName ?? name, bundlePath: bundle, pid: nil, value: 0)
    self.cpu = cpu
    self.footprint = footprint
  }

  struct Row: Identifiable, Sendable {
    let id: String
    let name: String
    let bundlePath: String?
    let pid: pid_t?
    var value: Double
  }

  static func top(_ samples: [Self], by metric: Ranking, grouped: Bool, count: Int) -> [Row] {
    var groups: [String: Row] = [:]
    var leaders: [Row] = []
    guard count > 0 else { return leaders }
    func insert(_ candidate: Row) {
      let index =
        leaders.firstIndex {
          candidate.value == $0.value ? candidate.id < $0.id : candidate.value > $0.value
        } ?? leaders.count
      guard index < count else { return }
      leaders.insert(candidate, at: index)
      if leaders.count > count { leaders.removeLast() }
    }
    for sample in samples {
      guard let value = metric == .cpu ? sample.cpu : Double(sample.footprint) else { continue }
      if grouped {
        groups[sample.app.id, default: sample.app].value += value
      } else {
        var process = sample.process
        process.value = value
        insert(process)
      }
    }
    for group in groups.values { insert(group) }
    return leaders
  }
}

actor ProcessSampler {
  struct Counter {
    let started: UInt64
    let ticks: UInt64
    let time: UInt64

    func percent(since prior: Self?) -> Double? {
      guard let prior, prior.started == started, time > prior.time, ticks >= prior.ticks else {
        return nil
      }
      // Both clocks are in Mach absolute time units. One saturated core is 100%.
      return 100 * Double(ticks - prior.ticks) / Double(time - prior.time)
    }
  }

  private struct Entry {
    let counter: Counter
    let executable: UUID
    let usage: ProcessUsage
  }
  private var previous: [pid_t: Entry] = [:]

  struct Lists: Sendable {
    let apps: [ProcessUsage.Row]
    let processes: [ProcessUsage.Row]
  }

  func rankings(_ metric: Ranking, count: Int) -> Lists? {
    let warming = metric == .cpu && previous.isEmpty
    let readings = sample()
    guard !warming || readings.isEmpty else { return nil }
    return Lists(
      apps: ProcessUsage.top(readings, by: metric, grouped: true, count: count),
      processes: ProcessUsage.top(readings, by: metric, grouped: false, count: count))
  }

  private func sample() -> [ProcessUsage] {
    let capacity = Int(proc_listallpids(nil, 0))
    guard capacity > 0 else { return [] }
    var pids = [pid_t](repeating: 0, count: capacity + 128)
    let count = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
    guard count > 0 else { return [] }
    var current: [pid_t: Entry] = [:]
    current.reserveCapacity(Int(count))
    var result: [ProcessUsage] = []
    result.reserveCapacity(Int(count))
    var buffer = [CChar](repeating: 0, count: 4096)
    for pid in pids.prefix(Int(count)) where pid > 0 {
      if Task.isCancelled { return [] }
      var usage = rusage_info_v2()
      let status = withUnsafeMutablePointer(to: &usage) { ptr in
        ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
          proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
        }
      }
      guard status == 0 else { continue }
      let counter = Counter(
        started: usage.ri_proc_start_abstime,
        ticks: usage.ri_user_time + usage.ri_system_time, time: mach_absolute_time())
      let executable = UUID(uuid: usage.ri_uuid)
      let old = previous[pid]
      var reading: ProcessUsage
      if let old, old.counter.started == counter.started, old.executable == executable {
        reading = old.usage
      } else {
        let path = buffer.withUnsafeMutableBufferPointer { bytes -> String? in
          guard proc_pidpath(pid, bytes.baseAddress, UInt32(bytes.count)) > 0 else { return nil }
          return String(validatingCString: bytes.baseAddress!)
        }
        let name =
          path.map { URL(fileURLWithPath: $0).lastPathComponent }
          ?? buffer.withUnsafeMutableBufferPointer { bytes -> String in
            guard proc_name(pid, bytes.baseAddress, UInt32(bytes.count)) > 0 else {
              return "PID \(pid)"
            }
            return String(validatingCString: bytes.baseAddress!) ?? "PID \(pid)"
          }
        reading = ProcessUsage(pid: pid, name: name, path: path, cpu: nil, footprint: 0)
      }
      reading.cpu = counter.percent(since: old?.counter)
      reading.footprint = usage.ri_phys_footprint
      current[pid] = Entry(counter: counter, executable: executable, usage: reading)
      result.append(reading)
    }
    previous = current
    return result
  }
}
