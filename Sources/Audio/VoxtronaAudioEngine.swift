import AVFoundation
import AudioToolbox
import MediaPlayer
import SwiftUI
import Observation

final class AmbientNoiseParams: @unchecked Sendable {
    var rain: Float = 0
    var vinyl: Float = 0
    var wind: Float = 0
    var rainLP: Float = 0
    var windLP: Float = 0
    var windPhase: Float = 0
}

final class AmbientSoundscapeEngine {
    private let engine = AVAudioEngine()
    private let params = AmbientNoiseParams()
    private var sourceNode: AVAudioSourceNode?
    private var isStarted = false

    func update(rain: Float, vinyl: Float, wind: Float) {
        params.rain = rain
        params.vinyl = vinyl
        params.wind = wind
        let wantsAudio = (rain > 0.01 || vinyl > 0.01 || wind > 0.01)
        if wantsAudio && !isStarted {
            setupIfNeeded()
            try? engine.start()
            isStarted = true
        } else if !wantsAudio && isStarted {
            engine.pause()
            isStarted = false
        }
    }

    private func setupIfNeeded() {
        guard sourceNode == nil else { return }
        let p = params
        let node = AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let white = Float.random(in: -1...1)
                p.rainLP += 0.14 * (white - p.rainLP)
                p.windPhase += 0.00004
                let windMod = 0.55 + 0.45 * sinf(p.windPhase)
                p.windLP += 0.025 * (white - p.windLP)
                let crackle: Float = Float.random(in: 0...1) > 0.9985 ? Float.random(in: -0.7...0.7) : (white * 0.02)
                let sample = (p.rainLP * p.rain * 0.35) + (p.windLP * p.wind * 0.45 * windMod) + (crackle * p.vinyl * 0.4)
                let clamped = max(-0.9, min(0.9, sample))
                for buf in abl {
                    if let ptr = buf.mData?.assumingMemoryBound(to: Float.self) {
                        ptr[frame] = clamped
                    }
                }
            }
            return noErr
        }
        sourceNode = node
        engine.attach(node)
        let format = engine.outputNode.inputFormat(forBus: 0)
        engine.connect(node, to: engine.mainMixerNode, format: format)
    }
}

@MainActor
@Observable
final class VoxtronaAudioEngine {
    var currentTrack: Track?
    var queue: [Track] = []
    var queueIndex: Int = 0
    var isPlaying = false
    var isBuffering = false
    var bufferingMessage: String?
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var repeatMode: RepeatMode = .off
    var isShuffled = false
    var console = AudioConsoleState()
    var lyrics: LyricsResult?
    var activeStreamLabel = "READY"
    var activeSourceName = ""
    var isCurrentLossless = false
    var isUsingRealDSP = false
    var palette: ArtworkPalette = .from(collab: CollabPack.all[0])
    var errorMessage: String?

    private weak var attachedStore: PersistenceStore?
    private let streamPlayer = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?

