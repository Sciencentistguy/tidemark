import Foundation
import Testing
@testable import TidemarkCore

@Suite struct AppSettingsTests {
    private func decode(_ json: String) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    }

    @Test func roundTrips() throws {
        var settings = AppSettings()
        settings[.gpu].isEnabled = true
        settings.worldClocks = ["Asia/Tokyo"]
        settings.animatesDropdowns = false
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)) == settings)
    }

    @Test func unknownMonitorsAndMissingFieldsKeepTheRest() throws {
        let settings = try decode("""
        {"updateInterval": 5, "items": {"gpu": {"isEnabled": true}, "cpu": {"isEnabled": false}, "weather": {"isEnabled": true}}}
        """)
        #expect(settings.updateInterval == 5)
        #expect(settings.animatesDropdowns)
        #expect(settings[.gpu].isEnabled && settings[.gpu].showsIcon)
        #expect(!settings[.cpu].isEnabled)
        #expect(settings[.memory] == AppSettings()[.memory])
    }

    @Test func invalidValuesFallBackToDefaults() throws {
        #expect(try decode(#"{"updateInterval": "fast", "temperatureUnit": "Kelvin", "items": 3}"#) == AppSettings())
    }
}
