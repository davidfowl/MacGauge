import ServiceManagement
import SwiftUI

enum MenuMetric: String, CaseIterable {
  case cpu = "CPU"
  case gpu = "GPU"
  case memory = "Memory"
  case storage = "Free space"
  case download = "Download"
  case upload = "Upload"
  case wifi = "Wi-Fi"
  case battery = "Battery"

  func value(_ m: Metrics, _ signal: WiFiReading) -> String {
    switch self {
    case .cpu: return m.cpuText
    case .gpu: return "GPU " + m.gpuText
    case .memory:
      return "RAM " + (m.memoryFraction.map { String(format: "%.0f%%", $0 * 100) } ?? "—")
    case .storage: return m.diskText
    case .download: return "↓ " + Metrics.rate(m.down)
    case .upload: return "↑ " + Metrics.rate(m.up)
    case .wifi: return signal.rssi.map { "\($0) dBm" } ?? "Wi-Fi " + signal.status
    case .battery: return m.batteryText
    }
  }

  static func load(from defaults: UserDefaults = .standard) -> Set<Self> {
    guard let values = defaults.stringArray(forKey: "menuMetrics") else { return [.cpu] }
    return Set(values.compactMap(Self.init(rawValue:)))
  }

  static func title(_ selected: Set<Self>, metrics: Metrics, wifi: WiFiReading) -> String {
    let values = allCases.filter(selected.contains).map { $0.value(metrics, wifi) }
    return values.isEmpty ? "" : " " + values.joined(separator: " · ")
  }
}

struct RefreshSchedule {
  static let intervals = [2, 6, 10]
  private var ticks = 0
  mutating func advance(seconds: Int) -> Bool {
    let interval = Self.intervals.contains(seconds) ? seconds : 2
    if ticks >= interval / 2 { ticks = 0 }
    ticks += 1
    return ticks == 1
  }
}

// Owned outside the view so the popover can be measured with the message showing.
struct LoginState {
  var status = SMAppService.mainApp.status
  var failure: String?

  var message: String? {
    failure
      ?? (status == .requiresApproval ? "Allow MacGauge in Login Items to finish setup." : nil)
  }

  mutating func refresh() { status = SMAppService.mainApp.status }

  mutating func set(_ enabled: Bool) {
    failure = nil
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch {
      failure = error.localizedDescription
    }
    refresh()
  }
}

struct Preferences: View {
  @AppStorage("refreshSeconds") private var refreshSeconds = 2
  let selection: Set<MenuMetric>
  let change: (MenuMetric) -> Void
  let done: () -> Void
  @AppStorage("rankingCount") private var rankingCount = 5
  var login = LoginState()
  var setLogin: (Bool) -> Void = { _ in }
  var refreshLogin: () -> Void = {}

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Settings").font(.headline)
        Spacer()
        Button("Done", action: done).buttonStyle(.borderedProminent)
      }
      Divider()
      Text("Menu bar").fontWeight(.semibold)
      Text("Choose up to three readings. Clear all for just the icon.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      ForEach(MenuMetric.allCases, id: \.self) { metric in
        Toggle(
          metric.rawValue,
          isOn: Binding(
            get: { selection.contains(metric) },
            set: { _ in change(metric) }
          )
        ).disabled(selection.count >= 3 && !selection.contains(metric))
      }
      Divider()
      Picker("Refresh", selection: $refreshSeconds) {
        ForEach(RefreshSchedule.intervals, id: \.self) { seconds in Text("\(seconds)s").tag(seconds)
        }
      }.pickerStyle(.segmented)
        .help("Menu bar, panel and rankings. Charts still sample every two seconds.")
      Picker("Top consumers", selection: $rankingCount) {
        ForEach([3, 5, 10], id: \.self) { count in Text(String(count)).tag(count) }
      }.pickerStyle(.segmented)
      Divider()
      Toggle(
        "Launch at login",
        isOn: Binding(
          get: { login.status == .enabled || login.status == .requiresApproval },
          set: { enabled in setLogin(enabled) }
        ))
      if let message = login.message {
        Text(message)
          .font(.callout).fixedSize(horizontal: false, vertical: true)
        Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
      }
    }.padding(18)
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in
        refreshLogin()
      }
  }
}
