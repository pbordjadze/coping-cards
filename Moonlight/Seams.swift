import Foundation

// What Paint by Moonlight's painting code asks of the app it is in, answered for this one.

extension Bundle { nonisolated static var era: Bundle { .main } }
extension UserDefaults { nonisolated static var era: UserDefaults { .standard } }

nonisolated enum EraSeam { static let logPrefix = "painting." }

/// Its settings. Nothing here changes them, so they are the ones it starts with.
nonisolated enum SettingsKey {
    static let haptics = "painting.haptics", sounds = "painting.sounds", sky = "painting.sky", lineWeight = "painting.lineWeight"
}
nonisolated enum SettingsDefault { static let haptics = true, sounds = true, autoAdvance = true }

/// Its own testing tools, which stay there.
nonisolated enum DemoMode { static let tracesPaper = false }
nonisolated enum TourLog {
    static let isOn = false
    static func trace(_ kind: String, _ format: String, _ arguments: any CVarArg...) {}
}
