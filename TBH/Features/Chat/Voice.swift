import SwiftUI
import AVFoundation

// Voice notes (Android chat/VoiceRecorder.kt + VoiceNote.kt). Account owner only, 60 s, 2 MB.

let voiceMaxSeconds: Double = 60
private let voiceMinSeconds: Double = 0.7
private let voiceMaxBytes = 2 * 1024 * 1024

// Live level bars while recording. Same numbers as Android chat/VoiceRecorder.kt so both feel alike.
let voiceLevelInterval: TimeInterval = 0.07   // one new bar every 70 ms
let voiceLevelHistory = 80                     // bars kept (more than fit on any phone)

/// Peak microphone power since the last sample, in dBFS (-160...0), to a bar height 0...1. Below -50 dB is silence;
/// the square root lifts normal speech so the bars move clearly without clipping at the top.
func voiceLevel(fromDecibels db: Float) -> CGFloat {
    let linear = max(0, min(1, (CGFloat(db) + 50) / 50))
    return linear.squareRoot()
}

/// Scrolling bars, newest on the right, like WhatsApp. Width decides how many bars show.
struct VoiceLevelBars: View {
    let levels: [CGFloat]
    let color: Color
    private let barWidth: CGFloat = 3
    private let gap: CGFloat = 2
    private let minHeight: CGFloat = 3

    var body: some View {
        Canvas { ctx, size in
            let step = barWidth + gap
            let count = max(1, Int((size.width + gap) / step))
            let shown = Array(levels.suffix(count))
            // Right-aligned: empty slots on the left stay as flat dots until the history fills up.
            let padded = Array(repeating: CGFloat(0), count: count - shown.count) + shown
            for (i, l) in padded.enumerated() {
                let h = max(minHeight, l * size.height)
                let x = size.width - CGFloat(count - i) * step + gap
                let rect = CGRect(x: x, y: (size.height - h) / 2, width: barWidth, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: .color(color.opacity(i < count - shown.count ? 0.3 : 0.9)))
            }
        }
    }
}

enum VoicePhase: Equatable {
    case idle
    case recording(started: Date)
    case preview(file: URL, durationMs: Int64)
}

@MainActor
final class VoiceRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published private(set) var phase: VoicePhase = .idle
    @Published private(set) var level: CGFloat = 0
    /// Recent microphone levels (0...1), oldest first, newest last. Drives the live bars.
    @Published private(set) var levels: [CGFloat] = []
    private var recorder: AVAudioRecorder?
    private var file: URL?
    private var meter: Timer?

    /// Asks for the microphone the first time; false when denied.
    func requestPermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioSession.sharedInstance().requestRecordPermission { cont.resume(returning: $0) }
        }
    }

    func start() -> Bool {
        stopRecorder(discard: true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rec_\(Int(Date().timeIntervalSince1970 * 1000)).m4a")
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
            let rec = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ])
            rec.delegate = self
            rec.isMeteringEnabled = true
            guard rec.record(forDuration: voiceMaxSeconds) else { return false }
            recorder = rec; file = url
            phase = .recording(started: Date())
            levels = []
            meter = Timer.scheduledTimer(withTimeInterval: voiceLevelInterval, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let r = self.recorder else { return }
                    r.updateMeters()
                    let l = voiceLevel(fromDecibels: r.peakPower(forChannel: 0))
                    self.level = l
                    self.levels.append(l)
                    if self.levels.count > voiceLevelHistory { self.levels.removeFirst(self.levels.count - voiceLevelHistory) }
                }
            }
            Haptics.medium()
            return true
        } catch {
            try? FileManager.default.removeItem(at: url)
            phase = .idle
            return false
        }
    }

    /// Ends the recording and shows the preview. False when too short or too big.
    @discardableResult
    func stop() -> Bool {
        guard case .recording(let started) = phase else { return false }
        let duration = min(Date().timeIntervalSince(started), voiceMaxSeconds)
        let target = file
        stopRecorder(discard: false)
        let size = (target.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? Int }) ?? 0
        guard let target, duration >= voiceMinSeconds, size > 0, size <= voiceMaxBytes else {
            if let target { try? FileManager.default.removeItem(at: target) }
            phase = .idle
            return false
        }
        Haptics.soft()
        phase = .preview(file: target, durationMs: Int64(duration * 1000))
        return true
    }

    func discard() {
        stopRecorder(discard: true)
        if case .preview(let f, _) = phase { try? FileManager.default.removeItem(at: f) }
        phase = .idle
    }

    func take() -> (URL, Int64)? {
        guard case .preview(let f, let ms) = phase else { return nil }
        phase = .idle
        return (f, ms)
    }

    private func stopRecorder(discard: Bool) {
        meter?.invalidate(); meter = nil
        level = 0
        levels = []
        guard let r = recorder else { return }
        recorder = nil
        r.stop()
        if discard, let f = file { try? FileManager.default.removeItem(at: f) }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in if case .recording = self.phase { self.stop() } }
    }
}

