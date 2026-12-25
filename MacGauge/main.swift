import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  private var ranking: Ranking?
  private var processTask: Task<Void, Never>?
  private var processSampler: ProcessSampler?
  private var lists: ProcessSampler.Lists?
  private var grouped = !UserDefaults.standard.bool(forKey: "showProcesses")

  func popoverWillClose(_ notification: Notification) {
    setRanking(nil)
    panelUpdate?.cancel()
    panelUpdate = nil
  }

  private func setRanking(_ metric: Ranking?) {
    processTask?.cancel()
    processTask = nil
    lists = nil
    ranking = metric
    processSampler = metric == nil ? nil : ProcessSampler()
    refreshRanking()
  }

  private func refreshRanking() {
    guard let ranking, let processSampler, processTask == nil else { return }
    let setting = UserDefaults.standard.integer(forKey: "rankingCount")
    let count = [3, 5, 10].contains(setting) ? setting : 5
    processTask = Task { [weak self] in
      var result = await processSampler.rankings(ranking, count: count)
      if result == nil && !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        result = await processSampler.rankings(ranking, count: count)
      }
      guard !Task.isCancelled, let self else { return }
      self.processTask = nil
      self.lists = result
      self.schedulePanelUpdate()
    }
  }

  private func toggleRanking(_ metric: Ranking) {
    setRanking(ranking == metric ? nil : metric)
    updatePanel()
  }

  private let sampler = Sampler()
  private var compact = UserDefaults.standard.bool(forKey: "compact")
  private var sample = Metrics()
  private var selection = MenuMetric.load()
  private var showingSettings = false
  private var login = LoginState()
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
    popover.delegate = self
    popover.behavior = .transient
    popover.contentViewController = panel
    refresh()
    let timer = Timer(
      timeInterval: 2, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
    timer.tolerance = 0.3
    RunLoop.main.add(timer, forMode: .common)
  }
  private var schedule = RefreshSchedule()
  @objc func refresh() {
    let display = schedule.advance(seconds: UserDefaults.standard.integer(forKey: "refreshSeconds"))
    if display { refreshRanking() }
    if !readingWiFi {
      readingWiFi = true
      let details = popover.isShown && wifiExpanded
      Task {
        let result = await Task.detached(priority: .utility) { WiFiReading.read(details: details) }
          .value
        // A signal-only read that started before the panel expanded must not erase the details.
        wifi.record(
          result, at: ProcessInfo.processInfo.systemUptime,
          keepingDetails: !details && popover.isShown && wifiExpanded)
        readingWiFi = false
        if display {
          if selection.contains(.wifi) { updateTitle() }
          schedulePanelUpdate()
        }
      }
    }
    sample = sampler.sample()
    if sample.pressure == "Unknown", let observedPressure { sample.pressure = observedPressure }
    guard display else { return }
    updateTitle()
    item.button?.toolTip =
      "CPU \(sample.cpuText) · GPU \(sample.gpuText) · Memory \(sample.memoryText) · \(sample.diskText)"
    schedulePanelUpdate()
  }
  private func requestWiFiDetails() {
    Task {
      let result = await Task.detached(priority: .utility) { WiFiReading.read() }.value
      guard popover.isShown, wifiExpanded else { return }
      wifi.updateDetails(result)
      schedulePanelUpdate()
    }
  }

  private func updateTitle() {
    let title = MenuMetric.title(selection, metrics: sample, wifi: wifi.reading)
    if item.button?.title != title { item.button?.title = title }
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
        if self?.ranking == .memory { self?.setRanking(nil) }
        self?.memoryExpanded.toggle()
        self?.updatePanel()
      }, wifi: wifi, wifiExpanded: wifiExpanded,
      toggleWiFi: { [weak self] in
        self?.wifiExpanded.toggle()
        if self?.wifiExpanded == true { self?.requestWiFiDetails() }
        self?.updatePanel()
      },
      ranking: ranking, topRows: grouped ? lists?.apps : lists?.processes, grouped: grouped,
      toggleRanking: { [weak self] in self?.toggleRanking($0) },
      changeGrouping: { [weak self] grouped in
        self?.grouped = grouped
        UserDefaults.standard.set(!grouped, forKey: "showProcesses")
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
          },
          login: login,
          setLogin: { [weak self] in
            self?.login.set($0)
            self?.updatePanel()
          },
          refreshLogin: { [weak self] in
            self?.login.refresh()
            self?.updatePanel()
          }) : nil,
      openSettings: { [weak self] in
        self?.setRanking(nil)
        self?.showingSettings = true
        self?.login = LoginState()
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
  private var panelUpdate: Task<Void, Never>?

  // Merge asynchronous results from a tick without waiting indefinitely for a slow service.
  private func schedulePanelUpdate() {
    guard popover.isShown, !showingSettings, panelUpdate == nil else { return }
    panelUpdate = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(50))
      guard !Task.isCancelled, let self else { return }
      self.panelUpdate = nil
      if self.popover.isShown && !self.showingSettings { self.updatePanel() }
    }
  }

  private func updatePanel() {
    let view = makePanel()
    let resize = !popover.isShown || view.layout != panel.rootView.layout
    panel.rootView = view
    if resize { popover.contentSize = view.preferredSize }
  }
  @objc func show() {
    if popover.isShown {
      popover.performClose(nil)
    } else if let button = item.button {
      showingSettings = false
      if wifiExpanded { requestWiFiDetails() }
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
