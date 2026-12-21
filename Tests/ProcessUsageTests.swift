import Testing

@testable import MacGauge

struct ProcessUsageTests {
  @Test func coreScaleAndPIDReuse() {
    typealias Counter = ProcessSampler.Counter
    let initial = Counter(started: 1, ticks: 100, time: 200)
    let next = Counter(started: 1, ticks: 350, time: 300)
    #expect(next.percent(since: initial) == 250)
    #expect(next.percent(since: nil) == nil)
    #expect(next.percent(since: next) == nil)
    #expect(next.percent(since: Counter(started: 2, ticks: 1, time: 200)) == nil)
    #expect(next.percent(since: Counter(started: 1, ticks: 500, time: 200)) == nil)
  }

  @Test func groupBeforeRanking() {
    let samples = [
      ProcessUsage(
        pid: 1, name: "Browser", path: "/Apps/Browser.app/Contents/MacOS/Browser", cpu: 44,
        footprint: 100),
      ProcessUsage(
        pid: 2, name: "Helper", path: "/Apps/Browser.app/Contents/Helper.app/Contents/MacOS/Helper",
        cpu: 50, footprint: 300),
      ProcessUsage(pid: 3, name: "tool", path: "/usr/bin/tool", cpu: 80, footprint: 200),
      ProcessUsage(pid: 4, name: "tool", path: nil, cpu: nil, footprint: 350),
    ]
    let apps = ProcessUsage.top(samples, by: .cpu, grouped: true, count: 1)
    #expect(apps.first?.name == "Browser")
    #expect(apps.first?.value == 94)
    #expect(apps.first?.pid == nil)
    let memory = ProcessUsage.top(samples, by: .memory, grouped: true, count: 5)
    #expect(memory.map(\.value) == [400, 350, 200])
    let processes = ProcessUsage.top(samples, by: .cpu, grouped: false, count: 5)
    #expect(processes.compactMap(\.pid) == [3, 2, 1])
    #expect(ProcessUsage.top(samples, by: .memory, grouped: false, count: 1).first?.pid == 4)
  }

  @Test(arguments: [3, 5, 10]) func limit(count: Int) {
    let samples = (1...12).map {
      ProcessUsage(pid: Int32($0), name: "test", path: nil, cpu: Double($0), footprint: 0)
    }
    let rows = ProcessUsage.top(samples, by: .cpu, grouped: false, count: count)
    #expect(rows.count == count)
    #expect(rows.first?.pid == 12)
  }
}

struct RankingRegressionTests {
  @Test func tiedProcessesAndMacGaugeRemainVisible() {
    let samples = [
      ProcessUsage(
        pid: 1, name: "MacGauge", path: "/Apps/MacGauge.app/Contents/MacOS/MacGauge", cpu: 10,
        footprint: 42),
      ProcessUsage(pid: 2, name: "a", path: nil, cpu: 2, footprint: 8),
      ProcessUsage(pid: 3, name: "b", path: nil, cpu: 2, footprint: 8),
    ]
    for grouped in [true, false] {
      for metric in [Ranking.cpu, .memory] {
        let rows = ProcessUsage.top(
          Array(samples.reversed()), by: metric, grouped: grouped, count: 2)
        #expect(rows.map(\.name) == ["MacGauge", "a"])
      }
    }
  }
}
