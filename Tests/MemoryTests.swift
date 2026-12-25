import Foundation
import Testing

@testable import MacGauge

struct MemoryTests {
  @Test func memoryAccounting() {
    var vm = vm_statistics64()
    let pages: UInt32 = 65536
    vm.internal_page_count = 50 * pages
    vm.purgeable_count = 2 * pages
    vm.external_page_count = 16 * pages
    vm.wire_count = 7 * pages
    vm.compressor_page_count = 10 * pages
    vm.total_uncompressed_pages_in_compressor = 30 * UInt64(pages)
    var m = Metrics()
    m.ram = 96
    #expect(m.memoryFraction == nil && m.memoryText == "—")
    #expect(m.pressure == "Unknown" && MemoryBreakdown.format(m.swap) == "—")
    let memory = MemoryBreakdown(vm, pageSize: 16384)
    m.memory = memory
    #expect(memory.app == 48 && memory.cached == 18)
    #expect(memory.wired == 7 && memory.compressed == 10)
    #expect(m.used == 65 && (m.memoryFraction! * 100).rounded() == 68)
    #expect(MemoryBreakdown.format(0) == "0.0 GB")
    #expect(MemoryBreakdown.format(1.0 / 1024) == "1.0 MB")
    vm.internal_page_count = 0
    #expect(MemoryBreakdown(vm, pageSize: 4096).app == 0)
  }
}

@Test func networkCounterResetIsNotTraffic() {
  #expect(Sampler.traffic(from: 100, to: 300) == 200)
  #expect(Sampler.traffic(from: .max - 99, to: 100) == 200)
  #expect(Sampler.traffic(from: 10_000_000, to: 0) == 0)
}
