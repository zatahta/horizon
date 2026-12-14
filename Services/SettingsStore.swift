import Foundation
import SwiftUI
import Combine

enum ReplayGainMode: String, Codable, CaseIterable, Sendable {
    case off
    case track
    case album

    var title: String {
        switch self {
        case .off: return "Off"
        case .track: return "Track"
        case .album: return "Album"
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    enum Keys {
        static let appearance = HorizonStorageKeys.appearance
        static let eqEnabled = "horizon.eqEnabled"
        static let eqGains = "horizon.eqGains"
        static let eqPreamp = "horizon.eqPreamp"
        static let eqPresetName = "horizon.eqPresetName"
        static let customEQPresets = "horizon.customEQPresets"
        static let playbackRate = "horizon.playbackRate"
        static let pitchSemitones = "horizon.pitchSemitones"
        static let balance = "horizon.balance"
        static let outputLevel = "horizon.outputLevel"
        static let skipInterval = "horizon.skipInterval"
        static let lockScreenSkipMode = "horizon.lockScreenSkipMode"
        static let privacyMode = "horizon.privacyMode"
        static let showPlayCount = "horizon.showPlayCount"
        static let showDuration = "horizon.showDuration"
        static let autoSearchLyrics = "horizon.autoSearchLyrics"
        static let keepScreenAwake = "horizon.keepScreenAwake"
        static let onTapBehavior = "horizon.onTapBehavior"
        static let avoidSameArtist = "horizon.avoidSameArtist"
        static let weightUnplayed = "horizon.weightUnplayed"
        static let importCopyMode = "horizon.importCopyMode"
        static let replayGainMode = "horizon.replayGainMode"
        static let replayGainFallback = "horizon.replayGainFallback"
        static let sleepTimerFade = "horizon.sleepTimerFade"
        static let lyricsFontSize = "horizon.lyricsFontSize"
        static let backupReminder = "horizon.backupReminder"
        static let lastBackupAt = "horizon.lastBackupAt"
    }

    private let defaults: UserDefaults

    @Published var appearance: HorizonAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }
    @Published var eqEnabled: Bool {
        didSet { defaults.set(eqEnabled, forKey: Keys.eqEnabled) }
    }
    @Published var eqGains: [Double] {
        didSet { defaults.set(eqGains, forKey: Keys.eqGains) }
    }
    @Published var eqPreamp: Double {
        didSet { defaults.set(eqPreamp, forKey: Keys.eqPreamp) }
    }
    @Published var selectedEQPresetName: String {
        didSet { defaults.set(selectedEQPresetName, forKey: Keys.eqPresetName) }
    }
    @Published var customEQPresets: [EQPreset] {
        didSet {
            if let data = try? JSONEncoder().encode(customEQPresets), let string = String(data: data, encoding: .utf8) {
                defaults.set(string, forKey: Keys.customEQPresets)
            }
        }
    }
    @Published var playbackRate: Double {
        didSet { defaults.set(playbackRate, forKey: Keys.playbackRate) }
    }
    @Published var pitchSemitones: Double {
        didSet { defaults.set(pitchSemitones, forKey: Keys.pitchSemitones) }
    }
    @Published var balance: Double {
        didSet { defaults.set(balance, forKey: Keys.balance) }
    }
    @Published var outputLevel: Double {
        didSet { defaults.set(outputLevel, forKey: Keys.outputLevel) }
    }
    @Published var skipInterval: Double {
        didSet { defaults.set(skipInterval, forKey: Keys.skipInterval) }
    }
    @Published var lockScreenSkipMode: Bool {
        didSet { defaults.set(lockScreenSkipMode, forKey: Keys.lockScreenSkipMode) }
    }
    @Published var privacyMode: Bool {
        didSet { defaults.set(privacyMode, forKey: Keys.privacyMode) }
    }
    @Published var showPlayCount: Bool {
        didSet { defaults.set(showPlayCount, forKey: Keys.showPlayCount) }
    }
    @Published var showDuration: Bool {
        didSet { defaults.set(showDuration, forKey: Keys.showDuration) }
    }
    @Published var autoSearchLyrics: Bool {
        didSet { defaults.set(autoSearchLyrics, forKey: Keys.autoSearchLyrics) }
    }
    @Published var keepScreenAwake: Bool {
        didSet { defaults.set(keepScreenAwake, forKey: Keys.keepScreenAwake) }
    }
    @Published var onTapBehavior: OnTapTrackBehavior {
        didSet { defaults.set(onTapBehavior.rawValue, forKey: Keys.onTapBehavior) }
    }
    @Published var avoidSameArtistInShuffle: Bool {
        didSet { defaults.set(avoidSameArtistInShuffle, forKey: Keys.avoidSameArtist) }
    }
    @Published var weightUnplayedInShuffle: Bool {
        didSet { defaults.set(weightUnplayedInShuffle, forKey: Keys.weightUnplayed) }
    }
    @Published var importCopyMode: Bool {
        didSet { defaults.set(importCopyMode, forKey: Keys.importCopyMode) }
    }
    @Published var replayGainMode: ReplayGainMode {
        didSet { defaults.set(replayGainMode.rawValue, forKey: Keys.replayGainMode) }
    }
    @Published var replayGainFallback: Double {
        didSet { defaults.set(replayGainFallback, forKey: Keys.replayGainFallback) }
    }
    @Published var sleepTimerFade: Bool {
        didSet { defaults.set(sleepTimerFade, forKey: Keys.sleepTimerFade) }
    }
    @Published var lyricsFontSize: Double {
        didSet { defaults.set(lyricsFontSize, forKey: Keys.lyricsFontSize) }
    }
    @Published var backupReminder: Bool {
        didSet { defaults.set(backupReminder, forKey: Keys.backupReminder) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let appearanceRaw = defaults.string(forKey: Keys.appearance) ?? HorizonAppearance.system.rawValue
        self.appearance = HorizonAppearance(rawValue: appearanceRaw) ?? .system
        self.eqEnabled = defaults.object(forKey: Keys.eqEnabled) as? Bool ?? false
        if let stored = defaults.array(forKey: Keys.eqGains) as? [Double], stored.count == 10 {
            self.eqGains = stored
        } else {
            self.eqGains = Array(repeating: 0, count: 10)
        }
        self.eqPreamp = defaults.object(forKey: Keys.eqPreamp) as? Double ?? 0
        self.selectedEQPresetName = defaults.string(forKey: Keys.eqPresetName) ?? "Flat"
        if let string = defaults.string(forKey: Keys.customEQPresets),
           let data = string.data(using: .utf8),
           let presets = try? JSONDecoder().decode([EQPreset].self, from: data) {
            self.customEQPresets = presets
        } else {
            self.customEQPresets = []
        }
        self.playbackRate = min(max(defaults.object(forKey: Keys.playbackRate) as? Double ?? 1.0, 0.5), 2.0)
        self.pitchSemitones = min(max(defaults.object(forKey: Keys.pitchSemitones) as? Double ?? 0.0, -12.0), 12.0)
        self.balance = min(max(defaults.object(forKey: Keys.balance) as? Double ?? 0.0, -1.0), 1.0)
        self.outputLevel = min(max(defaults.object(forKey: Keys.outputLevel) as? Double ?? 1.0, 0.05), 1.0)
        self.skipInterval = defaults.object(forKey: Keys.skipInterval) as? Double ?? 15.0
        self.lockScreenSkipMode = defaults.object(forKey: Keys.lockScreenSkipMode) as? Bool ?? false
        self.privacyMode = defaults.object(forKey: Keys.privacyMode) as? Bool ?? false
        self.showPlayCount = defaults.object(forKey: Keys.showPlayCount) as? Bool ?? true
        self.showDuration = defaults.object(forKey: Keys.showDuration) as? Bool ?? true
        self.autoSearchLyrics = defaults.object(forKey: Keys.autoSearchLyrics) as? Bool ?? false
        self.keepScreenAwake = defaults.object(forKey: Keys.keepScreenAwake) as? Bool ?? true
        let tapRaw = defaults.string(forKey: Keys.onTapBehavior) ?? OnTapTrackBehavior.replaceContext.rawValue
        self.onTapBehavior = OnTapTrackBehavior(rawValue: tapRaw) ?? .replaceContext
        self.avoidSameArtistInShuffle = defaults.object(forKey: Keys.avoidSameArtist) as? Bool ?? true
        self.weightUnplayedInShuffle = defaults.object(forKey: Keys.weightUnplayed) as? Bool ?? true
        self.importCopyMode = defaults.object(forKey: Keys.importCopyMode) as? Bool ?? true
        let rgRaw = defaults.string(forKey: Keys.replayGainMode) ?? ReplayGainMode.track.rawValue
        self.replayGainMode = ReplayGainMode(rawValue: rgRaw) ?? .track
        self.replayGainFallback = defaults.object(forKey: Keys.replayGainFallback) as? Double ?? 0
        self.sleepTimerFade = defaults.object(forKey: Keys.sleepTimerFade) as? Bool ?? true
        self.lyricsFontSize = defaults.object(forKey: Keys.lyricsFontSize) as? Double ?? 22
        self.backupReminder = defaults.object(forKey: Keys.backupReminder) as? Bool ?? true
    }

    var allEQPresets: [EQPreset] {
        EQPreset.builtIn + customEQPresets
    }

    func applyEQPreset(_ preset: EQPreset) {
        let normalized = preset.normalized()
        eqGains = normalized.gains.map(Double.init)
        eqPreamp = Double(normalized.preamp)
        selectedEQPresetName = normalized.name
        eqEnabled = true
    }

    func saveCurrentEQPreset(name: String) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        var preset = EQPreset(
            name: cleaned,
            gains: eqGains.map(Float.init),
            preamp: Float(eqPreamp),
            isBuiltIn: false
        ).normalized()
        if let existingIndex = customEQPresets.firstIndex(where: { $0.name.caseInsensitiveCompare(cleaned) == .orderedSame }) {
            preset = EQPreset(
                id: customEQPresets[existingIndex].id,
                name: cleaned,
                gains: preset.gains,
                preamp: preset.preamp,
                isBuiltIn: false
            )
            customEQPresets[existingIndex] = preset
        } else {
            customEQPresets.append(preset)
        }
        selectedEQPresetName = cleaned
    }

    func deleteCustomEQPreset(_ preset: EQPreset) {
        customEQPresets.removeAll { $0.id == preset.id && !$0.isBuiltIn }
        if selectedEQPresetName == preset.name {
            applyEQPreset(EQPreset.builtIn[0])
            eqEnabled = false
        }
    }

    func resetEQ() {
        applyEQPreset(EQPreset.builtIn[0])
        eqEnabled = false
    }

    func exportableSettings() -> [String: String] {
        var result: [String: String] = [:]
        result[Keys.appearance] = appearance.rawValue
        result[Keys.eqEnabled] = String(eqEnabled)
        if let data = try? JSONEncoder().encode(eqGains), let string = String(data: data, encoding: .utf8) {
            result[Keys.eqGains] = string
        }
        result[Keys.eqPreamp] = String(eqPreamp)
        result[Keys.eqPresetName] = selectedEQPresetName
        result[Keys.playbackRate] = String(playbackRate)
        result[Keys.pitchSemitones] = String(pitchSemitones)
        result[Keys.balance] = String(balance)
        result[Keys.outputLevel] = String(outputLevel)
        result[Keys.skipInterval] = String(skipInterval)
        result[Keys.lockScreenSkipMode] = String(lockScreenSkipMode)
        result[Keys.privacyMode] = String(privacyMode)
        result[Keys.showPlayCount] = String(showPlayCount)
        result[Keys.showDuration] = String(showDuration)
        result[Keys.autoSearchLyrics] = String(autoSearchLyrics)
        result[Keys.keepScreenAwake] = String(keepScreenAwake)
        result[Keys.onTapBehavior] = onTapBehavior.rawValue
        result[Keys.avoidSameArtist] = String(avoidSameArtistInShuffle)
        result[Keys.weightUnplayed] = String(weightUnplayedInShuffle)
        result[Keys.importCopyMode] = String(importCopyMode)
        result[Keys.replayGainMode] = replayGainMode.rawValue
        result[Keys.replayGainFallback] = String(replayGainFallback)
        result[Keys.sleepTimerFade] = String(sleepTimerFade)
        result[Keys.lyricsFontSize] = String(lyricsFontSize)
        result[Keys.backupReminder] = String(backupReminder)
        return result
    }

    func apply(settings: [String: String]) {
        if let raw = settings[Keys.appearance], let value = HorizonAppearance(rawValue: raw) { appearance = value }
        if let raw = settings[Keys.eqEnabled], let value = Bool(raw) { eqEnabled = value }
        if let raw = settings[Keys.eqGains], let data = raw.data(using: .utf8),
           let gains = try? JSONDecoder().decode([Double].self, from: data), gains.count == 10 {
            eqGains = gains
        }
        if let raw = settings[Keys.eqPreamp], let value = Double(raw) { eqPreamp = value }
        if let raw = settings[Keys.eqPresetName] { selectedEQPresetName = raw }
        if let raw = settings[Keys.playbackRate], let value = Double(raw) { playbackRate = min(max(value, 0.5), 2.0) }
        if let raw = settings[Keys.pitchSemitones], let value = Double(raw) { pitchSemitones = min(max(value, -12), 12) }
        if let raw = settings[Keys.balance], let value = Double(raw) { balance = min(max(value, -1), 1) }
        if let raw = settings[Keys.outputLevel], let value = Double(raw) { outputLevel = min(max(value, 0.05), 1) }
        if let raw = settings[Keys.skipInterval], let value = Double(raw) { skipInterval = min(max(value, 5), 60) }
        if let raw = settings[Keys.lockScreenSkipMode], let value = Bool(raw) { lockScreenSkipMode = value }
        if let raw = settings[Keys.privacyMode], let value = Bool(raw) { privacyMode = value }
        if let raw = settings[Keys.showPlayCount], let value = Bool(raw) { showPlayCount = value }
        if let raw = settings[Keys.showDuration], let value = Bool(raw) { showDuration = value }
        if let raw = settings[Keys.autoSearchLyrics], let value = Bool(raw) { autoSearchLyrics = value }
        if let raw = settings[Keys.keepScreenAwake], let value = Bool(raw) { keepScreenAwake = value }
        if let raw = settings[Keys.onTapBehavior], let value = OnTapTrackBehavior(rawValue: raw) { onTapBehavior = value }
        if let raw = settings[Keys.avoidSameArtist], let value = Bool(raw) { avoidSameArtistInShuffle = value }
        if let raw = settings[Keys.weightUnplayed], let value = Bool(raw) { weightUnplayedInShuffle = value }
        if let raw = settings[Keys.importCopyMode], let value = Bool(raw) { importCopyMode = value }
        if let raw = settings[Keys.replayGainMode], let value = ReplayGainMode(rawValue: raw) { replayGainMode = value }
        if let raw = settings[Keys.replayGainFallback], let value = Double(raw) { replayGainFallback = value }
        if let raw = settings[Keys.sleepTimerFade], let value = Bool(raw) { sleepTimerFade = value }
        if let raw = settings[Keys.lyricsFontSize], let value = Double(raw) { lyricsFontSize = min(max(value, 14), 44) }
        if let raw = settings[Keys.backupReminder], let value = Bool(raw) { backupReminder = value }
    }

    func markBackupCompleted() {
        defaults.set(Date(), forKey: Keys.lastBackupAt)
    }

    var lastBackupDate: Date? {
        defaults.object(forKey: Keys.lastBackupAt) as? Date
    }
}
