import Foundation

@main struct MemoryTests {
  static func main() {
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
    precondition(m.memoryFraction == nil && m.memoryText == "—")
    precondition(m.pressure == "Unknown" && MemoryBreakdown.format(m.swap) == "—")
    let memory = MemoryBreakdown(vm, pageSize: 16384)
    m.memory = memory
    precondition(memory.app == 48 && memory.cached == 18)
    precondition(memory.wired == 7 && memory.compressed == 10)
    precondition(m.used == 65 && (m.memoryFraction! * 100).rounded() == 68)
    precondition(MemoryBreakdown.format(0) == "0.0 GB")
    precondition(MemoryBreakdown.format(1.0 / 1024) == "1.0 MB")
    vm.internal_page_count = 0
    precondition(MemoryBreakdown(vm, pageSize: 4096).app == 0)
    print("Memory checks passed")
  }
}
