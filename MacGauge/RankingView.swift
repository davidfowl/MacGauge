import SwiftUI

struct RankingView: View {
  let metric: Ranking
  let rows: [ProcessUsage.Row]?
  let grouped: Bool
  let changeGrouping: (Bool) -> Void
  let monitor: () -> Void

  private static let icons: NSCache<NSString, NSImage> = {
    let cache = NSCache<NSString, NSImage>()
    cache.countLimit = 48
    return cache
  }()

  private func icon(for path: String) -> NSImage {
    if let image = Self.icons.object(forKey: path as NSString) { return image }
    let image = NSWorkspace.shared.icon(forFile: path)
    Self.icons.setObject(image, forKey: path as NSString)
    return image
  }

  var body: some View {
    VStack(spacing: 8) {
      Picker("Show", selection: Binding(get: { grouped }, set: { changeGrouping($0) })) {
        Text("Apps").tag(true)
        Text("Processes").tag(false)
      }.pickerStyle(.segmented).labelsHidden()
      if let rows {
        if rows.isEmpty {
          Text("No readable processes").foregroundStyle(.secondary)
        }
        ForEach(rows) { row in
          HStack(spacing: 6) {
            if let path = row.bundlePath {
              Image(nsImage: icon(for: path)).resizable().frame(
                width: 16, height: 16)
            } else {
              Image(systemName: "terminal").foregroundStyle(.secondary).frame(width: 16)
            }
            Text(row.name).lineLimit(1).truncationMode(.middle).help(row.name)
            if let pid = row.pid {
              Text("PID \(String(pid))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(
              metric == .cpu
                ? String(format: "%.1f%%", row.value)
                : MemoryBreakdown.format(row.value / 1_073_741_824)
            )
            .fontWeight(.medium).fixedSize()
          }
        }
      } else {
        Text("Measuring \(metric.rawValue)…").foregroundStyle(.secondary)
      }
      HStack {
        Text(metric == .cpu ? "100% = 1 core" : "Physical footprint").foregroundStyle(.secondary)
        Spacer()
        Button(action: monitor) {
          Label("Activity Monitor", systemImage: "arrow.up.right.square")
        }.foregroundStyle(.blue)
      }.font(.caption)
    }.font(.system(size: 12))
  }
}
