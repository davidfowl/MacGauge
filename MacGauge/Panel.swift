import SwiftUI

struct Trend: View {
  let values: [Double]
  let color: Color
  var range: ClosedRange<Double>? = nil
  var body: some View {
    Canvas { context, size in
      guard values.count > 1 else { return }
      let high = range?.upperBound ?? values.max()!
      let low = range?.lowerBound ?? values.min()!
      let span = max(high - low, 1)
      var path = Path()
      for (i, value) in values.enumerated() {
        let point = CGPoint(
          x: Double(i) * size.width / Double(values.count - 1),
          y: size.height - 3 - (min(high, max(low, value)) - low) / span * (size.height - 6))
        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
      }
      var area = path
      area.addLine(to: CGPoint(x: size.width, y: size.height))
      area.addLine(to: CGPoint(x: 0, y: size.height))
      area.closeSubpath()
      context.fill(
        area,
        with: .linearGradient(
          Gradient(colors: [color.opacity(0.3), color.opacity(0.01)]), startPoint: .zero,
          endPoint: CGPoint(x: 0, y: size.height)))
      context.stroke(
        path, with: .color(color), style: StrokeStyle(lineWidth: 1.7, lineJoin: .round))
    }.frame(width: 108, height: 32)
  }
}

struct Panel: View {
  let m: Metrics
  let compact: Bool
  let heightLimit: CGFloat
  let memoryExpanded: Bool
  let toggleMemory: () -> Void
  let wifi: WiFiHistory
  let wifiExpanded: Bool
  let toggleWiFi: () -> Void
  var ranking: Ranking? = nil
  var topRows: [ProcessUsage.Row]? = nil
  var grouped = true
  var toggleRanking: (Ranking) -> Void = { _ in }
  var changeGrouping: (Bool) -> Void = { _ in }
  var preferences: Preferences? = nil
  var openSettings: () -> Void = {}
  var toggle: () -> Void = {}
  var monitor: () -> Void = {}
  var quit: () -> Void = {}
  // Only remeasure when the visible rows or the available screen space change.
  struct Layout: Equatable {
    let compact, settings, memory, wifi, connected, disk, ram: Bool
    let ranking: Ranking?
    let rows: Int?
    let limit: CGFloat
    let loginMessage: String?
  }
  var layout: Layout {
    Layout(
      compact: compact, settings: preferences != nil, memory: memoryExpanded,
      wifi: wifiExpanded, connected: wifi.reading.rssi != nil, disk: m.capacity != nil,
      ram: m.memoryFraction != nil, ranking: ranking, rows: topRows?.count, limit: heightLimit,
      loginMessage: preferences?.login.message)
  }

  private var width: CGFloat { compact ? 300 : 352 }
  private var fittedContent: some View {
    Group {
      if let preferences { preferences } else { content }
    }.frame(width: width).fixedSize(horizontal: false, vertical: true)
  }

  // Measure the rows alone so a flexible scroll view cannot inflate the popover.
  var preferredSize: NSSize {
    let height = NSHostingView(rootView: fittedContent).fittingSize.height
    return NSSize(width: width, height: min(ceil(height), heightLimit))
  }

  var body: some View {
    ViewThatFits(in: .vertical) {
      fittedContent
      ScrollView { fittedContent }
    }.frame(width: width, alignment: .top)
  }

