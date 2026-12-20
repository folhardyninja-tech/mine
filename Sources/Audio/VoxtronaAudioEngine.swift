import AVFoundation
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
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var repeatMode: RepeatMode = .off
    var isShuffled = false
    var console = AudioConsoleState()
    var lyrics: LyricsResult?
    var activeStreamLabel = "READY"
    var palette: ArtworkPalette = .from(collab: CollabPack.all[0])
    var errorMessage: String?

    private let streamPlayer = AVPlayer()
    private var timeObserver: Any?
    private let dspEngine = AVAudioEngine()
    private let fileNode = AVAudioPlayerNode()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 10)
    private let warmthNode = AVAudioUnitEQ(numberOfBands: 2)
    private let reverbNode = AVAudioUnitReverb()
    private let pitchNode = AVAudioUnitTimePitch()
    private let ambient = AmbientSoundscapeEngine()

    private var useLocalDSP = false
    private var audioFile: AVAudioFile?
    private var localStartFrame: AVAudioFramePosition = 0
    private var playbackToken = UUID()
    private var sponsorSegments: [SponsorSegment] = []
    private var lastSkippedId: String?

    init() {
        configureAudioSession()
        configureDSPGraph()
        configureRemoteCommands()
        observeTime()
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
        warmthNode.bands[0].filterType = .lowShelf
        warmthNode.bands[0].frequency = 180
        warmthNode.bands[0].gain = 0
        warmthNode.bands[0].bypass = false
        warmthNode.bands[1].filterType = .highShelf
        warmthNode.bands[1].frequency = 9500
        warmthNode.bands[1].gain = 0
        warmthNode.bands[1].bypass = false
        reverbNode.wetDryMix = 0

        dspEngine.attach(fileNode)
        dspEngine.attach(eqNode)
        dspEngine.attach(warmthNode)
        dspEngine.attach(reverbNode)
        dspEngine.attach(pitchNode)
        dspEngine.connect(fileNode, to: eqNode, format: nil)
        dspEngine.connect(eqNode, to: warmthNode, format: nil)
        dspEngine.connect(warmthNode, to: reverbNode, format: nil)
        dspEngine.connect(reverbNode, to: pitchNode, format: nil)
        dspEngine.connect(pitchNode, to: dspEngine.mainMixerNode, format: nil)
    }

    func applyConsole() {
        for i in 0..<min(10, console.bandGains.count) {
            eqNode.bands[i].gain = console.eqEnabled ? console.bandGains[i] : 0
        }
        eqNode.globalGain = console.headroomDb
        warmthNode.bands[0].gain = console.warmth * 4.5
        warmthNode.bands[1].gain = console.warmth * 1.5

        switch console.reverbSpace {
        case .off:
            reverbNode.wetDryMix = 0
        case .room:
            reverbNode.loadFactoryPreset(.smallRoom)
            reverbNode.wetDryMix = console.reverbMix
        case .hall:
            reverbNode.loadFactoryPreset(.mediumHall)
            reverbNode.wetDryMix = console.reverbMix
        case .plate:
            reverbNode.loadFactoryPreset(.plate)
            reverbNode.wetDryMix = console.reverbMix
        case .cathedral:
            reverbNode.loadFactoryPreset(.cathedral)
            reverbNode.wetDryMix = console.reverbMix
        }

        pitchNode.rate = console.speed
        pitchNode.pitch = console.pitchSemitones * 100
        if !useLocalDSP && isPlaying {
            streamPlayer.rate = console.speed
        }
        ambient.update(rain: console.rainVolume, vinyl: console.vinylVolume, wind: console.windVolume)
    }

    func play(_ track: Track, queue newQueue: [Track]? = nil, store: PersistenceStore? = nil) {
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
        errorMessage = nil
        lyrics = nil
        sponsorSegments = []
        lastSkippedId = nil
        isBuffering = true
        currentTime = 0
        duration = track.duration

        streamPlayer.pause()
        fileNode.stop()
        store?.recordPlay(track)

        let quality = store?.streamingQuality ?? .auto
        let sponsorBlock = store?.sponsorBlockEnabled ?? true
        let preferredLyrics = store?.primaryLyricsProvider ?? .lrclib
        let downloadedItem = store?.isDownloaded(track.id)

        Task {
            if let artURL = track.artworkURL,
               let (imgData, _) = try? await URLSession.shared.data(from: artURL),
               let img = UIImage(data: imgData),
               self.playbackToken == token {
                self.palette = ArtworkColorExtractor.extract(from: img)
                self.updateNowPlaying(artwork: img)
            }

            async let lyrTask = LyricsService.shared.fetchLyrics(for: track, preferred: preferredLyrics)
            if sponsorBlock && !track.isLocal && downloadedItem == nil {
                let segs = await SponsorBlockClient.shared.fetchSegments(videoId: track.id)
                if self.playbackToken == token { self.sponsorSegments = segs }
            }

            if let localName = downloadedItem?.audioFileName ?? (track.isLocal ? track.localFileName : nil) {
                playLocalFile(name: localName, token: token)
            } else {
                do {
                    let info = try await InnerTubeClient.shared.fetchPlayer(videoId: track.id, quality: quality)
                    guard self.playbackToken == token else { return }
                    useLocalDSP = false
                    activeStreamLabel = info.label
                    let item = AVPlayerItem(url: info.url)
                    streamPlayer.replaceCurrentItem(with: item)
                    streamPlayer.playImmediately(atRate: console.speed)
                    isPlaying = true
                } catch {
                    guard self.playbackToken == token else { return }
                    errorMessage = "Gagal memuat stream: \(error.localizedDescription)"
                    isPlaying = false
                }
            }
            guard self.playbackToken == token else { return }
            isBuffering = false
            lyrics = await lyrTask
            updateNowPlaying(artwork: nil)

            if self.queue.count <= 1 && !track.isLocal {
                if let upNext = try? await InnerTubeClient.shared.fetchUpNext(videoId: track.id),
                   self.playbackToken == token {
                    self.queue.append(contentsOf: upNext.prefix(12))
                }
            }
        }
    }

    private func playLocalFile(name: String, token: UUID) {
        let url = PersistenceStore.downloadsDirectory.appendingPathComponent(name)
        guard let file = try? AVAudioFile(forReading: url) else {
            errorMessage = "File lokal tidak ditemukan."
            isPlaying = false
            return
        }
        audioFile = file
        useLocalDSP = true
        localStartFrame = 0
        activeStreamLabel = "DSP · \(url.pathExtension.uppercased())"
        duration = Double(file.length) / file.processingFormat.sampleRate
        if !dspEngine.isRunning { try? dspEngine.start() }
        applyConsole()
        fileNode.scheduleFile(file, at: nil) { [weak self] in
            Task { @MainActor in
                guard let self, self.playbackToken == token else { return }
                self.handleTrackEnd()
            }
        }
        fileNode.play()
        isPlaying = true
    }

    func togglePlayPause() {
        if useLocalDSP {
            if isPlaying { fileNode.pause() } else {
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
        currentTime = max(0, time)
        if !useLocalDSP {
            streamPlayer.seek(to: CMTime(seconds: currentTime, preferredTimescale: 600))
        } else if let file = audioFile {
            let sr = file.processingFormat.sampleRate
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

    func next() {
        guard !queue.isEmpty else { return }
        queueIndex = isShuffled ? Int.random(in: 0..<queue.count) : (queueIndex + 1) % queue.count
        play(queue[queueIndex])
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 4 { seek(to: 0); return }
        queueIndex = (queueIndex - 1 + queue.count) % queue.count
        play(queue[queueIndex])
    }

    private func handleTrackEnd() {
        if repeatMode == .one, let t = currentTrack {
            play(t)
        } else if queueIndex < queue.count - 1 || repeatMode == .all {
            next()
        } else {
            isPlaying = false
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
                    let played = Double(self.localStartFrame + playerTime.sampleTime) / file.processingFormat.sampleRate
                    self.currentTime = max(0, min(played, self.duration))
                    return
                }
                self.currentTime = cm.seconds.isFinite ? cm.seconds : 0
                if let d = self.streamPlayer.currentItem?.duration.seconds, d.isFinite, d > 0 {
                    self.duration = d
                    if self.currentTime >= d - 0.35 && self.isPlaying {
                        self.handleTrackEnd()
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
