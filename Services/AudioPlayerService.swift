import AVFAudio
import Combine
import Foundation
import MediaPlayer
import SFBAudioEngine
import UIKit

struct PlayableTrack: Identifiable, Equatable, Sendable {
    let id: UUID
    let url: URL
    let needsSecurityScope: Bool
    let title: String
    let artist: String
    let album: String
    let albumArtist: String
    let genre: String
    let duration: Double
    let sampleRate: Double
    let bitDepth: Int?
    let bitrateKbps: Int?
    let channels: Int?
    let codec: String
    let artworkKey: String?
    let embeddedLyrics: String?
    let replayGainTrackGain: Double?
    let replayGainTrackPeak: Double?
    let filename: String
    let playCount: Int
    let rating: Int

    var formatBadge: String {
        var pieces: [String] = [codec.uppercased()]
        if sampleRate > 0 {
            let khz = sampleRate / 1000
            let rateText = khz == khz.rounded() ? "\(Int(khz)) kHz" : String(format: "%.1f kHz", khz)
            if let bitDepth, bitDepth > 0 {
                pieces.append("\(bitDepth)-bit / \(rateText)")
            } else {
                pieces.append(rateText)
            }
        }
        return pieces.joined(separator: " · ")
    }

    var sourceFormatSummary: String {
        var parts: [String] = [codec.uppercased()]
        if let bitDepth, bitDepth > 0 { parts.append("\(bitDepth)-bit") }
        if sampleRate > 0 { parts.append(String(format: "%.1f kHz", sampleRate / 1000)) }
        if let channels { parts.append("\(channels) ch") }
        if let bitrateKbps, bitrateKbps > 0 { parts.append("\(bitrateKbps) kbps") }
        return parts.joined(separator: " · ")
    }
}

@MainActor
final class AudioPlayerService: NSObject, ObservableObject {
    private final class GraphNodes: @unchecked Sendable {
        let eq = AVAudioUnitEQ(numberOfBands: 10)
        let timePitch = AVAudioUnitTimePitch()
        var mixerNode: AVAudioMixerNode?
    }

    private let player = AudioPlayer()
    private let graph = GraphNodes()
    private let analyzer = SpectrumAnalyzer()
    private let settings: SettingsStore
    weak var library: LibraryService?

    private let stateKey = "horizon.player.snapshot"
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var trackCache: [UUID: PlayableTrack] = [:]
    private var currentNeedsScope = false
    private var undoClearSnapshot: QueueSnapshot?
    private var sleepFadeFactor: Float = 1
    private var lastNowPlayingSecond: Int = -1
    private var savedPosition: TimeInterval = 0

    @Published var currentTrack: PlayableTrack?
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var repeatMode: RepeatMode = .off
    @Published var isShuffled = false
    @Published var stopAfterCurrent = false
    @Published var upNext: [UUID] = []
    @Published var contextTrackIDs: [UUID] = []
    @Published var contextIndex: Int?
    @Published var history: [UUID] = []
    @Published var spectrum: [Float] = Array(repeating: 0, count: 24)
    @Published var errorMessage: String?
    @Published var outputRouteSummary: String = ""
    @Published var canUndoClearQueue = false
    @Published var loopA: TimeInterval?
    @Published var loopB: TimeInterval?
    @Published var sleepTimerEndDate: Date?
    @Published var sleepTimerStopAfterTracks: Int?
    @Published var sleepTimerStopAtEndOfTrack = false
    @Published var isRestoredPaused = false
    @Published var autoAdvanceAvailable = true

