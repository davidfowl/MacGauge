import CoreWLAN

struct WiFiReading: Sendable {
  var status = "Unavailable"
  var rssi: Int?
  var noise: Int?
  var channel: Int?
  var band: String?
  var rate: Double?

  var snr: Int? {
    guard let rssi, let noise else { return nil }
    return rssi - noise
  }

  var quality: String {
    guard let rssi else { return status }
    switch rssi {
    case (-50)...: return "Excellent"
    case (-60)...: return "Good"
    case (-70)...: return "Fair"
    case (-80)...: return "Weak"
    default: return "Poor"
    }
  }

  static func read(details: Bool = true) -> Self {
    guard let wifi = CWWiFiClient.shared().interface() else { return Self() }
    guard wifi.powerOn() else { return Self(status: "Off") }
    let signal = wifi.rssiValue()
    guard signal < 0 else { return Self(status: "No reading") }
    guard details else { return Self(rssi: signal) }
    let noise = wifi.noiseMeasurement()
    let channel = wifi.wlanChannel()
    let rate = wifi.transmitRate()
    let band: String?
    switch channel?.channelBand {
    case .band2GHz: band = "2.4 GHz"
    case .band5GHz: band = "5 GHz"
    case .band6GHz: band = "6 GHz"
    default: band = nil
    }
    return Self(
      rssi: signal, noise: noise < 0 ? noise : nil,
      channel: channel?.channelNumber, band: band, rate: rate > 0 ? rate : nil)
  }
}

struct WiFiHistory {
  private(set) var reading = WiFiReading()
  private(set) var values = [Double]()
  private var lastTime: TimeInterval?

  mutating func updateDetails(_ next: WiFiReading) {
    reading = next
  }

  mutating func record(_ next: WiFiReading, at time: TimeInterval, keepingDetails: Bool = false) {
    if keepingDetails, next.rssi != nil, reading.rssi != nil {
      reading.rssi = next.rssi
    } else {
      reading = next
    }
    if let lastTime, time - lastTime > 6 { values.removeAll() }
    lastTime = time
    guard let signal = next.rssi else {
      values.removeAll()
      return
    }
    values = Array((values + [Double(signal)]).suffix(30))
  }
}
