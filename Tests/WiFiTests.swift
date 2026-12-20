import Foundation

@main struct WiFiTests {
  static func main() {
    for (signal, quality) in [
      (-50, "Excellent"), (-51, "Good"), (-60, "Good"), (-61, "Fair"), (-70, "Fair"), (-71, "Weak"),
      (-80, "Weak"), (-81, "Poor"),
    ] {
      precondition(WiFiReading(rssi: signal).quality == quality)
    }
    let reading = WiFiReading(rssi: -55, noise: -90)
    precondition(reading.snr == 35)
    precondition(WiFiReading(rssi: -55).snr == nil)
    var history = WiFiHistory()
    for i in 0...30 { history.record(WiFiReading(rssi: -80 + i), at: Double(i * 2)) }
    precondition(history.values.count == 30 && history.values.first == -79)
    history.record(reading, at: 80)
    precondition(history.values == [-55])
    history.record(WiFiReading(status: "Off"), at: 82)
    precondition(history.values.isEmpty && history.reading.quality == "Off")
    history.record(reading, at: 84)
    history.record(WiFiReading(), at: 86)
    precondition(history.values.isEmpty && history.reading.quality == "Unavailable")
    print("Wi-Fi checks passed")
  }
}