  private var content: some View {
    VStack(spacing: 0) {
      HStack {
        Image(systemName: "waveform.path.ecg").font(.title2.bold())
        Text("MacGauge").font(.system(size: 16, weight: .bold))
        Spacer()
        Button(action: openSettings) {
          Image(systemName: "gearshape").frame(width: 24, height: 24)
        }.help("Settings").accessibilityLabel("Settings")
        Button(action: toggle) {
          Image(systemName: compact ? "chart.xyaxis.line" : "list.bullet").frame(
            width: 24, height: 24)
        }.help(compact ? "Show trends" : "Show compact view")
      }.padding(.bottom, 12)
      Divider()
      Button {
        toggleRanking(.cpu)
      } label: {
        HStack {
          row("cpu", "CPU", m.cpuText, "System load", .blue, m.cpuTrend)
          Image(systemName: ranking == .cpu ? "chevron.up" : "chevron.down").font(.caption)
        }.contentShape(Rectangle())
      }.help(ranking == .cpu ? "Hide CPU consumers" : "Show top CPU consumers")
      Divider()
      if ranking == .cpu {
        consumers(.cpu).padding(.vertical, 10)
        Divider()
      }
      row("cube", "GPU", m.gpuText, "Device utilization", .pink, m.gpuTrend)
      Divider()
      memoryRow
      row(
        "network", "Network", "↓ " + Metrics.rate(m.down), "↑ " + Metrics.rate(m.up), .teal,
        m.netTrend)
      Divider()
      wifiRow
      HStack {
        icon("internaldrive", .orange)
        Text("Storage")
        Spacer()
        Text(m.diskText).fontWeight(.semibold)
      }.padding(.top, compact ? 10 : 16)
      if !compact, let free = m.free, let capacity = m.capacity, capacity > 0 {
        ProgressView(value: max(0, min(1, 1 - free / capacity))).tint(.orange).padding(.vertical, 7)
        HStack {
          Text(String(format: "%.0f GB used", capacity - free))
          Spacer()
          Text(String(format: "%.0f GB total", capacity))
        }.font(.caption).foregroundStyle(.secondary)
      }
      Divider().padding(.vertical, compact ? 10 : 16)
      HStack {
        icon("battery.75", .green)
        Text(m.batteryText).bold()
        if !compact && m.battery != nil { Text(m.power).foregroundStyle(.secondary) }
        Spacer()
        icon("thermometer.medium", m.thermal == "Normal" ? .green : .orange)
        Text(m.thermal)
      }.help("Power and thermal status")
      Divider().padding(.vertical, 12)
      HStack {
        Button(action: monitor) { Label("Activity Monitor", systemImage: "arrow.up.right.square") }
        Spacer()
        Button("Quit", action: quit)
      }.font(.system(size: 12)).foregroundStyle(.secondary)
    }.font(.system(size: 13)).monospacedDigit().buttonStyle(.plain)
      .padding(18)
  }
  private func detailRow(_ label: String, value: String) -> some View {
    HStack {
      Text(label).foregroundStyle(.secondary)
      Spacer()
      Text(value).fontWeight(.medium)
    }
  }

  private func consumers(_ metric: Ranking) -> some View {
    RankingView(
      metric: metric, rows: topRows, grouped: grouped,
      changeGrouping: changeGrouping, monitor: monitor)
  }

  private var pressureColor: Color {
    switch m.pressure {
    case "Normal": .green
    case "Elevated": .yellow
    case "Critical": .red
    default: .secondary
    }
  }

  private var memoryRow: some View {
    VStack(spacing: 8) {
      Button(action: toggleMemory) {
        VStack(spacing: 6) {
          HStack {
            icon("memorychip", .purple)
            Text("Memory").fontWeight(.medium)
            Spacer()
            Circle().fill(pressureColor).frame(width: 8, height: 8)
            Text(m.pressure).font(.caption)
              .accessibilityLabel("Memory pressure " + m.pressure)
            Image(systemName: memoryExpanded ? "chevron.up" : "chevron.down").font(.caption)
          }
          HStack {
            Text(m.memoryText).font(
              .system(size: compact ? 14 : 18, weight: .semibold, design: .rounded))
            Spacer()
            if !compact { Trend(values: m.memoryTrend, color: .purple).frame(height: 32) }
            if let fraction = m.memoryFraction {
              Text(fraction, format: .percent.precision(.fractionLength(0)))
                .fontWeight(.medium)
            }
          }
          if let fraction = m.memoryFraction {
            ProgressView(value: fraction).tint(.purple)
          }
        }.contentShape(Rectangle())
      }.help(memoryExpanded ? "Hide memory details" : "Show memory details")
      if memoryExpanded {
        VStack(spacing: 5) {
          detailRow("App Memory", value: MemoryBreakdown.format(m.memory?.app))
          detailRow("Wired Memory", value: MemoryBreakdown.format(m.memory?.wired))
          detailRow("Compressed", value: MemoryBreakdown.format(m.memory?.compressed))
          Divider()
          detailRow("Cached Files", value: MemoryBreakdown.format(m.memory?.cached))
            .help("Reclaimable cache, excluded from memory used")
          detailRow("Swap Used", value: MemoryBreakdown.format(m.swap))
            .help("Disk space used for swap")
        }.font(.system(size: 12))
        Button {
          toggleRanking(.memory)
        } label: {
          HStack {
            Text("Top memory consumers").fontWeight(.medium)
            Spacer()
            Image(systemName: ranking == .memory ? "chevron.up" : "chevron.down").font(.caption)
          }.contentShape(Rectangle())
        }
        if ranking == .memory { consumers(.memory) }
      }
    }.padding(.vertical, 10).overlay(alignment: .bottom) { Divider() }
  }

