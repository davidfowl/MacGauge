import Foundation
import Testing

@testable import MacGauge

struct WiFiTests {
  @Test func signalQualityAndHistory() {
    for (signal, quality) in [
      (-50, "Excellent"), (-51, "Good"), (-60, "Good"), (-61, "Fair"), (-70, "Fair"), (-71, "Weak"),
      (-80, "Weak"), (-81, "Poor"),
    ] {
      #expect(WiFiReading(rssi: signal).quality == quality)
    }
    let reading = WiFiReading(rssi: -55, noise: -90)
    #expect(reading.snr == 35)
    #expect(WiFiReading(rssi: -55).snr == nil)
    var history = WiFiHistory()
    for i in 0...30 { history.record(WiFiReading(rssi: -80 + i), at: Double(i * 2)) }
    #expect(history.values.count == 30 && history.values.first == -79)
    history.record(reading, at: 80)
    #expect(history.values == [-55])
    history.record(WiFiReading(status: "Off"), at: 82)
    #expect(history.values.isEmpty && history.reading.quality == "Off")
    history.record(reading, at: 84)
    history.record(WiFiReading(), at: 86)
    #expect(history.values.isEmpty && history.reading.quality == "Unavailable")
  }

  @Test func staleSignalReadKeepsDetails() {
    var history = WiFiHistory()
    history.record(WiFiReading(rssi: -55, noise: -90, channel: 44), at: 0)
    history.record(WiFiReading(rssi: -60), at: 2, keepingDetails: true)
    #expect(history.reading.rssi == -60 && history.reading.channel == 44)
    #expect(history.values == [-55, -60])
    history.record(WiFiReading(status: "Off"), at: 4, keepingDetails: true)
    #expect(history.reading.status == "Off" && history.reading.channel == nil)
  }
}
