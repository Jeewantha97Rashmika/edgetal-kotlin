import Darwin
import Flutter
import UIKit

/// Native side of the `edgetal/resource_monitor` channel on iOS — mirrors
/// `ResourceMonitorChannel.kt`'s contract so the Dart `ResourceProfiler` gets
/// the same sample shape on both platforms. Only public, no-entitlement APIs
/// are used; metrics iOS genuinely doesn't expose (battery current/charge
/// counter in mAh) are simply left out of the map, which the Dart side
/// already defaults to 0 for.
final class ResourceMonitorChannel {
    private var lastCpuTimeMs: Double?
    private var lastWallTimeMs: Double?

    func register(messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "edgetal/resource_monitor", binaryMessenger: messenger)
        UIDevice.current.isBatteryMonitoringEnabled = true
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return }
            switch call.method {
            case "sample":
                result(self.sample())
            case "reset":
                self.lastCpuTimeMs = nil
                self.lastWallTimeMs = nil
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private func sample() -> [String: Any] {
        let device = UIDevice.current
        let batteryPct = device.batteryLevel >= 0 ? Int(device.batteryLevel * 100) : 0
        let charging = device.batteryState == .charging || device.batteryState == .full

        return [
            "memPssMb": residentMemoryMb(),
            "memAvailMb": Double(os_proc_available_memory()) / (1024.0 * 1024.0),
            "memTotalMb": Double(ProcessInfo.processInfo.physicalMemory) / (1024.0 * 1024.0),
            "lowMemory": false,
            "batteryPct": batteryPct,
            "charging": charging,
            "cpuAppPct": computeCpuPercent(),
            "thermalStatus": thermalStatusLabel(ProcessInfo.processInfo.thermalState),
            "manufacturer": "Apple",
            "model": deviceModelIdentifier(),
        ]
    }

    /// Resident memory footprint for this process, via `task_info`'s
    /// `phys_footprint` — the same figure Xcode's memory gauge reports,
    /// closest iOS equivalent to Android's per-process PSS.
    private func residentMemoryMb() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / (1024.0 * 1024.0)
    }

    /// Cumulative process CPU time (user+system) since the previous sample,
    /// normalised by core count — same delta-over-wall-time approach as the
    /// Android channel's `computeCpuPercent()`.
    private func computeCpuPercent() -> Double {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        let cpuTimeMs =
            (Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000.0) * 1000.0 +
            (Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000.0) * 1000.0
        let wallTimeMs = Date().timeIntervalSince1970 * 1000.0

        let prevCpu = lastCpuTimeMs
        let prevWall = lastWallTimeMs
        lastCpuTimeMs = cpuTimeMs
        lastWallTimeMs = wallTimeMs

        guard let pc = prevCpu, let pw = prevWall else { return 0 }
        let wallDelta = wallTimeMs - pw
        guard wallDelta > 0 else { return 0 }
        let cpuDelta = cpuTimeMs - pc
        let cores = max(ProcessInfo.processInfo.activeProcessorCount, 1)
        return (cpuDelta / wallDelta / Double(cores)) * 100.0
    }

    /// iOS exposes 4 thermal levels (vs. Android's 7) — mapped onto the same
    /// ordering the Dart side uses to decide "throttled".
    private func thermalStatusLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "NONE"
        case .fair: return "LIGHT"
        case .serious: return "MODERATE"
        case .critical: return "SEVERE"
        @unknown default: return "UNKNOWN"
        }
    }

    private func deviceModelIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineMirror = Mirror(reflecting: systemInfo.machine)
        return machineMirror.children.reduce(into: "") { identifier, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            identifier += String(UnicodeScalar(UInt8(value)))
        }
    }
}