    init(settings: SettingsStore, library: LibraryService) {
        self.settings = settings
        self.library = library
        super.init()
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return
        }
        configureAudioSession()
        configureGraph()
        configureRemoteCommands()
        observeNotifications()
        bindSettings()
        startTimer()
        restorePersistedState()
    }

    // MARK: - Setup

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
        try? session.setActive(true)
        refreshRouteSummary()
    }

    private func configureGraph() {
        player.delegate = self
        player.endOfAudioAction = .stop

        let source = player.sourceNode
        let mixer = player.mainMixerNode
        graph.mixerNode = mixer
        let eq = graph.eq
        let pitch = graph.timePitch
        player.modifyProcessingGraph { engine in
            let sourceFormat = source.outputFormat(forBus: 0)
            engine.disconnectNodeOutput(source)
            engine.attach(eq)
            engine.attach(pitch)
            engine.connect(eq, to: pitch, format: sourceFormat)
            engine.connect(pitch, to: mixer, format: sourceFormat)
            engine.connect(source, to: eq, format: sourceFormat)
        }
        let spectrumAnalyzer = analyzer
        mixer.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            let bands = spectrumAnalyzer.process(buffer: buffer)
            guard !bands.isEmpty else { return }
            Task { @MainActor [weak self] in
                self?.spectrum = bands
            }
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(by: self?.settings.skipInterval ?? 15) }
            return .success
        }
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(by: -(self?.settings.skipInterval ?? 15)) }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: positionEvent.positionTime) }
            return .success
        }
        updateRemoteCommandConfiguration()
    }

    private func updateRemoteCommandConfiguration() {
        let center = MPRemoteCommandCenter.shared()
        let interval = NSNumber(value: settings.skipInterval)
        center.skipForwardCommand.preferredIntervals = [interval]
        center.skipBackwardCommand.preferredIntervals = [interval]
        center.skipForwardCommand.isEnabled = settings.lockScreenSkipMode
        center.skipBackwardCommand.isEnabled = settings.lockScreenSkipMode
        center.nextTrackCommand.isEnabled = !settings.lockScreenSkipMode
        center.previousTrackCommand.isEnabled = !settings.lockScreenSkipMode
    }

    private func observeNotifications() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(handleRouteChange(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(handleInterruption(_:)), name: AVAudioSession.interruptionNotification, object: nil)
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let rawReason = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason) else { return }
        if reason == .oldDeviceUnavailable {
            pause()
        }
        if let track = currentTrack, track.sampleRate > 0 {
            let preferred = min(track.sampleRate, 192_000)
            try? AVAudioSession.sharedInstance().setPreferredSampleRate(preferred)
        }
        refreshRouteSummary()
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let rawType = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
        if type == .began {
            isPlaying = false
            updateNowPlayingInfo()
        } else if type == .ended {
            let optionsRaw = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            if options.contains(.shouldResume) {
                try? AVAudioSession.sharedInstance().setActive(true)
                try? player.play()
                isPlaying = player.isPlaying
                updateNowPlayingInfo()
            }
        }
    }

    private func bindSettings() {
        settings.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.applyAudioSettings()
                }
            }
            .store(in: &cancellables)
        applyAudioSettings()
    }

    private func applyAudioSettings() {
        let gains = settings.eqEnabled ? settings.eqGains : Array(repeating: 0.0, count: 10)
        for index in 0..<min(10, graph.eq.bands.count) {
            let band = graph.eq.bands[index]
            band.filterType = .parametric
            band.frequency = EQPreset.bandFrequencies[index]
            band.bandwidth = 1.0
            band.gain = Float(index < gains.count ? gains[index] : 0)
            band.bypass = false
        }

        var globalGain = Float(settings.eqEnabled ? settings.eqPreamp : 0)
        if let track = currentTrack {
            globalGain += replayGainValue(for: track)
        }
        graph.eq.globalGain = min(max(globalGain, -24), 24)

        graph.timePitch.rate = Float(settings.playbackRate)
        graph.timePitch.pitch = Float(settings.pitchSemitones * 100)
        graph.mixerNode?.pan = Float(settings.balance)
        applyOutputVolume()
        updateRemoteCommandConfiguration()
        updateNowPlayingInfo()
    }

    private func replayGainValue(for track: PlayableTrack) -> Float {
        guard settings.replayGainMode != .off else { return 0 }
        let gain: Double
        if let trackGain = track.replayGainTrackGain {
            gain = trackGain
        } else {
            gain = settings.replayGainFallback
        }
        var limitedGain = gain
        if let peak = track.replayGainTrackPeak, peak > 0 {
            let peakDb = 20 * log10(peak)
            let maxAllowable = -peakDb - 0.1
            if limitedGain > maxAllowable {
                limitedGain = maxAllowable
            }
        }
        return Float(limitedGain)
    }

    private func applyOutputVolume() {
        graph.mixerNode?.outputVolume = Float(settings.outputLevel) * sleepFadeFactor
    }

    private func refreshRouteSummary() {
        let session = AVAudioSession.sharedInstance()
        let route = session.currentRoute
        let names = route.outputs.map { $0.portName }.filter { !$0.isEmpty }.joined(separator: ", ")
        let rate = session.sampleRate
        let rateText = rate > 0 ? String(format: "%.1f kHz", rate / 1000) : "unknown rate"
        let channels = session.outputNumberOfChannels
        outputRouteSummary = "\(names.isEmpty ? "No output route" : names) · \(rateText) · \(channels) ch"
    }

    // MARK: - Queue playback

    func play(tracks: [PlayableTrack], startingAt index: Int) {
        guard tracks.indices.contains(index) else { return }
        recordManualSkipIfNeeded()
        cache(tracks)
        let selected = tracks[index]
        contextTrackIDs = tracks.map(\.id)
        if isShuffled {
            let metadata = Dictionary(uniqueKeysWithValues: tracks.map { track in
                (track.id, ShuffleMetadata(artist: track.artist, playCount: track.playCount, rating: track.rating))
            })
            let shuffled = SmartShufflePlanner.shuffled(
                trackIDs: contextTrackIDs,
                firstID: selected.id,
                metadata: metadata,
                weightlessPlayedHigherRated: settings.weightUnplayedInShuffle,
                avoidBackToBackArtist: settings.avoidSameArtistInShuffle
            )
            contextTrackIDs = shuffled
            contextIndex = shuffled.firstIndex(of: selected.id) ?? 0
        } else {
            contextIndex = index
        }
        upNext = []
        history = []
        stopAfterCurrent = false
        loopA = nil
        loopB = nil
        canUndoClearQueue = false
        startTrack(selected, seekTo: 0)
    }

    func handleTap(_ track: PlayableTrack, in tracks: [PlayableTrack], at index: Int) {
        switch settings.onTapBehavior {
        case .replaceContext:
            play(tracks: tracks, startingAt: index)
        case .playNext:
            enqueuePlayNext(track)
            if currentTrack == nil { play(tracks: [track], startingAt: 0) }
        case .addToQueue:
            enqueueLast(track)
            if currentTrack == nil { play(tracks: [track], startingAt: 0) }
        case .ask:
            play(tracks: tracks, startingAt: index)
        }
    }

    private func startTrack(_ track: PlayableTrack, seekTo: TimeInterval) {
        if let old = currentTrack, old.needsSecurityScope, currentNeedsScope {
            old.url.stopAccessingSecurityScopedResource()
            currentNeedsScope = false
        }
        if track.needsSecurityScope {
            currentNeedsScope = track.url.startAccessingSecurityScopedResource()
        }

        let session = AVAudioSession.sharedInstance()
        try? session.setActive(true)
        if track.sampleRate > 0 {
            try? session.setPreferredSampleRate(min(track.sampleRate, 192_000))
        }
        refreshRouteSummary()

        do {
            try player.play(track.url)
        } catch {
            errorMessage = "Could not play \(track.title): \(error.localizedDescription)"
            isPlaying = false
            library?.diagnostics.log(errorMessage ?? "Playback error", level: .error)
            return
        }
        if seekTo > 0 {
            _ = player.seek(time: seekTo)
        }
        currentTrack = track
        duration = track.duration > 0 ? track.duration : Double(player.totalTime ?? 0)
        currentTime = seekTo
        savedPosition = seekTo
        isPlaying = true
        isRestoredPaused = false
        errorMessage = nil
        lastNowPlayingSecond = -1
        library?.diagnostics.log("Playing \(track.title) — \(track.artist)")
        applyAudioSettings()
        updateNowPlayingInfo()
        savePersistedState()
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func resume() {
        guard let track = currentTrack else { return }
        if player.isStopped {
            let position = currentTime > 0 && currentTime < duration ? currentTime : 0
            startTrack(track, seekTo: position)
            return
        }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try player.play()
            isPlaying = true
            isRestoredPaused = false
            sleepFadeFactor = 1
            applyOutputVolume()
            updateNowPlayingInfo()
            savePersistedState()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingInfo()
        savePersistedState()
    }

    func stop() {
        player.stop()
        isPlaying = false
        currentTime = 0
        savedPosition = 0
        spectrum = Array(repeating: 0, count: spectrum.count)
        updateNowPlayingInfo()
        savePersistedState()
    }

    func next() {
        guard currentTrack != nil else { return }
        recordManualSkipIfNeeded()
        advanceToNextAvailable(manual: true)
    }

    func previous() {
        guard currentTrack != nil else { return }
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        if let previousID = history.popLast(), let track = resolveTrack(id: previousID) {
            if let currentID = currentTrack?.id {
                upNext.insert(currentID, at: 0)
            }
            startTrack(track, seekTo: 0)
            return
        }
        if let index = contextIndex, index > 0, contextTrackIDs.indices.contains(index - 1) {
            contextIndex = index - 1
            if let track = resolveTrack(id: contextTrackIDs[index - 1]) {
                startTrack(track, seekTo: 0)
                return
            }
        }
        seek(to: 0)
    }

    func seek(to time: TimeInterval) {
        let clamped = min(max(time, 0), max(duration, 0))
        if currentTrack != nil {
            let didSeek = player.seek(time: clamped)
            if !didSeek && player.isPlaying {
                startTrack(currentTrack!, seekTo: clamped)
                return
            }
        }
        currentTime = clamped
        savedPosition = clamped
        updateNowPlayingInfo()
        savePersistedState()
    }

    func skip(by delta: TimeInterval) {
        seek(to: currentTime + delta)
    }

    func playQueued(_ id: UUID) {
        guard let track = resolveTrack(id: id) else { return }
        recordManualSkipIfNeeded()
        if let index = upNext.firstIndex(of: id) {
            upNext.remove(at: index)
        } else if let index = contextTrackIDs.firstIndex(of: id) {
            contextIndex = index
        } else {
            return
        }
        if let currentID = currentTrack?.id, currentID != id {
            history.append(currentID)
        }
        startTrack(track, seekTo: 0)
    }

    func enqueuePlayNext(_ track: PlayableTrack) {
        cache([track])
        upNext.insert(track.id, at: 0)
        savePersistedState()
    }

    func enqueueLast(_ track: PlayableTrack) {
        cache([track])
        upNext.append(track.id)
        savePersistedState()
    }

    func removeUpNext(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where upNext.indices.contains(index) {
            upNext.remove(at: index)
        }
        savePersistedState()
    }

    func moveUpNext(from source: IndexSet, to destination: Int) {
        var items = upNext
        let moving = source.sorted().map { items[$0] }
        for index in source.sorted(by: >) {
            items.remove(at: index)
        }
        let adjustedDestination = destination - source.filter { $0 < destination }.count
        let clamped = min(max(adjustedDestination, 0), items.count)
        items.insert(contentsOf: moving, at: clamped)
        upNext = items
        savePersistedState()
    }

    func clearQueue() {
        let snapshot = currentSnapshot()
        undoClearSnapshot = snapshot
        canUndoClearQueue = true
        upNext = []
        if let index = contextIndex, contextTrackIDs.indices.contains(index) {
            let currentID = contextTrackIDs[index]
            contextTrackIDs = [currentID]
            contextIndex = 0
        } else {
            contextTrackIDs = []
            contextIndex = nil
        }
        history = []
        savePersistedState()
    }

    func undoClearQueue() {
        guard let snapshot = undoClearSnapshot else { return }
        contextTrackIDs = snapshot.context
        contextIndex = snapshot.contextIndex
        upNext = snapshot.upNext
        history = snapshot.history
        undoClearSnapshot = nil
        canUndoClearQueue = false
        savePersistedState()
    }

    func toggleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
        savePersistedState()
    }

    func toggleShuffle() {
        isShuffled.toggle()
        if isShuffled, !contextTrackIDs.isEmpty {
            let firstID = currentTrack?.id ?? contextTrackIDs.first
            let metadata = Dictionary(uniqueKeysWithValues: contextTrackIDs.compactMap { id -> (UUID, ShuffleMetadata)? in
                guard let track = resolveTrack(id: id) else { return nil }
                return (id, ShuffleMetadata(artist: track.artist, playCount: track.playCount, rating: track.rating))
            })
            let shuffled = SmartShufflePlanner.shuffled(
                trackIDs: contextTrackIDs,
                firstID: firstID,
                metadata: metadata,
                weightlessPlayedHigherRated: settings.weightUnplayedInShuffle,
                avoidBackToBackArtist: settings.avoidSameArtistInShuffle
            )
            contextTrackIDs = shuffled
            contextIndex = currentTrack.flatMap { shuffled.firstIndex(of: $0.id) } ?? 0
        }
        savePersistedState()
    }

    func toggleStopAfterCurrent() {
        stopAfterCurrent.toggle()
        if stopAfterCurrent {
            sleepTimerStopAfterTracks = nil
            sleepTimerStopAtEndOfTrack = true
        } else {
            sleepTimerStopAtEndOfTrack = false
        }
        savePersistedState()
    }

    // MARK: - A-B loop

    func setLoopA() {
        loopA = currentTime
        if let loopB, loopB <= currentTime {
            self.loopB = nil
        }
    }

    func setLoopB() {
        guard let loopA, currentTime > loopA + 0.25 else {
            errorMessage = "Set point A earlier in the track before setting B."
            return
        }
        loopB = currentTime
    }

    func clearLoop() {
        loopA = nil
        loopB = nil
    }

    // MARK: - Sleep timer

    func startSleepTimer(minutes: Double) {
        sleepTimerEndDate = Date().addingTimeInterval(minutes * 60)
        sleepTimerStopAfterTracks = nil
        sleepTimerStopAtEndOfTrack = false
        stopAfterCurrent = false
        sleepFadeFactor = 1
        applyOutputVolume()
    }

    func stopAfterTracks(_ count: Int) {
        guard count > 0 else { return }
        sleepTimerStopAfterTracks = count
        sleepTimerEndDate = nil
        sleepTimerStopAtEndOfTrack = false
        stopAfterCurrent = false
    }

    func stopAtEndOfCurrentTrack() {
        sleepTimerStopAtEndOfTrack = true
        sleepTimerStopAfterTracks = nil
        sleepTimerEndDate = nil
        stopAfterCurrent = true
    }

    func cancelSleepTimer() {
        sleepTimerEndDate = nil
        sleepTimerStopAfterTracks = nil
        sleepTimerStopAtEndOfTrack = false
        stopAfterCurrent = false
        sleepFadeFactor = 1
        applyOutputVolume()
        savePersistedState()
    }

    func extendSleepTimer(by seconds: TimeInterval) {
        if let end = sleepTimerEndDate {
            sleepTimerEndDate = end.addingTimeInterval(seconds)
            sleepFadeFactor = 1
            applyOutputVolume()
        }
    }

    var hasActiveSleepTimer: Bool {
        sleepTimerEndDate != nil || sleepTimerStopAfterTracks != nil || sleepTimerStopAtEndOfTrack
    }

    // MARK: - Natural end / advancement

    private func handleNaturalEnd() {
        guard let finished = currentTrack else { return }
        library?.recordPlay(
            trackID: finished.id,
            secondsPlayed: duration > 0 ? duration : currentTime,
            completed: true,
            skipped: false
        )
        if let remaining = sleepTimerStopAfterTracks {
            if remaining <= 1 {
                sleepTimerStopAfterTracks = nil
                finishAtQueueEnd()
                return
            }
            sleepTimerStopAfterTracks = remaining - 1
        }
        if sleepTimerStopAtEndOfTrack {
            sleepTimerStopAtEndOfTrack = false
            stopAfterCurrent = false
            finishAtQueueEnd()
            return
        }
        if stopAfterCurrent {
            stopAfterCurrent = false
            finishAtQueueEnd()
            return
        }
        if repeatMode == .one {
            startTrack(finished, seekTo: 0)
            return
        }
        advanceToNextAvailable(manual: false)
    }

    private func advanceToNextAvailable(manual: Bool) {
        var attempts = contextTrackIDs.count + upNext.count + 2
        while attempts > 0 {
            attempts -= 1
            guard let nextID = takeNextID() else {
                finishAtQueueEnd()
                return
            }
            if nextID == currentTrack?.id {
                if let track = currentTrack {
                    startTrack(track, seekTo: 0)
                }
                return
            }
            if let track = resolveTrack(id: nextID) {
                startTrack(track, seekTo: 0)
                return
            }
        }
        finishAtQueueEnd()
    }

    private func takeNextID() -> UUID? {
        if !upNext.isEmpty {
            if let currentID = currentTrack?.id { history.append(currentID) }
            return upNext.removeFirst()
        }
        if let index = contextIndex, contextTrackIDs.indices.contains(index + 1) {
            if let currentID = currentTrack?.id { history.append(currentID) }
            contextIndex = index + 1
            return contextTrackIDs[index + 1]
        }
        if repeatMode == .all, !contextTrackIDs.isEmpty {
            if let currentID = currentTrack?.id { history.append(currentID) }
            contextIndex = 0
            return contextTrackIDs[0]
        }
        return nil
    }

    private func finishAtQueueEnd() {
        isPlaying = false
        currentTime = duration
        savedPosition = duration
        spectrum = Array(repeating: 0, count: spectrum.count)
        updateNowPlayingInfo()
        savePersistedState()
    }

    private func recordManualSkipIfNeeded() {
        guard let track = currentTrack, currentTime > 1.0, duration > 0 else { return }
        let progress = currentTime / duration
        if progress < 0.5 && currentTime < duration - 3 {
            library?.recordPlay(trackID: track.id, secondsPlayed: currentTime, completed: false, skipped: true)
        }
    }

    // MARK: - Timer polling

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func tick() {
        if let time = player.currentTime {
            if time.isFinite {
                currentTime = time
                savedPosition = time
            }
        }
        if let total = player.totalTime, total > 0 {
            duration = total
        }
        let playingNow = player.isPlaying
        if playingNow != isPlaying {
            isPlaying = playingNow
            updateNowPlayingInfo()
        }

        if let a = loopA, let b = loopB, b > a, currentTime >= b - 0.02 {
            seek(to: a)
        }

        if let end = sleepTimerEndDate {
            let remaining = end.timeIntervalSinceNow
            if remaining <= 0 {
                sleepTimerEndDate = nil
                sleepFadeFactor = 1
                pause()
                return
            }
            if settings.sleepTimerFade && remaining <= 20 {
                let factor = Float(max(0, remaining / 20))
                if abs(factor - sleepFadeFactor) > 0.025 {
                    sleepFadeFactor = factor
                    applyOutputVolume()
                }
            }
        }

        if !isPlaying && !spectrum.isEmpty {
            let decayed = spectrum.map { $0 * 0.82 }
            if decayed.allSatisfy({ $0 < 0.01 }) {
                if spectrum.contains(where: { $0 != 0 }) {
                    spectrum = Array(repeating: 0, count: spectrum.count)
                }
            } else {
                spectrum = decayed
            }
        }

        let wholeSecond = Int(currentTime)
        if wholeSecond != lastNowPlayingSecond {
            lastNowPlayingSecond = wholeSecond
            updateNowPlayingInfo()
        }
        if wholeSecond % 10 == 0 {
            savePersistedState()
        }
    }

    // MARK: - Now Playing / persistence

    private func updateNowPlayingInfo() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [:]
        if settings.privacyMode {
            info[MPMediaItemPropertyTitle] = "Horizon"
            info[MPMediaItemPropertyArtist] = "Now Playing"
        } else {
            info[MPMediaItemPropertyTitle] = track.title
            info[MPMediaItemPropertyArtist] = track.artist
            info[MPMediaItemPropertyAlbumTitle] = track.album
        }
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        if !settings.privacyMode, let image = ArtworkCache.shared.image(for: track.artworkKey) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func savePersistedState() {
        let snapshot = currentSnapshot()
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: stateKey)
        }
    }

    private func currentSnapshot() -> QueueSnapshot {
        QueueSnapshot(
            context: contextTrackIDs,
            contextIndex: contextIndex,
            upNext: upNext,
            history: history,
            currentTrackID: currentTrack?.id,
            position: currentTime,
            repeatMode: repeatMode,
            isShuffled: isShuffled,
            stopAfterCurrent: stopAfterCurrent
        )
    }

    private func restorePersistedState() {
        guard let data = UserDefaults.standard.data(forKey: stateKey),
              let snapshot = try? JSONDecoder().decode(QueueSnapshot.self, from: data) else { return }
        contextTrackIDs = snapshot.context
        contextIndex = snapshot.contextIndex
        upNext = snapshot.upNext
        history = snapshot.history
        repeatMode = snapshot.repeatMode
        isShuffled = snapshot.isShuffled
        stopAfterCurrent = snapshot.stopAfterCurrent
        savedPosition = snapshot.position
        if let id = snapshot.currentTrackID, let track = resolveTrack(id: id) {
            currentTrack = track
            duration = track.duration
            currentTime = min(snapshot.position, max(track.duration, 0))
            isPlaying = false
            isRestoredPaused = true
            updateNowPlayingInfo()
        }
    }

    // MARK: - Helpers

    private func cache(_ tracks: [PlayableTrack]) {
        for track in tracks {
            trackCache[track.id] = track
        }
    }

    private func resolveTrack(id: UUID) -> PlayableTrack? {
        if let cached = trackCache[id] {
            return cached
        }
        guard let track = library?.playableTrack(id: id) else { return nil }
        trackCache[id] = track
        return track
    }

    func displayTrack(for id: UUID) -> PlayableTrack? {
        resolveTrack(id: id)
    }

    var upcomingTrackIDs: [UUID] {
        var ids = upNext
        if let index = contextIndex, contextTrackIDs.indices.contains(index + 1) {
            ids.append(contentsOf: contextTrackIDs[(index + 1)...])
        }
        return ids
    }

    var repeatSymbol: String {
        switch repeatMode {
        case .off, .all: return "repeat"
        case .one: return "repeat.1"
        }
    }

    var repeatActive: Bool { repeatMode != .off }
    var loopActive: Bool { loopA != nil && loopB != nil }
    var progressFraction: Double {
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    func signalPathLines() -> [(String, String)] {
        guard let track = currentTrack else { return [] }
        var lines: [(String, String)] = []
        lines.append(("Source", "\(track.filename) · \(track.sourceFormatSummary)"))
        lines.append(("Decoder", "SFBAudioEngine · \(track.codec.uppercased())"))
        var dspParts: [String] = []
        if settings.eqEnabled { dspParts.append("10-band EQ + \(String(format: "%+.1f", settings.eqPreamp)) dB preamp") }
        if settings.replayGainMode != .off {
            let gain = replayGainValue(for: track)
            let text = track.replayGainTrackGain == nil && settings.replayGainFallback == 0
                ? "Off (no tags)"
                : String(format: "%@ · %+.1f dB", settings.replayGainMode.title, gain)
            dspParts.append("ReplayGain \(text)")
        }
        if abs(settings.playbackRate - 1.0) > 0.001 {
            dspParts.append(String(format: "Speed %.2fx", settings.playbackRate))
        }
        if abs(settings.pitchSemitones) > 0.01 {
            dspParts.append(String(format: "Pitch %+.1f st", settings.pitchSemitones))
        }
        if abs(settings.balance) > 0.01 {
            dspParts.append(String(format: "Balance %+.0f%%", settings.balance * 100))
        }
        lines.append(("DSP", dspParts.isEmpty ? "Bypassed" : dspParts.joined(separator: " · ")))
        lines.append(("Output", outputRouteSummary))
        lines.append(("Engine", "AVAudioEngine · SFBAudioEngine gapless source · Float32 mix"))
        return lines
    }
}

