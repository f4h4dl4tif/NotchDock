import AppKit
import IOKit
import IOKit.ps
import CoreWLAN

// MARK: - Running apps / Space awareness

final class RunningApps: ObservableObject {
    static let shared = RunningApps()

    @Published private(set) var apps: [NSRunningApplication] = []
    @Published private(set) var spacePIDs: Set<pid_t> = []
    @Published private(set) var pinnedPaths: [String] = []

    private var bundleIDs: [String: String] = [:]
    private var timer: Timer?

    private init() {
        let nc = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
        ]
        for n in names { nc.addObserver(self, selector: #selector(changed), name: n, object: nil) }
        refresh()
        pinnedPaths = Self.nativeDockPinnedPaths()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refreshSpace()
            self?.refreshPinned()
        }
    }

    @objc private func changed() { refresh() }

    func refresh() {
        let new = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != getpid()
        }
        if new.map(\.processIdentifier) != apps.map(\.processIdentifier) { apps = new }
        refreshSpace()
    }

    private func refreshSpace() {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }
        var pids = Set<pid_t>()
        for w in list where (w[kCGWindowLayer as String] as? Int) == 0 {
            if let pid = w[kCGWindowOwnerPID as String] as? pid_t { pids.insert(pid) }
        }
        if pids != spacePIDs { spacePIDs = pids }
    }

    private func refreshPinned() {
        let p = Self.nativeDockPinnedPaths()
        if p != pinnedPaths { pinnedPaths = p }
    }

    private func bundleID(for path: String) -> String? {
        if let b = bundleIDs[path] { return b }
        let b = Bundle(path: path)?.bundleIdentifier
        bundleIDs[path] = b ?? ""
        return b
    }

    func runningApp(path: String) -> NSRunningApplication? {
        let bid = bundleID(for: path)
        return apps.first { app in
            if let bid, !bid.isEmpty, app.bundleIdentifier == bid { return true }
            return app.bundleURL?.path == path
        }
    }

    func isRunning(path: String) -> Bool { runningApp(path: path) != nil }

    var runningPaths: [String] { apps.compactMap { $0.bundleURL?.path } }

    var spacePaths: [String] {
        apps.filter { spacePIDs.contains($0.processIdentifier) }.compactMap { $0.bundleURL?.path }
    }

    /// Reads the apps pinned in the native macOS Dock.
    static func nativeDockPinnedPaths() -> [String] {
        guard let defaults = UserDefaults(suiteName: "com.apple.dock"),
              let arr = defaults.array(forKey: "persistent-apps") as? [[String: Any]] else { return [] }
        return arr.compactMap { entry -> String? in
            guard let tile = entry["tile-data"] as? [String: Any],
                  let file = tile["file-data"] as? [String: Any],
                  let s = file["_CFURLString"] as? String,
                  let url = URL(string: s) else { return nil }
            return url.path
        }
    }
}

// MARK: - System stats

struct BatteryInfo: Equatable {
    var percent: Double
    var charging: Bool
    var onAC: Bool
}

final class SystemMonitor: ObservableObject {
    static let shared = SystemMonitor()

    @Published var cpu: Double = 0
    @Published var ram: Double = 0
    @Published var ramUsedGB: Double = 0
    @Published var gpu: Double?
    @Published var battery: BatteryInfo?
    @Published var localIP: String?
    @Published var publicIP: String?
    @Published var wifiName: String?

    var wantsPublicIP = false { didSet { if wantsPublicIP && !oldValue { fetchPublicIP() } } }

    private var prevTicks: (user: Double, sys: Double, idle: Double, nice: Double)?
    private var timer: Timer?
    private var publicIPTimer: Timer?

    func start() {
        update()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.update() }
        publicIPTimer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            if self?.wantsPublicIP == true { self?.fetchPublicIP() }
        }
    }

    private func update() {
        cpu = cpuUsage()
        let (frac, used) = memoryUsage()
        ram = frac; ramUsedGB = used
        gpu = gpuUsage()
        battery = batteryInfo()
        let ip = Self.localIPAddress()
        if ip != localIP { localIP = ip }
        let ssid = CWWiFiClient.shared().interface()?.ssid()
        if ssid != wifiName { wifiName = ssid }
    }

    private func cpuUsage() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return cpu }
        let t = (user: Double(info.cpu_ticks.0), sys: Double(info.cpu_ticks.1),
                 idle: Double(info.cpu_ticks.2), nice: Double(info.cpu_ticks.3))
        defer { prevTicks = t }
        guard let p = prevTicks else { return 0 }
        let used = (t.user - p.user) + (t.sys - p.sys) + (t.nice - p.nice)
        let total = used + (t.idle - p.idle)
        return total > 0 ? min(1, max(0, used / total)) : 0
    }

    private func memoryUsage() -> (Double, Double) {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (ram, ramUsedGB) }
        let page = Double(vm_kernel_page_size)
        let appPages = Double(stats.internal_page_count) - Double(stats.purgeable_count)
        let used = (appPages + Double(stats.wire_count) + Double(stats.compressor_page_count)) * page
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        return (min(1, max(0, used / total)), used / 1_073_741_824)
    }

    private func gpuUsage() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            defer { IOObjectRelease(entry); entry = IOIteratorNext(iterator) }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(entry, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any],
                  let perf = dict["PerformanceStatistics"] as? [String: Any] else { continue }
            if let util = perf["Device Utilization %"] as? NSNumber { return util.doubleValue / 100 }
            if let util = perf["GPU Activity(%)"] as? NSNumber { return util.doubleValue / 100 }
        }
        return nil
    }

    private func batteryInfo() -> BatteryInfo? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any],
                  (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = desc[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = desc[kIOPSMaxCapacityKey] as? Int ?? 100
            let charging = desc[kIOPSIsChargingKey] as? Bool ?? false
            let onAC = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            return BatteryInfo(percent: max > 0 ? Double(cur) / Double(max) : 0, charging: charging, onAC: onAC)
        }
        return nil
    }

    static func localIPAddress() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        var fallback: String?
        while let p = ptr {
            defer { ptr = p.pointee.ifa_next }
            guard let sa = p.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(p.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            let addr = String(cString: host)
            let name = String(cString: p.pointee.ifa_name)
            if name.hasPrefix("en") { return addr }
            if fallback == nil { fallback = addr }
        }
        return fallback
    }

    func fetchPublicIP() {
        guard let url = URL(string: "https://api.ipify.org") else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let s = String(data: data, encoding: .utf8) else { return }
            DispatchQueue.main.async { self?.publicIP = s.trimmingCharacters(in: .whitespacesAndNewlines) }
        }.resume()
    }
}
