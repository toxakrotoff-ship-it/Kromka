import SwiftUI

struct Stats {
    var battery: Battery?
    var cpu: Int?
    var ram: Double?
    var free: Int?
    var availableRatio: Double?
    var history = UsageHistory()
    private var last: [UInt32]?

    mutating func sample(time: TimeInterval) {
        cpu = nil
        ram = nil
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        if ok == KERN_SUCCESS {
            let t = info.cpu_ticks
            let current = [t.0, t.1, t.2, t.3]
            if let last {
                let d = zip(current, last).map { Double($0 &- $1) }
                let total = d.reduce(0, +)
                if total > 0 { cpu = Int((100 * (1 - d[Int(CPU_STATE_IDLE)] / total)).rounded()) }
            }
            last = current
        }
        var vm = vm_statistics64_data_t()
        var size = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
        let result = withUnsafeMutablePointer(to: &vm) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &size)
            }
        }
        if result == KERN_SUCCESS {
            let pages = Double(vm.active_count) + Double(vm.wire_count) + Double(vm.compressor_page_count)
            ram = pages * Double(vm_kernel_page_size) / 1_073_741_824
        }
        if let cpu, let ram {
            history.append(time: time, cpu: Double(cpu), ram: ram)
        }
    }

    mutating func updateDisk() {
        if let volume = try? FileManager.default.homeDirectoryForCurrentUser
            .resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey]),
            let bytes = volume.volumeAvailableCapacity, let total = volume.volumeTotalCapacity, total > 0
        {
            free = bytes / 1_073_741_824
            availableRatio = min(1, max(0, Double(bytes) / Double(total)))
        }
    }
}

@MainActor final class Metrics: ObservableObject {
    @Published var value = Stats()
}
