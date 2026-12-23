import Foundation
import TidemarkCore
import UserNotifications

@MainActor
final class AlertNotifier {
    private var evaluator = AlertEvaluator()
    private var hasRequestedAuthorisation = false
    /// UserNotifications crashes in a process that has no bundle, such as one started by `swift run`.
    private let isAvailable = Bundle.main.bundleIdentifier != nil

    func requestAuthorisationIfNeeded(for settings: AppSettings) {
        guard isAvailable, !hasRequestedAuthorisation, settings.alerts.contains(where: \.isEnabled) else { return }
        hasRequestedAuthorisation = true
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    func process(_ settings: AppSettings, snapshot: Snapshot) {
        for rule in evaluator.evaluate(settings.alerts, snapshot: snapshot, at: .now) where isAvailable {
            guard let value = rule.metric.value(in: snapshot) else { continue }
            let content = UNMutableNotificationContent()
            content.title = rule.metric.title
            content.body = "Now \(rule.metric.describe(value, unit: settings.temperatureUnit))."
            content.sound = .default
            let request = UNNotificationRequest(identifier: rule.id.uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }
}

extension AlertMetric {
    func describe(_ value: Double, unit: TemperatureUnit) -> String {
        self == .temperature ? Format.temperature(value, unit: unit) : Format.percent(value / 100)
    }
}
