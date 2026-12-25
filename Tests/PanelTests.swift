import SwiftUI
import Testing

@testable import MacGauge

struct PanelTests {
  @MainActor @Test func preferencesAndPanelSizing() {
    _ = NSApplication.shared
    var vm = vm_statistics64()
    vm.internal_page_count = 50 * 65536
    vm.wire_count = 6 * 65536
    vm.compressor_page_count = 7 * 65536
    vm.external_page_count = 24 * 65536
    var metrics = Metrics(
      gpu: 13, cpu: 39, memory: MemoryBreakdown(vm, pageSize: 16384),
      swap: 5, ram: 96, pressure: "Normal", free: 595, capacity: 1995,
      down: 51000, up: 53000, battery: 100)
    metrics.cpuTrend = [
      15, 13, 17, 22, 16, 10, 12, 28, 57, 36, 20, 28, 24, 34, 26, 17, 16, 21, 19, 41, 64, 24, 20,
      13, 11, 25, 14, 18, 27, 39,
    ]
    metrics.gpuTrend = [
      2, 4, 3, 4, 10, 9, 12, 6, 4, 3, 4, 3, 6, 12, 28, 31, 14, 10, 9, 4, 8, 6, 12, 24, 18, 6, 4, 6,
      17, 13,
    ]
    metrics.memoryTrend = [
      59, 59, 60, 60, 60, 61, 61, 61, 62, 61, 61, 60, 61, 61, 61, 62, 63, 63, 64, 65, 65, 64, 64,
      64, 65, 65, 66, 66, 66, 66,
    ]
    metrics.netTrend = [
      1, 2, 1, 2, 6, 12, 8, 3, 1, 4, 7, 2, 3, 2, 6, 21, 12, 5, 4, 9, 3, 2, 1, 4, 8, 5, 4, 3, 4, 5,
    ]
    var wifi = WiFiHistory()
    wifi.record(WiFiReading(rssi: -59, noise: -90, channel: 44, band: "5 GHz", rate: 780), at: 1)
    for time in 2...30 {
      wifi.record(
        WiFiReading(rssi: -59 + (time % 5) - 2, noise: -90, channel: 44, band: "5 GHz", rate: 780),
        at: Double(time))
    }
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    #expect(MenuMetric.load(from: defaults) == [.cpu])
    defaults.set(["GPU", "Memory"], forKey: "menuMetrics")
    #expect(MenuMetric.load(from: defaults) == [.gpu, .memory])
    #expect(
      MenuMetric.title([.memory, .cpu], metrics: metrics, wifi: wifi.reading)
        == " \u{2007}39% · RAM \u{2007}66%")
    #expect(MenuMetric.title([], metrics: metrics, wifi: wifi.reading).isEmpty)
    // One, two and three digit readings must take the same width in the menu bar.
    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    let widths = [5.0, 39, 100].map { cpu in
      var reading = metrics
      reading.cpu = cpu
      let title = MenuMetric.title([.cpu], metrics: reading, wifi: wifi.reading)
      return (title as NSString).size(withAttributes: [.font: font]).width
    }
    #expect(widths.max()! - widths.min()! < 0.5)
    for compact in [false, true] {
      func size(_ memory: Bool, _ wireless: Bool, _ limit: CGFloat = 900) -> CGSize {
        let view = Panel(
          m: metrics, compact: compact, heightLimit: limit,
          memoryExpanded: memory, toggleMemory: {}, wifi: wifi,
          wifiExpanded: wireless, toggleWiFi: {})
        let measured = view.preferredSize
        #expect(measured.width == (compact ? 300 : 352))
        #expect(measured.height > 250 && measured.height <= limit)
        return measured
      }
      var expanded = Panel(
        m: metrics, compact: compact, heightLimit: 900, memoryExpanded: true,
        toggleMemory: {}, wifi: wifi, wifiExpanded: false, toggleWiFi: {}, ranking: .memory)
      expanded.topRows = (1...10).map { i in
        ProcessUsage.Row(
          id: String(i), name: "Long process name for truncation", bundlePath: nil, pid: Int32(i),
          value: 123_456_789)
      }
      #expect(expanded.preferredSize.height > size(true, false).height)
      #expect(expanded.preferredSize.height <= 900)
      let layout = expanded.layout
      expanded.topRows?[0].value = 150
      #expect(layout == expanded.layout)
      expanded.topRows?.removeLast()
      #expect(layout != expanded.layout)
      if ProcessInfo.processInfo.environment["MACGAUGE_SCREENSHOTS"] == "1" {
        var panel = Panel(
          m: metrics, compact: compact, heightLimit: 900, memoryExpanded: !compact,
          toggleMemory: {}, wifi: wifi, wifiExpanded: false, toggleWiFi: {})
        save(panel, compact ? "compact" : "trends", dark: !compact)
        if compact {
          panel.ranking = .cpu
          panel.topRows = zip(
            ["swift-frontend", "WindowServer", "sourcekit-lsp", "clang", "git"],
            [242.5, 48.1, 27.6, 16.0, 8.2]
          ).map {
            ProcessUsage.Row(id: $0, name: $0, bundlePath: nil, pid: nil, value: $1)
          }
          save(panel, "consumers", dark: false)
          panel.preferences = Preferences(selection: [.cpu, .memory], change: { _ in }, done: {})
          save(panel, "settings", dark: false)
        }
      }
      // The popover must grow when Settings shows the Login Items message.
      var settings = Panel(
        m: metrics, compact: compact, heightLimit: 900, memoryExpanded: false,
        toggleMemory: {}, wifi: wifi, wifiExpanded: false, toggleWiFi: {})
      let quiet = LoginState(status: .notRegistered)
      settings.preferences = Preferences(
        selection: [.cpu], change: { _ in }, done: {}, login: quiet)
      let (quietLayout, quietHeight) = (settings.layout, settings.preferredSize.height)
      settings.preferences = Preferences(
        selection: [.cpu], change: { _ in }, done: {},
        login: LoginState(status: .requiresApproval))
      #expect(settings.layout != quietLayout)
      #expect(settings.preferredSize.height > quietHeight)
      let closed = size(false, false)
      let normal = size(true, false)
      let full = size(true, true)
      print("compact=\(compact) closed=\(closed) memory=\(normal) both=\(full)")
      #expect(closed.height < normal.height && normal.height < full.height)
      #expect(normal.height < 800)
      #expect(size(true, false, 1100) == normal)
      #expect(size(true, true, 300).height == 300)
    }
  }

  // Render the native panel offscreen with repeatable fixtures and no desktop capture.
  @MainActor func save(_ panel: Panel, _ name: String, dark: Bool) {
    let view = NSHostingView(
      rootView: panel.background(Color(nsColor: .windowBackgroundColor)).clipShape(
        RoundedRectangle(cornerRadius: 16)))
    let rect = NSRect(origin: .zero, size: panel.preferredSize)
    let window = NSWindow(
      contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = view
    window.setContentSize(rect.size)
    view.layoutSubtreeIfNeeded()
    let image = view.bitmapImageRepForCachingDisplay(in: rect)!
    view.cacheDisplay(in: rect, to: image)
    try! image.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("docs/\(name).png"))
  }
}

@Test func displayRefreshIntervals() {
  var cadence = RefreshSchedule()
  #expect((0..<6).filter { _ in cadence.advance(seconds: 6) } == [0, 3])
  let switched = cadence.advance(seconds: 2)
  #expect(switched)
  let fallback = cadence.advance(seconds: 0)
  #expect(fallback)
  var slower = RefreshSchedule()
  #expect((0..<10).filter { _ in slower.advance(seconds: 10) } == [0, 5])
}
