import Foundation
import AppKit

/// Holds live state (timers etc.) for widgets, keyed by item id, so it survives view rebuilds.
final class WidgetRuntime {
    static let shared = WidgetRuntime()
    private var pomodoros: [UUID: PomodoroModel] = [:]
    private var metronomes: [UUID: MetronomeModel] = [:]
    private var stripes: [UUID: StripeModel] = [:]

    func pomodoro(for item: DockItem) -> PomodoroModel {
        if let m = pomodoros[item.id] { return m }
        let m = PomodoroModel(); m.configure(item: item); pomodoros[item.id] = m; return m
    }

    func metronome(for item: DockItem) -> MetronomeModel {
        if let m = metronomes[item.id] { return m }
        let m = MetronomeModel(); metronomes[item.id] = m; return m
    }

    func stripe(for item: DockItem) -> StripeModel {
        if let m = stripes[item.id] { return m }
        let m = StripeModel(itemID: item.id); stripes[item.id] = m; return m
    }
}

final class PomodoroModel: ObservableObject {
    @Published var remaining: TimeInterval = 25 * 60
    @Published var running = false
    @Published var isBreak = false
    private var work: TimeInterval = 25 * 60
    private var brk: TimeInterval = 5 * 60
    private var timer: Timer?
    private var endDate: Date?

    func configure(item: DockItem) {
        let w = (Double(item.options["work"] ?? "25") ?? 25) * 60
        let b = (Double(item.options["break"] ?? "5") ?? 5) * 60
        let changed = w != work || b != brk
        work = w; brk = b
        if changed && !running { remaining = isBreak ? brk : work }
    }

    var total: TimeInterval { isBreak ? brk : work }
    var progress: CGFloat { total > 0 ? CGFloat(1 - remaining / total) : 0 }
    var timeString: String {
        let s = Int(remaining.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    func toggle() { running ? pause() : start() }

    func start() {
        running = true
        endDate = Date().addingTimeInterval(remaining)
        timer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func pause() {
        running = false
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        pause()
        isBreak = false
        remaining = work
    }

    func skip() {
        let wasRunning = running
        pause()
        isBreak.toggle()
        remaining = total
        if wasRunning { start() }
    }

    private func tick() {
        guard let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining <= 0 {
            NSSound(named: "Glass")?.play()
            isBreak.toggle()
            remaining = total
            self.endDate = Date().addingTimeInterval(remaining)
        }
    }
}

final class MetronomeModel: ObservableObject {
    @Published var bpm = 120 { didSet { if running { schedule() } } }
    @Published var running = false
    @Published var beat = false
    private var timer: Timer?
    private var taps: [Date] = []
    private var count = 0

    func toggle() {
        running.toggle()
        if running { count = 0; schedule() } else { timer?.invalidate(); timer = nil; beat = false }
    }

    func tap() {
        let now = Date()
        taps = taps.filter { now.timeIntervalSince($0) < 3 } + [now]
        guard taps.count >= 2 else { return }
        let intervals = zip(taps.dropFirst(), taps).map { $0.timeIntervalSince($1) }
        let avg = intervals.reduce(0, +) / Double(intervals.count)
        if avg > 0 { bpm = min(300, max(30, Int((60 / avg).rounded()))) }
    }

    private func schedule() {
        timer?.invalidate()
        let t = Timer(timeInterval: 60.0 / Double(max(30, bpm)), repeats: true) { [weak self] _ in self?.click() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        click()
    }

    private func click() {
        let accent = count % 4 == 0
        count += 1
        let sound = NSSound(named: accent ? "Pop" : "Tink")?.copy() as? NSSound
        sound?.volume = accent ? 0.9 : 0.6
        sound?.play()
        beat = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.beat = false }
    }
}

final class StripeModel: ObservableObject {
    @Published var text = "—"
    @Published var subtitle = "Stripe"
    let itemID: UUID
    private var metric = "today"
    private var timer: Timer?

    init(itemID: UUID) { self.itemID = itemID }

    static func account(for id: UUID) -> String { "stripe-\(id.uuidString)" }

    func start(metric: String) {
        self.metric = metric
        refresh()
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.refresh() }
        }
    }

    func refresh() {
        guard let key = Keychain.get(account: Self.account(for: itemID)), !key.isEmpty else {
            text = "Add key"; subtitle = "Stripe"; return
        }
        subtitle = metric == "balance" ? "Balance" : "Today"
        var comps = URLComponents(string: metric == "balance" ? "https://api.stripe.com/v1/balance"
                                                              : "https://api.stripe.com/v1/balance_transactions")!
        if metric != "balance" {
            let start = Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970)
            comps.queryItems = [URLQueryItem(name: "created[gte]", value: String(start)),
                                URLQueryItem(name: "limit", value: "100")]
        }
        var req = URLRequest(url: comps.url!)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let metric = self.metric
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                DispatchQueue.main.async { self?.text = "Error" }
                return
            }
            var amount = 0, currency = "usd"
            if json["error"] != nil {
                DispatchQueue.main.async { self?.text = "Bad key" }
                return
            }
            if metric == "balance" {
                for k in ["available", "pending"] {
                    for e in (json[k] as? [[String: Any]]) ?? [] {
                        if let c = e["currency"] as? String { currency = c }
                        if (e["currency"] as? String) == currency { amount += e["amount"] as? Int ?? 0 }
                    }
                }
            } else {
                for e in (json["data"] as? [[String: Any]]) ?? [] {
                    let type = e["type"] as? String ?? ""
                    guard type == "charge" || type == "payment" else { continue }
                    if let c = e["currency"] as? String { currency = c }
                    amount += e["amount"] as? Int ?? 0
                }
            }
            let f = NumberFormatter()
            f.numberStyle = .currency
            f.currencyCode = currency.uppercased()
            f.maximumFractionDigits = amount >= 100_000 ? 0 : 2
            let s = f.string(from: NSNumber(value: Double(amount) / 100)) ?? "\(amount / 100)"
            DispatchQueue.main.async { self?.text = s }
        }.resume()
    }
}