/// One voice note playing at a time across the app.
@MainActor
final class VoicePlayback: ObservableObject {
    static let shared = VoicePlayback()
    @Published private(set) var current: String?
    @Published private(set) var position: Double = 0
    @Published private(set) var loading: String?
    @Published private(set) var failed: Set<String> = []
    private var player: AVPlayer?
    private var observer: Any?
    private var endObserver: NSObjectProtocol?

    func toggle(id: String, path: String?, localFile: String?) {
        if current == id, let p = player {
            if p.timeControlStatus == .playing { p.pause(); objectWillChange.send() } else { p.play(); objectWillChange.send() }
            return
        }
        stop()
        loading = id
        Task {
            do {
                let url: URL
                if let f = localFile, FileManager.default.fileExists(atPath: f) { url = URL(fileURLWithPath: f) }
                else if let p = path { url = try await ChatApi.signedVoiceURL(p) }
                else { throw URLError(.fileDoesNotExist) }
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try? AVAudioSession.sharedInstance().setActive(true)
                let item = AVPlayerItem(url: url)
                let p = AVPlayer(playerItem: item)
                player = p; current = id; loading = nil; position = 0
                observer = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { [weak self] t in
                    Task { @MainActor in self?.position = t.seconds }
                }
                endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
                    Task { @MainActor in self?.stop() }
                }
                p.play()
            } catch {
                loading = nil
                failed.insert(id)
            }
        }
    }

    var isPlaying: Bool { player?.timeControlStatus == .playing || player?.rate ?? 0 > 0 }

    func stop() {
        if let o = observer { player?.removeTimeObserver(o) }
        if let e = endObserver { NotificationCenter.default.removeObserver(e) }
        observer = nil; endObserver = nil
        player?.pause(); player = nil
        current = nil; position = 0
    }
}

private func formatVoice(_ ms: Int64) -> String {
    let s = max(0, ms / 1000)
    return String(format: "%d:%02d", s / 60, s % 60)
}

/// Play/pause, progress and time, sized for a bubble.
struct VoiceNoteView: View {
    let id: String
    let path: String?
    let durationMs: Int64?
    let isMe: Bool
    var localFile: String? = nil
    @ObservedObject private var playback = VoicePlayback.shared
    @Environment(\.tbh) private var c

    var body: some View {
        let fg = isMe ? c.onPrimaryButton : c.primaryButton
        let mine = playback.current == id
        let playing = mine && playback.isPlaying
        let total = Double(durationMs ?? 0) / 1000
        let progress = mine && total > 0 ? min(1, playback.position / total) : 0
        let failed = playback.failed.contains(id)
        HStack(spacing: 10) {
            Button { Haptics.tap(); playback.toggle(id: id, path: path, localFile: localFile) } label: {
                ZStack {
                    Circle().fill(fg.opacity(0.12))
                    if playback.loading == id { ProgressView().tint(fg).scaleEffect(0.7) }
                    else {
                        Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 14, weight: .bold))
                            .foregroundColor(fg.opacity(failed ? 0.4 : 1))
                    }
                }
                .frame(width: 32, height: 32)
            }
            .buttonStyle(PressableStyle(scale: 0.85))
            .disabled(failed)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(fg.opacity(0.25))
                    Capsule().fill(fg).frame(width: g.size.width * progress)
                        .animation(.linear(duration: 0.1), value: progress)
                }
            }
            .frame(height: 3)
            Text(failed ? "–" : formatVoice(mine && playback.position > 0 ? Int64(playback.position * 1000) : (durationMs ?? 0)))
                .font(.outfit(size: 12)).foregroundColor(fg.opacity(0.8)).monospacedDigit()
        }
        .frame(width: 200)
        .padding(.horizontal, 10).padding(.vertical, 8)
    }
}

