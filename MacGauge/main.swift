import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  private let sampler = Sampler()
  private var compact = UserDefaults.standard.bool(forKey: "compact")
  private var sample = Metrics()
  private var selection = MenuMetric.load()
  private var showingSettings = false
  private var wifi = WiFiHistory()
  private var memoryExpanded = true
  private var wifiExpanded = false
  private var readingWiFi = false
  private let popover = NSPopover()
  private lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private lazy var panel = NSHostingController(rootView: makePanel())
  private let pressureEvents = DispatchSource.makeMemoryPressureSource(
    eventMask: [.normal, .warning, .critical], queue: .main)
  private var observedPressure: String?
  func applicationDidFinishLaunching(_ notification: Notification) {
    pressureEvents.setEventHandler { [weak self] in
      guard let self else { return }
      let event = pressureEvents.data
      observedPressure =
        event.contains(.critical) ? "Critical" : (event.contains(.warning) ? "Elevated" : "Normal")
    }
    pressureEvents.resume()
    item.button?.image = NSImage(
      systemSymbolName: "waveform.path.ecg", accessibilityDescription: "MacGauge")
    item.button?.imagePosition = .imageLeading
    item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    item.button?.target = self
    item.button?.action = #selector(show)
    popover.behavior = .transient
    popover.contentViewController = panel
    refresh()
    let timer = Timer(
      timeInterval: 2, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
    timer.tolerance = 0.3
    RunLoop.main.add(timer, forMode: .common)
  }
  @objc func refresh() {
    if !readingWiFi {
      readingWiFi = true
      Task {
        let result = await Task.detached(priority: .utility) { WiFiReading.read() }.value
        wifi.record(result, at: ProcessInfo.processInfo.systemUptime)
        readingWiFi = false
        updateTitle()
        if popover.isShown && !showingSettings { updatePanel() }
      }
    }
    sample = sampler.sample()
    if sample.pressure == "Unknown", let observedPressure { sample.pressure = observedPressure }
    updateTitle()
    item.button?.toolTip =
      "CPU \(sample.cpuText) · GPU \(sample.gpuText) · Memory \(sample.memoryText) · \(sample.diskText)"
    if popover.isShown && !showingSettings { updatePanel() }
  }
  private func updateTitle() {
    item.button?.title = MenuMetric.title(selection, metrics: sample, wifi: wifi.reading)
  }

  private func changeMetric(_ metric: MenuMetric) {
    if selection.contains(metric) {
      selection.remove(metric)
    } else if selection.count < 3 {
      selection.insert(metric)
    }
    UserDefaults.standard.set(selection.map(\.rawValue), forKey: "menuMetrics")
    updateTitle()
    updatePanel()
  }

  private func makePanel() -> Panel {
    Panel(
      m: sample, compact: compact,
      heightLimit: min(900, (item.button?.window?.screen?.visibleFrame.height ?? 800) - 40),
      memoryExpanded: memoryExpanded,
      toggleMemory: { [weak self] in
        self?.memoryExpanded.toggle()
        self?.updatePanel()
      }, wifi: wifi, wifiExpanded: wifiExpanded,
      toggleWiFi: { [weak self] in
        self?.wifiExpanded.toggle()
        self?.updatePanel()
      },
      preferences: showingSettings
        ? Preferences(
          selection: selection,
          change: { [weak self] in
            self?.changeMetric($0)
          },
          done: { [weak self] in
            self?.showingSettings = false
            self?.updatePanel()
          }) : nil,
      openSettings: { [weak self] in
        self?.showingSettings = true
        self?.updatePanel()
      },
      toggle: { [weak self] in
        guard let self else { return }
        compact.toggle()
        UserDefaults.standard.set(compact, forKey: "compact")
        updatePanel()
      },
      monitor: { [weak self] in
        self?.popover.performClose(nil)
        NSWorkspace.shared.open(
          URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
      }, quit: { NSApp.terminate(nil) })
  }
  private func updatePanel() {
    let view = makePanel()
    panel.rootView = view
    popover.contentSize = view.preferredSize
  }
  @objc func show() {
    if popover.isShown {
      popover.performClose(nil)
    } else if let button = item.button {
      showingSettings = false
      updatePanel()
      NSApp.activate(ignoringOtherApps: true)
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
  }
}

if CommandLine.arguments.contains("--sample") {
  let sampler = Sampler()
  _ = sampler.sample()
  Thread.sleep(forTimeInterval: 2)
  print(sampler.sample())
  print(WiFiReading.read())
} else {
  let app = NSApplication.shared
  let delegate = AppDelegate()
  app.delegate = delegate
  app.setActivationPolicy(.accessory)
  app.run()
}
