import AppKit
import ScreenCaptureKit
import AVFoundation

extension NSScreen {
    var id: CGDirectDisplayID { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID }
}
enum Phase: String {
    case pausing = "Pausando", paused = "En pausa", ready = "Listo", preparing = "Preparando", live = "Grabando", saving = "Guardando"
}

@MainActor final class Recorder: NSObject, ObservableObject, SCRecordingOutputDelegate, SCStreamDelegate {
    let controls = ControlWindow()
    let labels = DisplayLabels()
    let camera = Camera()
    let folder = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].appendingPathComponent("Balero")
    @Published var screens = NSScreen.screens
    @Published var display = NSScreen.main?.id ?? 0
    @Published var cameras = [AVCaptureDevice]()
    @Published var microphones = [AVCaptureDevice]()
    @Published var mic = UserDefaults.standard.string(forKey: "mic") ?? AVCaptureDevice.default(for: .audio)?.uniqueID ?? "" {
        didSet { UserDefaults.standard.set(mic, forKey: "mic") }
    }
    @Published var lens = ""
    @Published var blurFailed = false
    @Published var blur = UserDefaults.standard.double(forKey: "backgroundBlur") {
        didSet {
            UserDefaults.standard.set(blur, forKey: "backgroundBlur")
            camera.setBlur(blur)
        }
    }
    @Published var size: CGFloat = 180 { didSet { camera.resize(size) } }
    @Published var system = true
    @Published var phase = Phase.ready
    @Published var seconds = 0
    @Published var bytes: Int64 = 0
    @Published var free: Int64?
    @Published var note = ""
    @Published var screenAllowed = CGPreflightScreenCaptureAccess()

    func checkScreenPermission() {
        screenAllowed = CGPreflightScreenCaptureAccess()
    }

    func requestScreenPermission() {
        NSApp.activate(ignoringOtherApps: true)
        if CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() {
            checkScreenPermission()
            if screenAllowed { note = "" ; return }
        }
        note = "Activá Balero en Grabación de audio del sistema y pantalla. Después cerrá y volvé a abrir Balero."
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
    @Published var shortcut = "⌃⌥B"
    private var stream: SCStream?
    private let levels = LevelMeter()
    lazy var studio = Studio(self)
    lazy var library = Library(self)
    @Published var presenting = false
    @Published var wheelShortcut = WheelShortcut(rawValue: UserDefaults.standard.string(forKey:"wheel") ?? "") ?? .tools {
        didSet { UserDefaults.standard.set(wheelShortcut.rawValue, forKey:"wheel"); studio.register() }
    }
    @Published var zoomMode = ZoomMode(rawValue: UserDefaults.standard.string(forKey:"zoomMode") ?? "") ?? .manual {
        didSet { UserDefaults.standard.set(zoomMode.rawValue, forKey:"zoomMode"); trackZoom() }
    }
    private var tracking: Task<Void,Never>?
    private var cachedBar: SCWindow?
    func showTools(wheel: Bool) {
        if phase == .ready && !presenting { presentation(true) }
        guard studio.activeSession else { return }
        controls.orderOut(nil)
        studio.cancel()
        studio.show(reset:true)
        if wheel { studio.toggleWheel() }
    }

    func presentation(_ start: Bool) {
        guard phase == .ready else { return }
        guard !library.working else { library.show(); return }
        presenting = start
        if start {
            library.hide()
            labels.hide()
            controls.orderOut(nil)
            studio.show(reset:true)
            studio.register()
        } else {
            studio.close()
            controls.present(on:screen)
        }
    }
    private var configuration: SCStreamConfiguration?
    private var partURL: URL?
    private var parts = [URL]()
    private var previousDuration = 0.0
    private var previousBytes: Int64 = 0
    private var lastMic = Date.distantPast
    private var lastSystem = Date.distantPast
    @Published var micLevel = 0.0
    @Published var systemLevel = 0.0
    @Published var zoomed = false

    func rectangle() { studio.choose(.box) }

    func zoom() {
        guard phase == .live, !switching else { return }
        zoomMode = .manual
        setZoom(zoomed ? nil : NSEvent.mouseLocation)
    }

    private func trackZoom() {
        tracking?.cancel()
        guard phase == .live, !hideOnStart, zoomMode != .manual else { return }
        tracking = Task { [weak self] in
            var tracker = ZoomTracker()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(30)) } catch { return }
                guard let self, self.phase == .live else { return }
                if self.switching { continue }
                switch tracker.sample(point: self.studio.autoTarget(), down: NSEvent.pressedMouseButtons & 1 != 0,
                                      time: ProcessInfo.processInfo.systemUptime, mode: self.zoomMode) {
                case .focus(let point): self.setZoom(point)
                case .reset: self.setZoom(nil)
                case nil: break
                }
            }
        }
    }

    func setZoom(_ point: CGPoint?) {
        guard phase == .live, !switching, let screen, let stream,
              let config = configuration else { return }
        let full = CGRect(origin:.zero,size:screen.frame.size)
        let from = config.sourceRect.isEmpty ? full : config.sourceRect
        let to = point.map { ZoomArea.crop(screen:screen.frame,cursor:$0) } ?? full
        switching = true
        Task {
            defer { switching = false }
            do {
                for i in 1...8 {
                    guard self.stream === stream, phase == .live else { return }
                    let t = (1 - cos(CGFloat(i)*CGFloat.pi/8))/2
                    func blend(_ a: CGFloat,_ b: CGFloat) -> CGFloat { a + (b-a)*t }
                    let old = config.sourceRect
                    config.sourceRect = i == 8 && point == nil ? .zero :
                        CGRect(x:blend(from.minX,to.minX),y:blend(from.minY,to.minY),
                               width:blend(from.width,to.width),height:blend(from.height,to.height))
                    do { try await stream.updateConfiguration(config) }
                    catch { config.sourceRect = old; throw error }
                    guard self.stream === stream, phase == .live else { return }
                    zoomed = !config.sourceRect.isEmpty
                    if i < 8 { try await Task.sleep(for:.milliseconds(24)) }
                }
            } catch { note = error.localizedDescription }
        }
    }
    private var recording: SCRecordingOutput?
    var movie: URL?
    let transcript = Transcript()
    var currentFilter: SCContentFilter?
    var moments = Moments()
    @Published var takingShot = false
    @Published var options = false
    @Published var video = VideoQuality(rawValue: UserDefaults.standard.string(forKey: "video") ?? "") ?? .hd {
        didSet { UserDefaults.standard.set(video.rawValue, forKey: "video") }
    }
    @Published var audio = AudioQuality(rawValue: UserDefaults.standard.string(forKey: "audio") ?? "") ?? .normal {
        didSet { UserDefaults.standard.set(audio.rawValue, forKey: "audio") }
    }
    @Published var hideOnStart = UserDefaults.standard.bool(forKey: "autoHide") {
        didSet { UserDefaults.standard.set(hideOnStart, forKey: "autoHide") }
    }
    @Published var clicks = UserDefaults.standard.bool(forKey: "clicks") {
        didSet { UserDefaults.standard.set(clicks, forKey: "clicks") }
    }
    @Published var makeText = UserDefaults.standard.bool(forKey: "text") {
        didSet { UserDefaults.standard.set(makeText, forKey: "text") }
    }
    @Published var missingKeys = [String]()
    var elapsed: Int {
        if let time = recording?.recordedDuration.seconds, time.isFinite, time > 0 { return Int(previousDuration + time) }
        return Int(previousDuration + (started.map { max(0, Date().timeIntervalSince($0)) } ?? 0))
    }
    func preset(meeting: Bool) {
        video = meeting ? .small : .hd
        audio = meeting ? .voice : .normal
        hideOnStart = meeting
        clicks = !meeting
    }
    private var cachedPanel: SCWindow?
    private var started: Date?
    private var warning = ""
    private var quitting = false
    private var exporting = false
    var screen: NSScreen? { screens.first { $0.id == display } }

    @Published var switching = false

    private func filter(for id: CGDirectDisplayID) async throws -> SCContentFilter {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let target = content.displays.first(where: { $0.displayID == id }) else { throw Message("Elegí una pantalla disponible.") }
        if let window = content.windows.first(where: { Int($0.windowID) == controls.windowNumber }) { cachedPanel = window }
        guard let panel = cachedPanel, Int(panel.windowID) == controls.windowNumber else { throw Message("Mostrá el panel para poder excluirlo de la captura.") }
        var excluded = [panel]
        if !hideOnStart {
            let number = studio.panel.windowNumber
            if let bar = content.windows.first(where: { Int($0.windowID) == number }) { cachedBar = bar }
            guard let bar = cachedBar, Int(bar.windowID) == number else {
                throw Message("No se pudo excluir la barra del video. Volvé a intentar.")
            }
            excluded.append(bar)
        }
        return SCContentFilter(display: target, excludingWindows: excluded)
    }

    func select(_ target: NSScreen) {
        guard !switching, phase == .ready || phase == .live else { return }
        guard !zoomed else { note = "Desactivá el zoom antes de cambiar de pantalla."; return }
        studio.cancel()
        studio.canvas.clear()
        labels.hide()
        switching = true
        Task {
            defer { switching = false }
            do {
                if let stream, phase == .live {
                    let next = try await filter(for: target.id)
                    guard self.stream === stream, phase == .live else { return }
                    try await stream.updateContentFilter(next)
                    currentFilter = next
                }
                display = target.id
                if studio.panel.isVisible { studio.show(reset:true) }
                if camera.panel.isVisible {
                    let area = target.visibleFrame
                    camera.panel.setFrameOrigin(NSPoint(x: area.minX+24, y: area.minY+24))
                }
                note = ""
            } catch { note = error.localizedDescription }
        }
    }

    func refresh() {
        screens = NSScreen.screens
        if screen == nil {
            studio.cancel()
            studio.canvas.clear()
            if phase == .ready { display = NSScreen.main?.id ?? 0 }
        }
        if studio.panel.isVisible && !screens.contains(where: { $0.visibleFrame.intersects(studio.panel.frame) }) {
            studio.show(reset:true)
        }
        cameras = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified).devices
        microphones = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
        if !lens.isEmpty && !cameras.contains(where: { $0.uniqueID == lens }) {
            chooseCamera("")
            note = "Se desconectó la cámara."
        }
        if !mic.isEmpty && !microphones.contains(where: { $0.uniqueID == mic }) {
            if phase == .ready { mic = "" }
            note = "Micrófono desconectado. Revisá la entrada."
        }
        tick()
    }

    func chooseCamera(_ id: String) {
        lens = id
        if id.isEmpty { camera.hide(); return }
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard lens == id else { return }
            do {
                guard allowed else { throw Message("Habilitá Cámara en Ajustes del Sistema → Privacidad y seguridad.") }
                guard let device = cameras.first(where: { $0.uniqueID == id }), let screen else { throw Message("No se encontró la cámara o pantalla.") }
                camera.blurError = { [weak self] failed in
                    if self?.blurFailed != failed { self?.blurFailed = failed }
                }
                try camera.show(device, on: screen, size: size, blur: blur)
                note = ""
            } catch {
                camera.hide()
                lens = ""
                note = error.localizedDescription
            }
        }
    }

    func tick() {
        if phase == .live {
            seconds = elapsed
            bytes = previousBytes + Int64(recording?.recordedFileSize ?? 0)
            if Date().timeIntervalSince(lastMic) > 0.4 { micLevel = 0 }
            if Date().timeIntervalSince(lastSystem) > 0.4 { systemLevel = 0 }
        }
        free = (try? FileManager.default.attributesOfFileSystem(forPath: folder.path)[.systemFreeSize] as? NSNumber)?.int64Value
        if phase == .live, let free, free < 500_000_000 {
            warning = "Se detuvo por falta de espacio."
            stop()
        }
    }

    func togglePause() {
        if phase == .paused { start() }
        else if phase == .live { stop(pause: true) }
    }

    func start() {
        let resuming = phase == .paused
        guard phase == .ready || resuming else { return }
        guard !library.working else { library.show(); return }
        checkScreenPermission()
        guard screenAllowed else { requestScreenPermission(); return }
        labels.hide()
        if presenting { presentation(false) }
        library.hide()
        options = false
        phase = .preparing
        note = ""
        if !resuming {
            warning = ""
            previousDuration = 0
            previousBytes = 0
            parts = []
            bytes = 0
            seconds = 0
        }
        Task {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                tick()
                if let free, free < 500_000_000 { throw Message("Liberá espacio para grabar. Se necesitan al menos 500 MB.") }
                if !mic.isEmpty {
                    guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Message("Habilitá Micrófono en Ajustes del Sistema → Privacidad y seguridad.") }
                    guard AVCaptureDevice(uniqueID: mic)?.isConnected == true else { throw Message("Elegí un micrófono conectado.") }
                }
                let filter: SCContentFilter
                if resuming, let currentFilter { filter = currentFilter }
                else {
                    if !hideOnStart {
                        studio.show(reset:true)
                        try await Task.sleep(for:.milliseconds(100))
                    }
                    filter = try await self.filter(for: display)
                }
                currentFilter = filter
                let config = SCStreamConfiguration()
                (config.width, config.height) = video.dimensions(filter.contentRect.size, density: CGFloat(filter.pointPixelScale))
                config.minimumFrameInterval = CMTime(value: 1, timescale: video.fps)
                config.showMouseClicks = clicks
                if clicks { config.pixelFormat = kCVPixelFormatType_32BGRA }
                config.sampleRate = 48000
                config.channelCount = audio.channels
                config.showsCursor = true
                config.scalesToFit = true
                config.preservesAspectRatio = true
                config.capturesAudio = system
                config.excludesCurrentProcessAudio = true
                config.captureMicrophone = !mic.isEmpty
                if !mic.isEmpty { config.microphoneCaptureDeviceID = mic }
                if resuming, let configuration {
                    config.width = configuration.width
                    config.height = configuration.height
                }
                configuration = config
                let session = SCStream(filter: filter, configuration: config, delegate: self)
                levels.report = { [weak self] source, microphone, value in
                    guard let self, self.stream === source, self.phase == .live else { return }
                    if microphone { self.micLevel = value; self.lastMic = Date() }
                    else { self.systemLevel = value; self.lastSystem = Date() }
                }
                if system { try session.addStreamOutput(levels, type: .audio, sampleHandlerQueue: levels.queue) }
                if !mic.isEmpty { try session.addStreamOutput(levels, type: .microphone, sampleHandlerQueue: levels.queue) }
                let file = SCRecordingOutputConfiguration()
                let stamp = DateFormatter()
                stamp.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
                file.outputURL = folder.appendingPathComponent("Balero " + stamp.string(from: Date()) + ".mp4")
                if resuming, let movie {
                    file.outputURL = movie.deletingPathExtension().appendingPathExtension("parte-\(UUID().uuidString).mp4")
                }
                let output = SCRecordingOutput(configuration: file, delegate: self)
                try session.addRecordingOutput(output)
                if !resuming {
                    moments = Moments()
                    movie = file.outputURL
                }
                partURL = resuming ? file.outputURL : nil
                recording = output
                stream = session
                try await session.startCapture()
            } catch {
                checkScreenPermission()
                if resuming && !quitting {
                    phase = .paused
                    stream = nil
                    recording = nil
                    note = error.localizedDescription
                    return
                }
                complete(error.localizedDescription + (screenAllowed ? "" : " Revisá el permiso de grabación de pantalla y volvé a abrir Balero."))
            }
        }
    }

    func stop(pause: Bool = false) {
        if phase == .paused && !pause {
            phase = .saving
            Task { await finish() }
            return
        }
        guard phase == .live, let stream else { return }
        studio.cancel()
        studio.canvas.clear()
        zoomed = false
        micLevel = 0
        systemLevel = 0
        phase = pause ? .pausing : .saving
        tracking?.cancel()
        studio.register()
        if studio.panel.isVisible { studio.setPalette(false) }
        Task {
            do { try await stream.stopCapture() }
            catch {
                if self.stream === stream && !exporting { complete(error.localizedDescription) }
            }
        }
    }
    func requestQuit() {
        quitting = true
        if phase == .live || phase == .paused { stop() }
    }
    private func complete(_ message: String) {
        note = message
        zoomed = false
        configuration = nil
        currentFilter = nil
        stream = nil
        recording = nil
        started = nil
        exporting = false
        let restore = studio.panel.isVisible && !quitting
        phase = .ready
        tracking?.cancel()
        studio.close()
        if restore { controls.present(on:screen) }
        if quitting { NSApp.reply(toApplicationShouldTerminate: true) }
    }
    nonisolated func recordingOutputDidStartRecording(_ output: SCRecordingOutput) {
        Task { @MainActor in
            guard recording === output, phase == .preparing else { return }
            started = Date()
            phase = .live
            controls.orderOut(nil)
            if !hideOnStart { studio.show(); studio.register(); trackZoom() }
            if quitting { stop() }
        }
    }
    nonisolated func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) {
        Task { @MainActor in
            guard recording === output, !exporting else { return }
            if let partURL { parts.append(partURL) }
            previousBytes += Int64(output.recordedFileSize)
            let duration = output.recordedDuration.seconds
            previousDuration += duration.isFinite && duration > 0 ? duration : (started.map { Date().timeIntervalSince($0) } ?? 0)
            bytes = previousBytes
            seconds = Int(previousDuration)
            recording = nil
            stream = nil
            started = nil
            if phase == .pausing && !quitting {
                phase = .paused
                note = "En pausa · ⌃⌥P para continuar"
                return
            }
            await finish()
        }
    }
    private func finish() async {
        guard let movie, !exporting else { return }
        exporting = true
        phase = .saving
        do {
            let sound = system || !mic.isEmpty
            try await Media.finish(movie, quality: audio, additional: parts, sound: sound)
            if sound && makeText && !quitting {
                if transcript.busy { warning += " Transcripción ocupada. Elegí el M4A en Opciones cuando termine." }
                else { transcript.start(movie.deletingPathExtension().appendingPathExtension("m4a")) }
            }
            bytes = Int64((try? movie.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? Int(bytes))
            complete(warning.isEmpty ? (sound ? "MP4 y M4A guardados en Películas/Balero." : "MP4 sin audio guardado en Películas/Balero.") : warning)
        } catch { complete("Revisá los archivos en Balero. " + error.localizedDescription) }
    }
    nonisolated func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in
            guard recording === output else { return }
            let session = stream
            if partURL != nil && !quitting {
                phase = .paused
                recording = nil
                stream = nil
                started = nil
                tracking?.cancel()
                studio.close()
                if !hideOnStart { studio.show(reset:true) }
                note = "Se interrumpió el último tramo. Podés guardar los anteriores. " + error.localizedDescription
            } else { complete(error.localizedDescription) }
            try? await session?.stopCapture()
        }
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            guard self.stream === stream else { return }
            warning = error.localizedDescription
            phase = .saving
            try? await Task.sleep(for: .seconds(5))
            if self.stream === stream && !exporting { complete(warning) }
        }
    }
}
