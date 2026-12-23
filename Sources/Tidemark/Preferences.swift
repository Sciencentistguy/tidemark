import Foundation
import Observation
import TidemarkCore

@MainActor @Observable
final class Preferences {
    private static let key = "settings"

    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) { defaults?.set(data, forKey: Self.key) }
            onChange?(oldValue)
        }
    }

    @ObservationIgnored var onChange: ((_ old: AppSettings) -> Void)?
    @ObservationIgnored private let defaults: UserDefaults?

    /// Pass `nil` to use the default settings and never save them.
    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        settings = defaults?.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(AppSettings.self, from: $0) } ?? AppSettings()
    }
}