/// Mic button in place of the send arrow.
struct MicButton: View {
    @ObservedObject var recorder: VoiceRecorder
    let onBeforeRecord: () -> Void
    @Environment(\.tbh) private var c
    var body: some View {
        Button {
            onBeforeRecord()
            Task {
                guard await recorder.requestPermission() else {
                    ToastCenter.shared.show(LanguageManager.shared.texts.chat.voiceMicDenied, error: true); return
                }
                if !recorder.start() { ToastCenter.shared.show(LanguageManager.shared.texts.chat.actionFailed, error: true) }
            }
        } label: {
            Image(systemName: "mic.fill").font(.system(size: 18, weight: .semibold)).foregroundColor(c.onPrimaryButton)
                .frame(width: 44, height: 44).background(Circle().fill(c.primaryButton))
        }
        .buttonStyle(PressableStyle(scale: 0.88))
        .transition(.scale.combined(with: .opacity))
    }
}

/// Replaces the composer row while recording (timer, live level, stop) or previewing (play, delete, send).
struct VoiceComposerRow: View {
    @ObservedObject var recorder: VoiceRecorder
    let onSend: (URL, Int64) -> Void
    @Environment(\.tbh) private var c
    @State private var blink = false

    var body: some View {
        HStack(spacing: 8) {
            roundIcon("trash", tint: c.danger, bg: c.mist) { recorder.discard() }
            switch recorder.phase {
            case .recording(let started):
                HStack(spacing: 10) {
                    Circle().fill(c.danger).frame(width: 10, height: 10).opacity(blink ? 0.3 : 1)
                        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { blink = true } }
                    TimelineView(.periodic(from: started, by: 0.2)) { ctx in
                        let s = min(60, Int(ctx.date.timeIntervalSince(started)))
                        Text(String(format: "%d:%02d", s / 60, s % 60)).font(.outfit(size: 15)).foregroundColor(c.textPrimary).monospacedDigit()
                    }
                    VoiceLevelBars(levels: recorder.levels, color: c.textPrimary)
                        .frame(height: 26)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 16).frame(height: 44)
                .background(Capsule().fill(c.mist))
                Button {
                    if !recorder.stop() { ToastCenter.shared.show(LanguageManager.shared.texts.chat.voiceTooShort) }
                } label: {
                    RoundedRectangle(cornerRadius: 3).fill(Color.white).frame(width: 14, height: 14)
                        .frame(width: 44, height: 44).background(Circle().fill(c.danger))
                }
                .buttonStyle(PressableStyle(scale: 0.88))
            case .preview(let file, let ms):
                VoiceNoteView(id: "preview-\(file.lastPathComponent)", path: nil, durationMs: ms, isMe: false, localFile: file.path)
                    .background(Capsule().fill(c.mist))
                    .frame(maxWidth: .infinity)
                roundIcon("arrow.up", tint: c.onPrimaryButton, bg: c.primaryButton) {
                    VoicePlayback.shared.stop()
                    if let t = recorder.take() { onSend(t.0, t.1) }
                }
            case .idle:
                EmptyView()
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func roundIcon(_ icon: String, tint: Color, bg: Color, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundColor(tint)
                .frame(width: 44, height: 44).background(Circle().fill(bg))
        }
        .buttonStyle(PressableStyle(scale: 0.88))
    }
}
