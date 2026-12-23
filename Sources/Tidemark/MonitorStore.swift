import Foundation
import Observation
import TidemarkCore

enum Metric: Hashable {
    case cpuUser, cpuSystem, cpuTotal, gpu, memoryPressure
    case diskRead, diskWrite, networkDown, networkUp
    case temperature, power, charge
}

@MainActor @Observable
final class MonitorStore {
    private(set) var snapshot = Snapshot()
    private(set) var histories: [Metric: MetricHistory] = [:]
    private(set) var processes: [ProcessUsage] = []
    private(set) var lastUpdate = Date.now

    /// The monitor whose dropdown is open.
    var openMonitor: Monitor? {
        didSet { if openMonitor != oldValue { restartProcessSampling() } }
    }

    @ObservationIgnored var onUpdate: (() -> Void)?
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let sampler = SystemSampler()
    @ObservationIgnored private var samplingTask: Task<Void, Never>?
    @ObservationIgnored private var processTask: Task<Void, Never>?

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func start() {
        samplingTask = Task { [weak self] in
            // CPU usage and rates need two readings, so take the first pair quickly.
            await self?.update()
            try? await Task.sleep(for: .milliseconds(500))
            while !Task.isCancelled, let interval = self?.preferences.settings.updateInterval {
                await self?.update()
                try? await Task.sleep(for: .seconds(interval), tolerance: .seconds(interval / 10))
            }
        }
    }

    func points(_ metric: Metric, in range: HistoryRange) -> [MetricHistory.Point] {
        histories[metric]?.points(in: range, until: lastUpdate) ?? []
    }

    func update() async {
        let settings = preferences.settings
        let alerting = settings.alerts.filter(\.isEnabled).map(\.metric.monitor)
        let monitors = settings.enabledMonitors.union(alerting).union(openMonitor.map { [$0] } ?? [])
        let snapshot = await sampler.sample(monitors)
        self.snapshot = snapshot
        lastUpdate = .now
        record(snapshot, at: lastUpdate)
        onUpdate?()
    }

    private func record(_ snapshot: Snapshot, at date: Date) {
        let values: [Metric: Double?] = [
            .cpuUser: snapshot.cpu?.user,
            .cpuSystem: snapshot.cpu?.system,
            .cpuTotal: snapshot.cpu?.total,
            .gpu: snapshot.gpu?.usage,
            .memoryPressure: snapshot.memory?.pressure,
            .diskRead: snapshot.disk?.readRate,
            .diskWrite: snapshot.disk?.writeRate,
            .networkDown: snapshot.network?.downloadRate,
            .networkUp: snapshot.network?.uploadRate,
            .temperature: snapshot.sensors?.headlineTemperature,
            .power: snapshot.sensors?.systemPower,
            .charge: snapshot.battery?.charge,
        ]
        for case let (metric, value?) in values {
            histories[metric, default: MetricHistory()].append(value, at: date)
        }
    }

    private func restartProcessSampling() {
        processTask?.cancel()
        processes = []
        let order: ProcessUsage.Order
        switch openMonitor {
        case .cpu: order = .cpu
        case .memory: order = .memory
        default: return
        }
        processTask = Task { [weak self] in
            while !Task.isCancelled {
                let busiest = try? await ProcessUsage.busiest(by: order, count: 5)
                guard !Task.isCancelled else { return }
                if let busiest { self?.processes = busiest }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}
