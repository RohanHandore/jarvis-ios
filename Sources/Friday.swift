import AVFoundation
import SwiftUI

/// The glasses lane: hold a conversation with Jarvis through the Ray-Ban Meta mic and
/// speakers, the way Stark talks to FRIDAY. Audio goes to the voice bridge, the bridge
/// transcribes and answers, the answer is spoken back into the glasses.
@MainActor
final class Friday: NSObject, ObservableObject {
    enum Phase: Equatable { case idle, listening, thinking, speaking }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var level: CGFloat = 0
    @Published private(set) var heard: String = ""
    @Published private(set) var said: String = ""
    @Published private(set) var fault: String?
    @Published var handsFree = true
    @Published private(set) var route: String = ""

    private var recorder: AVAudioRecorder?
    private var file: URL?
    private var meter: Timer?
    private var silenceTimer: Timer?
    private var capTimer: Timer?
    private var heardVoice = false
    private let speaker = AVSpeechSynthesizer()
    private var task: URLSessionUploadTask?

    private var levelMonitor: (() -> Void)?
    private var observingRoute = false

    override init() {
        super.init()
        speaker.delegate = self
    }

    // MARK: session

    func primeSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord,
                                    mode: .voiceChat,
                                    options: [.allowBluetooth, .defaultToSpeaker, .duckOthers])
            try session.setActive(true, options: [])
            pickBluetoothInput()
            observeRoute()
        } catch {
            fault = "Audio session refused: \(error.localizedDescription)"
        }
    }

    private func pickBluetoothInput() {
        let session = AVAudioSession.sharedInstance()
        guard let bt = session.availableInputs?.first(where: {
            $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE
        }) else {
            route = session.currentRoute.inputs.first?.portName ?? "Phone"
            return
        }
        try? session.setPreferredInput(bt)
        route = bt.portName
    }

    private func observeRoute() {
        guard !observingRoute else { return }
        observingRoute = true
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.routeChanged() }
        }
    }

    private func routeChanged() {
        pickBluetoothInput()
        // Only a lost input ends the take. setPreferredInput and HFP engaging both fire
        // routeChange during primeSession, so stopping here cut every other turn to an
        // empty clip (the 853-byte silence in voice.log).
        guard phase == .listening else { return }
        let inputs = AVAudioSession.sharedInstance().currentRoute.inputs
        let hasBT = inputs.contains { $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE }
        if !hasBT && recorder?.isRecording != true {
            stopRecording(discard: true)
        }
    }

    // MARK: listening

    func start() {
        guard phase == .idle else { return }
        fault = nil
        heard = ""
        said = ""
        primeSession()

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("friday-\(UUID().uuidString).m4a")
        file = url
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        guard let rec = try? AVAudioRecorder(url: url, settings: settings) else {
            fault = "Could not open the microphone."
            return
        }
        rec.isMeteringEnabled = true
        rec.delegate = self
        guard rec.record() else {
            fault = "The microphone would not start."
            return
        }
        recorder = rec
        heardVoice = false
        phase = .listening
        Haptics.tap()
        startMetering()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.3, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.finishListening() }
        }
        capTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.finishListening() }
        }
    }

    private func startMetering() {
        meter = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let rec = self.recorder else { return }
                rec.updateMeters()
                let db = rec.averagePower(forChannel: 0)
                let norm = max(0, min(1, (db + 52) / 52))
                self.level = CGFloat(pow(norm, 1.8))
                if db > -38 {
                    self.heardVoice = true
                    self.silenceTimer?.invalidate()
                    self.silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.3, repeats: false) { [weak self] _ in
                        Task { @MainActor in self?.finishListening() }
                    }
                }
            }
        }
    }

    func finishListening() {
        guard phase == .listening else { return }
        stopRecording(discard: !heardVoice || (recorder?.currentTime ?? 0) < 0.5)
    }

    private func stopRecording(discard: Bool) {
        meter?.invalidate(); meter = nil
        silenceTimer?.invalidate(); silenceTimer = nil
        capTimer?.invalidate(); capTimer = nil
        let elapsed = recorder?.currentTime ?? 0
        recorder?.stop(); recorder = nil
        level = 0
        guard let url = file else { return }
        file = nil
        if discard {
            try? FileManager.default.removeItem(at: url)
            phase = .idle
            return
        }
        send(url)
    }

    func cancel() {
        task?.cancel(); task = nil
        speaker.stopSpeaking(at: .immediate)
        if recorder != nil { stopRecording(discard: true) }
        phase = .idle
        heard = ""; said = ""
    }

    // MARK: the turn

    private func send(_ url: URL) {
        guard let data = try? Data(contentsOf: url), data.count > 2000 else {
            fault = "That clip was silence, sir."
            phase = .idle
            return
        }
        try? FileManager.default.removeItem(at: url)
        phase = .thinking
        Haptics.thud()

        var request = URLRequest(url: Config.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 240
        let boundary = "jarvis-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"audio\"; filename=\"voice.m4a\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/mp4\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        task = URLSession.shared.uploadTask(with: request, from: body) { [weak self] data, _, error in
            Task { @MainActor in
                guard let self else { return }
                self.task = nil
                if let error, (error as? URLError)?.code != .cancelled {
                    self.fail("No answer: \(error.localizedDescription)")
                    return
                }
                guard let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    self.fail("The bridge sent nothing usable.")
                    return
                }
                if let err = json["error"] as? String {
                    self.fail(err)
                    return
                }
                let text = (json["reply"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                self.heard = (json["transcript"] as? String) ?? ""
                guard !text.isEmpty else {
                    self.fail("No reply came back.")
                    return
                }
                self.speak(text)
            }
        }
        task?.resume()
    }

    private func fail(_ message: String) {
        fault = message
        phase = .idle
        Haptics.error()
    }

    // MARK: speaking

    private func speak(_ text: String) {
        said = text
        phase = .speaking
        let clean = text
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "#", with: "")
        let utter = AVSpeechUtterance(string: clean)
        utter.voice = AVSpeechSynthesisVoice(language: "en-IE")
            ?? AVSpeechSynthesisVoice(language: "en-GB")
        utter.rate = 0.52
        utter.pitchMultiplier = 0.94
        utter.postUtteranceDelay = 0.1
        speaker.speak(utter)
    }

    func stopSpeaking() {
        speaker.stopSpeaking(at: .immediate)
        phase = .idle
    }
}

extension Friday: AVAudioRecorderDelegate, AVSpeechSynthesizerDelegate {
    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in self.fail("Recording failed.") }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.phase = .idle
            if self.handsFree {
                try? await Task.sleep(nanoseconds: 350_000_000)
                if self.phase == .idle { self.start() }
            }
        }
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func thud() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}
