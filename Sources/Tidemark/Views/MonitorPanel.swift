import AppKit
import SwiftUI
import TidemarkCore

/// The dropdown for one menu bar item.
struct MonitorPanel: View {
    let monitor: Monitor
    let store: MonitorStore
    let preferences: Preferences
    let openSettings: () -> Void

    @ViewState private var range = HistoryRange.live

    private var settings: AppSettings { preferences.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            content
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 300)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Label { Text(monitor.title) } icon: { MonitorImage(monitor: monitor) }.font(.headline)
            Spacer()
            if let headline {
                Text(headline).font(.title2.weight(.semibold)).monospacedDigit()
            }
        }
    }

    private var footer: some View {
        HStack {
            if monitor != .clock {
                Button("Activity Monitor", systemImage: "waveform.path.ecg") {
                    NSWorkspace.shared.open(URL(filePath: "/System/Applications/Utilities/Activity Monitor.app"))
                }
            }
            Spacer()
            Button("Settings", systemImage: "gearshape", action: openSettings).labelStyle(.iconOnly).help("Settings")
            Button("Quit Tidemark", systemImage: "power") { NSApp.terminate(nil) }
                .labelStyle(.iconOnly).help("Quit Tidemark")
        }
        .buttonStyle(.borderless)
    }

    private var headline: String? {
        let snapshot = store.snapshot
        return switch monitor {
        case .cpu: snapshot.cpu.map { Format.percent($0.total) }
        case .gpu: snapshot.gpu.map { Format.percent($0.usage) }
        case .memory: snapshot.memory?.pressure.map(Format.percent)
        case .sensors: snapshot.sensors?.headlineTemperature.map(temperature)
        case .battery: snapshot.battery.map { Format.percent($0.charge) }
        case .disk, .network, .clock: nil
        }
    }

    @ViewBuilder
    private var content: some View {
        let snapshot = store.snapshot
        switch monitor {
        case .cpu: if let cpu = snapshot.cpu { cpuContent(cpu) } else { unavailable }
        case .gpu: if let gpu = snapshot.gpu { gpuContent(gpu) } else { unavailable }
        case .memory: if let memory = snapshot.memory { memoryContent(memory) } else { unavailable }
        case .disk: if let disk = snapshot.disk { diskContent(disk) } else { unavailable }
        case .network: if let network = snapshot.network { networkContent(network) } else { unavailable }
        case .sensors: if let sensors = snapshot.sensors { sensorContent(sensors) } else { unavailable }
        case .battery: if let battery = snapshot.battery { batteryContent(battery) } else { unavailable }
        case .clock: ClockContent(worldClocks: settings.worldClocks)
        }
    }

    private var unavailable: some View {
        Text("No data available").foregroundStyle(.secondary).frame(maxWidth: .infinity)
    }

    private func chart(
        _ series: [(name: String, metric: Metric)], maximum: Double? = nil, format: @escaping (Double) -> String
    ) -> some View {
        VStack(spacing: 6) {
            plot(series, maximum: maximum, format: format)
            rangePicker
        }
    }

    private func plot(
        _ series: [(name: String, metric: Metric)], maximum: Double? = nil, format: @escaping (Double) -> String
    ) -> some View {
        HistoryChart(
            series: zip(series, [Theme.first, Theme.second]).map { series, color in
                ChartSeries(name: series.name, color: color, points: store.points(series.metric, in: range))
            },
            range: range, end: store.lastUpdate, maximum: maximum, format: format
        )
    }

    private var rangePicker: some View {
        Picker("Range", selection: $range) {
            ForEach(HistoryRange.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
    }

    @ViewBuilder
    private func cpuContent(_ cpu: CPUSample) -> some View {
        chart([("User", .cpuUser), ("System", .cpuSystem)], maximum: 1, format: Format.percent)
        PanelSection(title: "Cores") { CoreBars(cores: cpu.cores) }
        ProcessList(processes: store.processes) { Format.percent($0.cpu) }
        PanelSection(title: "System") {
            ValueRow(
                label: "Load average",
                value: cpu.loadAverages.map { String(format: "%.2f", $0) }.joined(separator: "  ")
            )
            ValueRow(label: "Uptime", value: Format.duration(cpu.uptime))
        }
    }

    @ViewBuilder
    private func gpuContent(_ gpu: GPUSample) -> some View {
        chart([("Usage", .gpu)], maximum: 1, format: Format.percent)
        VStack(spacing: 6) {
            if let renderer = gpu.renderer { ValueRow(label: "Renderer", value: Format.percent(renderer)) }
            if let tiler = gpu.tiler { ValueRow(label: "Tiler", value: Format.percent(tiler)) }
            if let memory = gpu.memoryInUse { ValueRow(label: "Memory in use", value: Format.memory(memory)) }
        }
    }

    @ViewBuilder
    private func memoryContent(_ memory: MemorySample) -> some View {
        PanelSection(title: "Pressure: \(memory.pressureLevel.rawValue.lowercased())") {
            plot([("Pressure", .memoryPressure)], maximum: 1, format: Format.percent)
        }
        let physical = Double(memory.physical)
        PanelSection(title: "Utilised: \(Format.memory(memory.used)) of \(Format.memory(memory.physical))") {
            chart([("Utilised", .memoryUsed)], maximum: 1, format: Format.percent)
            Meter(segments: [
                .init(fraction: Double(memory.app) / physical, color: Theme.first),
                .init(fraction: Double(memory.wired) / physical, color: Theme.second),
                .init(fraction: Double(memory.compressed) / physical, color: Theme.third),
            ])
            ValueRow(label: "App", value: Format.memory(memory.app), color: Theme.first)
            ValueRow(label: "Wired", value: Format.memory(memory.wired), color: Theme.second)
            ValueRow(label: "Compressed", value: Format.memory(memory.compressed), color: Theme.third)
            ValueRow(label: "Cached files", value: Format.memory(memory.cached))
            ValueRow(label: "Free", value: Format.memory(memory.free))
            ValueRow(label: "Swap utilised", value: Format.memory(memory.swapUsed))
        }
        ProcessList(processes: store.processes) { Format.memory($0.memory) }
    }

    @ViewBuilder
    private func diskContent(_ disk: DiskSample) -> some View {
        chart([("Read", .diskRead), ("Write", .diskWrite)]) { Format.rate($0) }
        VStack(spacing: 6) {
            ValueRow(label: "Read", value: Format.rate(disk.readRate), color: Theme.first)
            ValueRow(label: "Write", value: Format.rate(disk.writeRate), color: Theme.second)
        }
        PanelSection(title: "Volumes") {
            ForEach(disk.volumes) { volume in
                VStack(spacing: 4) {
                    ValueRow(label: volume.name, value: "\(Format.storage(volume.available)) free")
                    Meter(volume.usedFraction, color: volume.usedFraction > 0.9 ? Theme.critical : Theme.first)
                }
                .help("\(Format.percent(volume.usedFraction)) of \(Format.storage(volume.capacity)) utilised")
            }
        }
    }

    @ViewBuilder
    private func networkContent(_ network: NetworkSample) -> some View {
        let rate = { Format.rate($0, inBits: settings.networkRatesInBits) }
        chart([("Download", .networkDown), ("Upload", .networkUp)], format: rate)
        VStack(spacing: 6) {
            ValueRow(label: "Download", value: rate(network.downloadRate), color: Theme.first)
            ValueRow(label: "Upload", value: rate(network.uploadRate), color: Theme.second)
        }
        ForEach(network.interfaces) { interface in
            PanelSection(title: "\(interface.name) (\(interface.id))\(interface.isPrimary ? ", primary" : "")") {
                ForEach(interface.addresses, id: \.self) { address in
                    Text(address).font(.callout.monospaced()).textSelection(.enabled).lineLimit(1).minimumScaleFactor(0.7)
                }
                ValueRow(
                    label: "Since start-up",
                    value: "↓ \(Format.storage(Int64(clamping: interface.received)))  ↑ \(Format.storage(Int64(clamping: interface.sent)))"
                )
            }
        }
        if network.interfaces.isEmpty { Text("Not connected").foregroundStyle(.secondary) }
    }

    @ViewBuilder
    private func sensorContent(_ sensors: SensorSample) -> some View {
        if !sensors.temperatures.isEmpty {
            chart([("Temperature", .temperature)], maximum: 110, format: temperature)
            PanelSection(title: "Temperatures (average, hottest)") {
                ForEach(sensors.temperatures) { reading in
                    ValueRow(
                        label: reading.group.rawValue,
                        value: "\(temperature(reading.average))  \(temperature(reading.maximum))"
                    )
                }
            }
        }
        if !sensors.fans.isEmpty {
            PanelSection(title: "Fans") {
                ForEach(sensors.fans) { fan in
                    let speed = fan.speed < 1 ? "Off" : "\(Int(fan.speed)) rpm"
                    VStack(spacing: 4) {
                        ValueRow(label: "Fan \(fan.id + 1)", value: speed)
                        Meter(fan.maximum > 0 ? fan.speed / fan.maximum : 0)
                    }
                }
            }
        }
        if let power = sensors.systemPower {
            PanelSection(title: "Power") { ValueRow(label: "Whole system", value: Format.watts(power)) }
        }
    }

    @ViewBuilder
    private func batteryContent(_ battery: BatterySample) -> some View {
        chart([("Charge", .charge)], maximum: 1, format: Format.percent)
        VStack(spacing: 6) {
            ValueRow(
                label: "Status",
                value: battery.isCharging ? "Charging" : battery.isOnMains ? "Plugged in, not charging" : "On battery"
            )
            if let remaining = battery.timeRemaining {
                ValueRow(label: battery.isCharging ? "Time to full" : "Time remaining", value: Format.duration(remaining))
            }
            if let power = battery.power { ValueRow(label: "Battery power", value: Format.watts(power)) }
            if let health = battery.health { ValueRow(label: "Maximum capacity", value: Format.percent(health)) }
            if let cycles = battery.cycleCount { ValueRow(label: "Cycle count", value: String(cycles)) }
        }
    }

    private func temperature(_ celsius: Double) -> String {
        Format.temperature(celsius, unit: settings.temperatureUnit)
    }
}
