import AVFoundation
import Speech
import Observation

/// Speech is opt-in per recording. Only local recognition is accepted and
/// the user always gets a chance to edit the transcript before sending.
@MainActor @Observable final class VoiceInput: NSObject, AVSpeechSynthesizerDelegate {
    private let engine = AVAudioEngine()
    private let reader = AVSpeechSynthesizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var token = UUID()
    private var installed = false
    private(set) var active = false
    private(set) var playing = false
    var issue: String?

    func listen(zh: Bool, update: @escaping @MainActor (String) -> Void) {
        stop()
        issue = nil
        guard Bundle.main.object(forInfoDictionaryKey:"NSMicrophoneUsageDescription") != nil else {
            issue = zh ? "请在 Axiligence.app 中使用听写。" : "Open Axiligence.app for dictation."
            return
        }
        active = true
        let generation = token
        Task { [self] in
            let allowed = await AVCaptureDevice.requestAccess(for:.audio)
            guard generation == token else { return }
            let authorized = allowed ? await Self.authorize() : false
            guard generation == token else { return }
            guard authorized else {
                issue = zh ? "请允许麦克风和语音识别访问。" : "Allow microphone and speech recognition access."
                stop()
                return
            }
            guard let recognizer = SFSpeechRecognizer(locale:Locale(identifier:zh ? "zh-CN" : "en-US")),
                  recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
                issue = zh ? "当前语言的端侧听写不可用。" : "On-device dictation is unavailable for this language."
                stop()
                return
            }
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.requiresOnDeviceRecognition = true
            req.shouldReportPartialResults = true
            request = req
            let node = engine.inputNode
            let format = node.outputFormat(forBus:0)
            guard format.sampleRate > 0 && format.channelCount > 0 else {
                issue = zh ? "没有可用的麦克风。" : "No microphone available."
                stop()
                return
            }
            Self.tap(node,req)
            installed = true
            do { try engine.start() } catch { issue = error.localizedDescription; stop(); return }
            task = Self.recognize(recognizer,req) { [weak self] text,done,error in
                guard let self, self.token == generation else { return }
                if let text { update(text) }
                if let error { self.issue = error }
                if done || error != nil { self.stop() }
            }
        }
    }
    nonisolated private static func authorize() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning:$0 == .authorized) }
        }
    }
    nonisolated private static func tap(_ input: AVAudioInputNode,_ req:SFSpeechAudioBufferRecognitionRequest) {
        input.installTap(onBus:0,bufferSize:1024,format:nil) { buffer,_ in req.append(buffer) }
    }
    nonisolated private static func recognize(_ recognizer:SFSpeechRecognizer,_ request:SFSpeechAudioBufferRecognitionRequest,
        report:@escaping @MainActor @Sendable (String?,Bool,String?) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with:request) { result,error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal == true
            let reason = error?.localizedDescription
            Task { @MainActor in report(text,final,reason) }
        }
    }
    func stop() {
        token = UUID()
        active = false
        if installed {
            engine.stop()
            engine.inputNode.removeTap(onBus:0)
            installed = false
        }
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
    }
    func read(_ text:String,zh:Bool) {
        guard !text.isEmpty else { return }
        reader.delegate = self
        let utterance = AVSpeechUtterance(string:text)
        utterance.voice = AVSpeechSynthesisVoice(language:zh ? "zh-CN" : "en-US")
        playing = true
        reader.speak(utterance)
    }
    func silence() {
        reader.stopSpeaking(at:.immediate)
        playing = false
    }
    nonisolated func speechSynthesizer(_ synthesizer:AVSpeechSynthesizer,didFinish utterance:AVSpeechUtterance) {
        Task { @MainActor in self.playing = false }
    }
}