  private var wifiRow: some View {
    let reading = wifi.reading
    let color: Color =
      switch reading.rssi {
      case nil: .secondary
      case let value? where value >= -60: .green
      case let value? where value >= -70: .yellow
      case let value? where value >= -80: .orange
      default: .red
      }
    return VStack(spacing: 10) {
      Button(action: toggleWiFi) {
        HStack {
          icon(reading.rssi == nil ? "wifi.slash" : "wifi", color)
          Text("Wi-Fi")
          if compact { Spacer() }
          if let signal = reading.rssi {
            VStack(alignment: compact ? .trailing : .leading, spacing: 2) {
              Text("\(signal) dBm").fontWeight(.semibold)
              Text(reading.quality).font(.caption).foregroundStyle(.secondary)
            }
            if !compact {
              Spacer()
              Trend(values: wifi.values, color: color, range: -95 ... -30)
                .help("Last minute · −95 to −30 dBm")
            }
            Image(systemName: wifiExpanded ? "chevron.up" : "chevron.down").font(.caption)
          } else {
            Spacer()
            Text(reading.status).foregroundStyle(.secondary)
          }
        }.contentShape(Rectangle())
      }.disabled(reading.rssi == nil)
      if wifiExpanded && reading.rssi != nil {
        VStack(spacing: 5) {
          detailRow("Noise", value: reading.noise.map { "\($0) dBm" } ?? "—")
          detailRow("Signal-to-noise ratio", value: reading.snr.map { "\($0) dB" } ?? "—")
          detailRow("Channel", value: reading.channel.map(String.init) ?? "—")
          detailRow("Band", value: reading.band ?? "—")
          detailRow(
            "Transmit rate", value: reading.rate.map { String(format: "%.0f Mbps", $0) } ?? "—")
        }.font(.caption)
      }
    }.padding(.vertical, 10).overlay(alignment: .bottom) { Divider() }
  }
  func icon(_ symbol: String, _ color: Color) -> some View {
    Image(systemName: symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(color).frame(
      width: 20)
  }
  func row(
    _ symbol: String, _ name: String, _ value: String, _ detail: String, _ color: Color,
    _ values: [Double]
  ) -> some View {
    VStack(spacing: 0) {
      if compact {
        HStack {
          icon(symbol, color)
          Text(name)
          Spacer()
          Text(value).fontWeight(.semibold)
        }
        if name != "CPU" && name != "GPU" {
          HStack {
            Spacer()
            Text(detail).font(.caption).foregroundStyle(.secondary)
          }
        }
      } else {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              icon(symbol, color)
              Text(name).fontWeight(.medium)
            }
            Text(value).font(.system(size: 20, weight: .semibold, design: .rounded))
            Text(detail).font(.caption).foregroundStyle(.secondary)
          }
          Spacer()
          Trend(values: values, color: color)
        }
      }
    }.padding(.vertical, compact ? 10 : 8)
  }
}