    private let dspEngine = AVAudioEngine()
    private let fileNode = AVAudioPlayerNode()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 10)
    private let voicingNode = AVAudioUnitEQ(numberOfBands: 4)
    private let delayNode = AVAudioUnitDelay()
    private let reverbNode = AVAudioUnitReverb()
    private let pitchNode = AVAudioUnitTimePitch()
    private let limiterNode = AVAudioUnitEffect(
        audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: kAudioUnitSubType_DynamicsProcessor,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
    )
    private let ambient = AmbientSoundscapeEngine()

    private var useLocalDSP = false
    private var audioFile: AVAudioFile?
    private var currentDSPFormat: AVAudioFormat?
    private var currentStreamInfo: StreamInfo?
    private var localStartFrame: AVAudioFramePosition = 0
    private var playbackToken = UUID()
    private var sponsorSegments: [SponsorSegment] = []
    private var lastSkippedId: String?
    private var isUpgradingToDSP = false

    init() {
        configureAudioSession()
        configureDSPGraph()
        configureRemoteCommands()
        observeTime()
        observeEndAndInterruption()
    }

    func attach(store: PersistenceStore) {
        attachedStore = store
        console = store.savedConsole
        applyConsole(triggerUpgrade: false)
    }

    var activeSpatialBadge: String? {
        if let badge = console.spatialProfile.badgeText {
            return isUsingRealDSP ? badge : "\(badge) (STANDBY)"
        }
        return console.optiViewEnabled && isUsingRealDSP ? "OPTIVIEW" : nil
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, policy: .longFormAudio)
        try? session.setActive(true)
    }

    private func configureDSPGraph() {
        for (i, freq) in EqualizerPreset.frequencies.enumerated() {
            let band = eqNode.bands[i]
            band.filterType = i == 0 ? .lowShelf : (i == 9 ? .highShelf : .parametric)
            band.frequency = freq
            band.bandwidth = 1.0
            band.gain = 0
            band.bypass = false
        }

        // Band 0: sub/low shelf | Band 1: mid body | Band 2: presence | Band 3: air shelf
        let specs: [(AVAudioUnitEQFilterType, Float, Float)] = [
            (.lowShelf, 110, 1.0),
            (.parametric, 850, 1.2),
            (.parametric, 3400, 1.3),
            (.highShelf, 10500, 1.0)
        ]
        for (idx, spec) in specs.enumerated() {
            let b = voicingNode.bands[idx]
            b.filterType = spec.0
            b.frequency = spec.1
            b.bandwidth = spec.2
            b.gain = 0
            b.bypass = false
        }

        delayNode.delayTime = 0.014
        delayNode.feedback = 8
        delayNode.lowPassCutoff = 7500
        delayNode.wetDryMix = 0

        reverbNode.loadFactoryPreset(.mediumRoom)
        reverbNode.wetDryMix = 0

        dspEngine.attach(fileNode)
        dspEngine.attach(eqNode)
        dspEngine.attach(voicingNode)
        dspEngine.attach(delayNode)
        dspEngine.attach(reverbNode)
        dspEngine.attach(pitchNode)
        dspEngine.attach(limiterNode)

        connectDSPChain(format: nil)
        configureLimiter()
    }

    private func connectDSPChain(format: AVAudioFormat?) {
        dspEngine.connect(fileNode, to: eqNode, format: format)
        dspEngine.connect(eqNode, to: voicingNode, format: format)
        dspEngine.connect(voicingNode, to: delayNode, format: format)
        dspEngine.connect(delayNode, to: reverbNode, format: format)
        dspEngine.connect(reverbNode, to: pitchNode, format: format)
        dspEngine.connect(pitchNode, to: limiterNode, format: format)
        dspEngine.connect(limiterNode, to: dspEngine.mainMixerNode, format: format)
        currentDSPFormat = format
    }

    private func configureLimiter() {
        AudioUnitSetParameter(limiterNode.audioUnit, kDynamicsProcessorParam_Threshold, kAudioUnitScope_Global, 0, -1.8, 0)
        AudioUnitSetParameter(limiterNode.audioUnit, kDynamicsProcessorParam_HeadRoom, kAudioUnitScope_Global, 0, 2.0, 0)
        AudioUnitSetParameter(limiterNode.audioUnit, kDynamicsProcessorParam_AttackTime, kAudioUnitScope_Global, 0, 0.002, 0)
        AudioUnitSetParameter(limiterNode.audioUnit, kDynamicsProcessorParam_ReleaseTime, kAudioUnitScope_Global, 0, 0.06, 0)
    }

    private func reconnectIfFormatChanged(_ format: AVAudioFormat) {
        if let current = currentDSPFormat,
           abs(current.sampleRate - format.sampleRate) < 1.0,
           current.channelCount == format.channelCount {
            return
        }
        let wasRunning = dspEngine.isRunning
        fileNode.stop()
        dspEngine.stop()
        dspEngine.disconnectNodeInput(eqNode)
        dspEngine.disconnectNodeInput(voicingNode)
        dspEngine.disconnectNodeInput(delayNode)
        dspEngine.disconnectNodeInput(reverbNode)
        dspEngine.disconnectNodeInput(pitchNode)
        dspEngine.disconnectNodeInput(limiterNode)
        dspEngine.disconnectNodeInput(dspEngine.mainMixerNode)
        connectDSPChain(format: format)
        if wasRunning { try? dspEngine.start() }
    }

    func applyConsole(triggerUpgrade: Bool = true) {
        if let store = attachedStore {
            store.savedConsole = console
            store.save()
        }

        // 10-band EQ
        for i in 0..<min(10, console.bandGains.count) {
            eqNode.bands[i].gain = console.eqEnabled ? console.bandGains[i] : 0
        }

        let sp = console.spatialProfile
        let optiBoost: Float = console.optiViewEnabled ? 1.2 : 0.0
        let optiLow: Float = console.optiViewEnabled ? 0.6 : 0.0
        let optiAir: Float = console.optiViewEnabled ? 1.5 : 0.0

        // Voicing = Spatial Profile + Warmth Shelf + Dolby OptiView clarity
        voicingNode.bands[0].gain = sp.lowGainDb + (console.warmth * 3.8) + optiLow
        voicingNode.bands[1].gain = sp.midGainDb
        voicingNode.bands[2].gain = sp.presenceGainDb + optiBoost
        voicingNode.bands[3].gain = sp.airGainDb + (console.warmth * 1.2) + optiAir

        // Headroom guard keeps bass tight and prevents distortion past mid volume
        let autoHeadroom = sp.autoHeadroomDb + (console.optiViewEnabled ? -1.2 : 0.0)
        eqNode.globalGain = console.headroomDb + autoHeadroom

        // Early-reflection binaural delay (scaled dynamically for Personal HRTF head width!)
        if sp == .hrtf {
            let delaySec = Double(console.hrtfHeadWidthMm) / 34300.0 * 3.0 // scaled ear-to-room cue
            delayNode.delayTime = max(0.008, min(0.025, delaySec))
        } else {
            delayNode.delayTime = max(0.003, sp.delayTimeMs / 1000.0)
        }
        delayNode.feedback = (sp == .dolbyResonance || sp == .dtsX) ? 14 : 7
        delayNode.lowPassCutoff = sp.delayLowPassHz
        delayNode.wetDryMix = sp.delayMix

        // Virtual Room Reverb (manual reverbSpace overrides/blends with Spatial profile room)
        if console.reverbSpace != .off {
            switch console.reverbSpace {
            case .off: reverbNode.wetDryMix = 0
            case .room: reverbNode.loadFactoryPreset(.smallRoom); reverbNode.wetDryMix = console.reverbMix
            case .hall: reverbNode.loadFactoryPreset(.mediumHall); reverbNode.wetDryMix = console.reverbMix
            case .plate: reverbNode.loadFactoryPreset(.plate); reverbNode.wetDryMix = console.reverbMix
            case .cathedral: reverbNode.loadFactoryPreset(.cathedral); reverbNode.wetDryMix = console.reverbMix
            }
        } else {
            switch sp {
            case .off:
                reverbNode.wetDryMix = 0
            case .dolbyAtmos:
                reverbNode.loadFactoryPreset(.mediumChamber)
                reverbNode.wetDryMix = sp.roomWetDry
            case .dolbyResonance:
                reverbNode.loadFactoryPreset(.largeRoom2)
                reverbNode.wetDryMix = sp.roomWetDry
            case .diracLive:
                reverbNode.loadFactoryPreset(.smallRoom)
                reverbNode.wetDryMix = sp.roomWetDry
            case .dtsX:
                reverbNode.loadFactoryPreset(.largeHall2)
                reverbNode.wetDryMix = sp.roomWetDry
            case .meridian:
                reverbNode.loadFactoryPreset(.smallRoom)
                reverbNode.wetDryMix = sp.roomWetDry
            case .thx:
                reverbNode.loadFactoryPreset(.mediumHall)
                reverbNode.wetDryMix = sp.roomWetDry
            case .hrtf:
                reverbNode.loadFactoryPreset(.mediumRoom)
                reverbNode.wetDryMix = sp.roomWetDry
            }
        }

        pitchNode.rate = console.speed
        pitchNode.pitch = console.pitchSemitones * 100
        if !useLocalDSP && isPlaying {
            streamPlayer.rate = console.speed
        }
        ambient.update(rain: console.rainVolume, vinyl: console.vinylVolume, wind: console.windVolume)

        if triggerUpgrade && !useLocalDSP && console.needsDSP && console.autoBufferForDSP && isPlaying {
            upgradeCurrentStreamToDSPIfNeeded()
        }
    }

    private func upgradeCurrentStreamToDSPIfNeeded() {
        guard !isUpgradingToDSP,
              let track = currentTrack,
              let info = currentStreamInfo,
              !info.isHLS else { return }
        isUpgradingToDSP = true
        let resumeAt = currentTime
        let token = playbackToken
        bufferingMessage = "Menyiapkan Spatial Audio DSP..."
        Task {
            defer {
                self.isUpgradingToDSP = false
                if self.playbackToken == token { self.bufferingMessage = nil }
            }
            guard let localURL = try? await StreamCacheManager.shared.fetchToCache(trackId: track.id, info: info),
                  self.playbackToken == token else { return }
            self.streamPlayer.pause()
            self.playLocalURL(localURL, info: info, token: token, startAt: resumeAt)
        }
    }

    func play(_ track: Track, queue newQueue: [Track]? = nil, store: PersistenceStore? = nil) {
        let activeStore = store ?? attachedStore
        if let store { attachedStore = store }

        if let newQueue {
            queue = newQueue
            queueIndex = newQueue.firstIndex(where: { $0.id == track.id }) ?? 0
        } else if let existing = queue.firstIndex(where: { $0.id == track.id }) {
            queueIndex = existing
        } else {
            queue.append(track)
            queueIndex = queue.count - 1
        }

        let token = UUID()
        playbackToken = token
        currentTrack = track
        currentStreamInfo = nil
        errorMessage = nil
        bufferingMessage = nil
        lyrics = nil
        sponsorSegments = []
        lastSkippedId = nil
        isBuffering = true
        isUsingRealDSP = false
        isCurrentLossless = false
        activeSourceName = ""
        currentTime = 0
        duration = track.duration

        streamPlayer.pause()
        fileNode.stop()
        activeStore?.recordPlay(track)

        let quality = activeStore?.streamingQuality ?? .high
        let sponsorBlock = activeStore?.sponsorBlockEnabled ?? true
        let preferredLyrics = activeStore?.primaryLyricsProvider ?? .lrclib
        let downloadedItem = activeStore?.isDownloaded(track.id)
        let addonURL = activeStore?.losslessAddonURL ?? ""
        let addonToken = activeStore?.losslessAddonToken

        // Sync OptiView automatically if user picks "Lossless with Dolby OptiView"
        if quality == .lossless {
            console.optiViewEnabled = true
        }

        Task {
            if let artURL = track.artworkURL,
               let (imgData, _) = try? await URLSession.shared.data(from: artURL),
               let img = UIImage(data: imgData),
               self.playbackToken == token {
                self.palette = ArtworkColorExtractor.extract(from: img)
                self.updateNowPlaying(artwork: img)
            }

            async let lyrTask = LyricsService.shared.fetchLyrics(for: track, preferred: preferredLyrics)
            if sponsorBlock && !track.isLocal {
                let segs = await SponsorBlockClient.shared.fetchSegments(videoId: track.id)
                if self.playbackToken == token { self.sponsorSegments = segs }
            }

            if let localName = downloadedItem?.audioFileName ?? (track.isLocal ? track.localFileName : nil) {
                let url = PersistenceStore.downloadsDirectory.appendingPathComponent(localName)
                let isLL = ["flac", "wav", "aiff"].contains(url.pathExtension.lowercased())
                let label = downloadedItem?.track.formatLabel ?? url.pathExtension.uppercased()
                let info = StreamInfo(
                    url: url,
                    mimeType: "audio/\(url.pathExtension)",
                    bitrate: isLL ? 1_411_000 : 256_000,
                    label: label,
                    isHLS: false,
                    isLossless: isLL,
                    sourceName: "Offline",
                    codecLabel: url.pathExtension.uppercased(),
                    fileExtension: url.pathExtension.lowercased()
                )
                self.currentStreamInfo = info
                self.playLocalURL(url, info: info, token: token, startAt: 0)
            } else {
                do {
                    var chosen: StreamInfo?
                    if quality == .lossless && !addonURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.bufferingMessage = "Mencari Lossless dari addon..."
                        chosen = await LosslessAddonService.shared.resolve(track: track, baseURLString: addonURL, token: addonToken)
                    }
                    let info: StreamInfo
                    if let chosen {
                        info = chosen
                    } else {
                        self.bufferingMessage = "Memuat stream YouTube Music..."
                        info = try await InnerTubeClient.shared.fetchPlayer(videoId: track.id, quality: quality)
                    }
                    guard self.playbackToken == token else { return }
                    self.currentStreamInfo = info
                    self.activeStreamLabel = info.label
                    self.activeSourceName = info.sourceName
                    self.isCurrentLossless = info.isLossless

                    let wantsLocalDSP = !info.isHLS && (self.console.needsDSP || info.isLossless) && self.console.autoBufferForDSP
                    if wantsLocalDSP {
                        self.bufferingMessage = info.isLossless
                            ? "Buffering \(info.label)..."
                            : "Buffering untuk Spatial Audio DSP..."
                        if let cachedURL = try? await StreamCacheManager.shared.fetchToCache(trackId: track.id, info: info),
                           self.playbackToken == token {
                            self.playLocalURL(cachedURL, info: info, token: token, startAt: 0)
                        } else if self.playbackToken == token {
                            // Graceful fallback to direct streaming
                            self.playDirectStream(info: info)
                        }
                    } else {
                        self.playDirectStream(info: info)
                    }
                } catch {
                    guard self.playbackToken == token else { return }
                    self.errorMessage = "Gagal memuat stream: \(error.localizedDescription)"
                    self.isPlaying = false
                }
            }

            guard self.playbackToken == token else { return }
            self.isBuffering = false
            self.bufferingMessage = nil
            self.lyrics = await lyrTask
            self.updateNowPlaying(artwork: nil)

            if self.queue.count <= 1 && !track.isLocal {
                if let upNext = try? await InnerTubeClient.shared.fetchUpNext(videoId: track.id),
                   self.playbackToken == token {
                    self.queue.append(contentsOf: upNext.prefix(15))
                }
            }
        }
    }

    private func playDirectStream(info: StreamInfo) {
        useLocalDSP = false
        isUsingRealDSP = false
        activeStreamLabel = info.label
        activeSourceName = info.sourceName
        isCurrentLossless = info.isLossless
        let item = AVPlayerItem(url: info.url)
        streamPlayer.replaceCurrentItem(with: item)
        streamPlayer.playImmediately(atRate: console.speed)
        isPlaying = true
    }

    private func playLocalURL(_ url: URL, info: StreamInfo, token: UUID, startAt: TimeInterval) {
        guard let file = try? AVAudioFile(forReading: url) else {
            // Fallback to direct HTTP stream if codec cannot be decoded by AVAudioFile
            if !info.url.isFileURL {
                playDirectStream(info: info)
            } else {
                errorMessage = "Format file tidak didukung oleh AVAudioEngine."
                isPlaying = false
            }
            return
        }
        reconnectIfFormatChanged(file.processingFormat)
        audioFile = file
        useLocalDSP = true
        isUsingRealDSP = true
        activeStreamLabel = info.label
        activeSourceName = info.sourceName
        isCurrentLossless = info.isLossless

        let sr = file.processingFormat.sampleRate
        duration = Double(file.length) / max(1, sr)
        let startFrame = min(max(0, AVAudioFramePosition(startAt * sr)), max(0, file.length - 1))
        let remaining = AVAudioFrameCount(max(0, file.length - startFrame))
        localStartFrame = startFrame
        currentTime = startAt

        if !dspEngine.isRunning {
            try? dspEngine.start()
        }
        applyConsole(triggerUpgrade: false)
        fileNode.stop()
        if remaining > 0 {
            fileNode.scheduleSegment(file, startingFrame: startFrame, frameCount: remaining, at: nil) { [weak self] in
                Task { @MainActor in
                    guard let self, self.playbackToken == token else { return }
                    self.handleTrackEnd()
                }
            }
        }
        fileNode.play()
        isPlaying = true
    }

    func togglePlayPause() {
        if useLocalDSP {
            if isPlaying {
                fileNode.pause()
            } else {
                if !dspEngine.isRunning { try? dspEngine.start() }
                fileNode.play()
            }
        } else {
            if isPlaying { streamPlayer.pause() } else { streamPlayer.playImmediately(atRate: console.speed) }
        }
        isPlaying.toggle()
        updateNowPlaying(artwork: nil)
    }

    func seek(to time: TimeInterval) {
        currentTime = max(0, min(time, max(duration, time)))
        if !useLocalDSP {
            streamPlayer.seek(to: CMTime(seconds: currentTime, preferredTimescale: 600))
        } else if let file = audioFile {
            let sr = max(1, file.processingFormat.sampleRate)
            let frame = min(max(0, AVAudioFramePosition(currentTime * sr)), file.length)
            let count = AVAudioFrameCount(max(0, file.length - frame))
            let newToken = UUID()
            playbackToken = newToken
            localStartFrame = frame
            fileNode.stop()
            if count > 0 {
                fileNode.scheduleSegment(file, startingFrame: frame, frameCount: count, at: nil) { [weak self] in
                    Task { @MainActor in
                        guard let self, self.playbackToken == newToken else { return }
                        self.handleTrackEnd()
                    }
                }
                if isPlaying { fileNode.play() }
            }
        }
        updateNowPlaying(artwork: nil)
    }

    func playNextInQueue(_ track: Track) {
        let insertIdx = min(queue.count, queueIndex + 1)
        queue.insert(track, at: insertIdx)
    }

    func next() {
        guard !queue.isEmpty else { return }
        queueIndex = isShuffled ? Int.random(in: 0..<queue.count) : (queueIndex + 1) % queue.count
        play(queue[queueIndex], store: attachedStore)
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 4 { seek(to: 0); return }
        queueIndex = (queueIndex - 1 + queue.count) % queue.count
        play(queue[queueIndex], store: attachedStore)
    }

    private func handleTrackEnd() {
        if repeatMode == .one, let t = currentTrack {
            play(t, store: attachedStore)
        } else if queueIndex < queue.count - 1 || repeatMode == .all {
            next()
        } else {
            isPlaying = false
        }
    }

    private func observeEndAndInterruption() {
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notif in
            Task { @MainActor [weak self] in
                guard let self, !self.useLocalDSP,
                      let item = notif.object as? AVPlayerItem,
                      item == self.streamPlayer.currentItem else { return }
                self.handleTrackEnd()
            }
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notif in
            guard let info = notif.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if type == .began && self.isPlaying {
                    self.togglePlayPause()
                }
            }
        }
    }

    private func observeTime() {
        timeObserver = streamPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] cm in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.useLocalDSP {
                    guard self.isPlaying,
                          let file = self.audioFile,
                          let nodeTime = self.fileNode.lastRenderTime,
                          let playerTime = self.fileNode.playerTime(forNodeTime: nodeTime) else { return }
                    let played = Double(self.localStartFrame + playerTime.sampleTime) / max(1, file.processingFormat.sampleRate)
                    self.currentTime = max(0, min(played, self.duration))
                } else {
                    self.currentTime = cm.seconds.isFinite ? cm.seconds : 0
                    if let d = self.streamPlayer.currentItem?.duration.seconds, d.isFinite, d > 0 {
                        self.duration = d
                    }
                }
                for seg in self.sponsorSegments where self.lastSkippedId != seg.id {
                    if self.currentTime >= seg.start && self.currentTime < seg.end - 0.5 {
                        self.lastSkippedId = seg.id
                        self.seek(to: seg.end)
                    }
                }
            }
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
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
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: e.positionTime) }
            return .success
        }
    }

    private func updateNowPlaying(artwork: UIImage?) {
        guard let track = currentTrack else { return }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyTitle] = track.title
        info[MPMediaItemPropertyArtist] = track.artist
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? console.speed : 0
        if let artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