extension AudioPlayerService: AudioPlayer.Delegate {
    nonisolated func audioPlayer(_ audioPlayer: AudioPlayer, playbackStateChanged playbackState: AudioPlayer.PlaybackState) {
        Task { @MainActor [weak self] in
            self?.syncTransportFromEngine()
        }
    }

    nonisolated func audioPlayerEndOfAudio(_ audioPlayer: AudioPlayer) {
        Task { @MainActor [weak self] in
            self?.handleNaturalEnd()
        }
    }

    nonisolated func audioPlayer(_ audioPlayer: AudioPlayer, audioSessionInterruption userInfo: [AnyHashable: Any]?) {
        if let info = userInfo,
           let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
           let type = AVAudioSession.InterruptionType(rawValue: raw) {
            if type == .ended {
                try? AVAudioSession.sharedInstance().setActive(true)
            }
        }
        Task { @MainActor [weak self] in
            self?.syncTransportFromEngine()
        }
    }

    nonisolated func audioPlayer(
        _ audioPlayer: AudioPlayer,
        reconfigureProcessingGraph engine: AVAudioEngine,
        with format: AVAudioFormat
    ) -> AVAudioNode {
        let eq = graph.eq
        let pitch = graph.timePitch
        let mixer = graph.mixerNode ?? audioPlayer.mainMixerNode
        engine.disconnectNodeOutput(eq)
        engine.disconnectNodeOutput(pitch)
        engine.connect(eq, to: pitch, format: format)
        engine.connect(pitch, to: mixer, format: format)
        return eq
    }

    @MainActor
    private func syncTransportFromEngine() {
        let playingNow = player.isPlaying
        if playingNow != isPlaying {
            isPlaying = playingNow
            if playingNow {
                isRestoredPaused = false
            }
            updateNowPlayingInfo()
        }
    }
}
