import SwiftUI
import AVKit
import UniformTypeIdentifiers

@MainActor final class Library: NSObject, ObservableObject, NSWindowDelegate {
    unowned let model: Recorder
    let player = AVPlayer()
    private(set) var window: NSWindow?
    @Published var movies = [URL]()
    @Published var selection: URL?
    @Published var duration = 0.0
    @Published var start = 0.0
    @Published var end = 0.0
    @Published var title = ""
    @Published var top = false
    @Published var audio = false
    @Published var working = false
    @Published var status = ""
    @Published var text = ""
    @Published var marks = ""
    private var loading: Task<Void,Never>?
    private let folder: URL
    init(_ model: Recorder, folder: URL? = nil) {
        self.model = model
        self.folder = folder ?? model.folder
    }

    func show() {
        guard model.phase == .ready, !model.presenting else { return }
        if window == nil {
            let w = NSWindow(contentRect:CGRect(x:0,y:0,width:1120,height:720),
                             styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
            w.title = "Balero  ·  Grabaciones"
            w.isReleasedWhenClosed = false
            w.isRestorable = false
            w.contentMinSize = CGSize(width:830,height:510)
            w.delegate = self
            let host = NSHostingView(rootView:LibraryView(library:self, transcript:model.transcript))
            host.sizingOptions = []
            w.contentView = host
            w.appearance = NSAppearance(named:.darkAqua)
            window = w
            if let frame = NSScreen.main?.visibleFrame {
                w.setContentSize(CGSize(width:min(1120,frame.width),height:min(720,frame.height-38)))
            }
            w.center()
        }
        refresh()
        model.controls.orderOut(nil)
        if let window {
            if window.isMiniaturized { window.deminiaturize(nil) }
            if let area = (model.controls.screen ?? NSScreen.main)?.visibleFrame, !area.contains(window.frame) {
                window.setFrame(window.constrainFrameRect(window.frame,to:model.controls.screen ?? NSScreen.main),display:true)
            }
            NSApp.activate(ignoringOtherApps:true)
            window.makeKeyAndOrderFront(nil)
        }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { !working }
    func windowWillClose(_ notification: Notification) {
        player.pause()
        if model.phase == .ready && !model.presenting { model.controls.present(on:window?.screen) }
    }
    func hide() { player.pause(); window?.orderOut(nil) }
    func refresh() {
        do {
            movies = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey],options:.skipsHiddenFiles)
                .filter { $0.pathExtension.lowercased() == "mp4" && !$0.lastPathComponent.hasSuffix(".mix.mp4") && !$0.lastPathComponent.contains(".parte-") }
                .sorted { date($0) > date($1) }
            if let selection, movies.contains(selection) { readNotes() }
            else { select(movies.first) }
        } catch { status = error.localizedDescription }
    }
    private func date(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
    func readNotes() {
        text = ""
        marks = ""
        guard let base = selection?.deletingPathExtension() else { return }
        marks = (try? String(contentsOf:base.appendingPathExtension("marcas.txt"),encoding:.utf8)) ?? ""
        let files = (try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey])) ?? []
        let prefix = base.lastPathComponent + "."
        let matches = files.filter { file in
            let name = file.lastPathComponent
            guard name.hasPrefix(prefix), name.hasSuffix(".txt") else { return false }
            let suffix = String(name.dropFirst(prefix.count))
            return suffix == "txt" || suffix == "transcripcion.txt" || Int(suffix.dropLast(4)) != nil
        }
        if let url = matches.max(by:{ date($0) < date($1) }) {
            text = (try? String(contentsOf:url,encoding:.utf8)) ?? ""
        }
    }
    func select(_ url: URL?) {
        loading?.cancel()
        player.pause()
        player.replaceCurrentItem(with:nil)
        selection = url
        duration = 0
        audio = false
        status = ""
        reset()
        readNotes()
        guard let url else { return }
        let asset = AVURLAsset(url:url)
        player.replaceCurrentItem(with:AVPlayerItem(asset:asset))
        loading = Task {
            do {
                let length = try await asset.load(.duration).seconds
                let tracks = try await asset.loadTracks(withMediaType:.audio)
                guard !Task.isCancelled else { return }
                guard length.isFinite, length > 0 else { throw Message("No se pudo leer el video.") }
                duration = length
                end = length
                audio = !tracks.isEmpty
            } catch { if !Task.isCancelled { status = error.localizedDescription } }
        }
    }
    func reset() {
        start = 0
        end = duration
        title = ""
        top = false
        player.currentItem?.forwardPlaybackEndTime = .invalid
        player.currentItem?.videoComposition = nil
    }
    func seek(_ second: Double) {
        player.currentItem?.forwardPlaybackEndTime = .invalid
        player.seek(to:CMTime(seconds:second,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero)
    }
    var position: Double {
        let t = player.currentTime().seconds
        return t.isFinite ? min(duration,max(0,t)) : 0
    }
    func preview() {
        guard let item = player.currentItem else { return }
        player.pause()
        Task {
            do {
                let composition = try await Clip.caption(title,on:item.asset,top:top)
                guard player.currentItem === item else { return }
                item.videoComposition = composition
                seek(start)
                item.forwardPlaybackEndTime = CMTime(seconds:end,preferredTimescale:600)
                player.play()
            } catch { status = error.localizedDescription }
        }
    }
    func save(audioOnly: Bool) {
        guard let source = selection, !working, end > start else { return }
        player.pause()
        let output: URL
        let name = source.deletingPathExtension().lastPathComponent
        if audioOnly {
            let dialog = NSSavePanel()
            dialog.allowedContentTypes = [.mpeg4Audio]
            dialog.nameFieldStringValue = name + " · Audio.m4a"
            guard dialog.runModal() == .OK, let url = dialog.url else { return }
            output = url
        } else {
            var index = 0
            repeat { index += 1 } while FileManager.default.fileExists(atPath:folder.appendingPathComponent(name + " · Edición \(index).mp4").path)
            output = folder.appendingPathComponent(name + " · Edición \(index).mp4")
        }
        working = true
        status = "Exportando…"
        let from = start, to = end, caption = title, above = top
        Task {
            defer { working = false }
            do {
                try await Clip.export(source,to:output,start:from,end:to,title:caption,top:above,audioOnly:audioOnly)
                if !audioOnly { refresh(); select(output) }
                status = "Guardado · " + output.lastPathComponent
            } catch { status = error.localizedDescription }
        }
    }
    func jump(_ time: Double) {
        player.currentItem?.videoComposition = nil
        seek(time)
        player.play()
    }
    func transcribe() {
        guard let selection else { return }
        let file = selection.deletingPathExtension().appendingPathExtension("m4a")
        model.transcript.start(FileManager.default.fileExists(atPath:file.path) ? file : selection)
    }
}

private struct MoviePlayer: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.showsFullScreenToggleButton = true
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

private struct LibraryView: View {
    @ObservedObject var library: Library
    @ObservedObject var transcript: Transcript
    @State private var tab = 0
    @State private var query = ""
    let mint = Color(red:0.48,green:0.91,blue:0.76)
    var valid: Bool { library.end > library.start && library.duration > 0 }
    func stamp(_ t: Double) -> String { clockText(Int(t)) + String(format:".%02d",Int(t*100)%100) }
    var editor: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Button("Inicio aquí") { library.start = library.position }
                Text(stamp(library.start))
                Button("Fin aquí") { library.end = library.position }
                Text(stamp(library.end))
                Spacer()
                Button("Restablecer") { library.reset() }
            }.monospacedDigit()
            if !valid && library.duration > 0 { Text("El final debe quedar después del inicio.").foregroundStyle(.orange) }
            HStack {
                TextField("Texto durante el recorte (opcional)",text:$library.title)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of:library.title) { _,value in if value.count > 100 { library.title = String(value.prefix(100)) } }
                Picker("Posición",selection:$library.top) {
                    Text("Abajo").tag(false)
                    Text("Arriba").tag(true)
                }.labelsHidden().frame(width:100)
            }
            HStack {
                Button("Vista previa") { library.preview() }
                Spacer()
                Button("Guardar audio…") { library.save(audioOnly:true) }.disabled(!library.audio)
                Button("Crear copia MP4") { library.save(audioOnly:false) }.buttonStyle(.borderedProminent)
            }.disabled(!valid)
        }.disabled(library.working)
    }
    var notes: some View {
        let lines = (tab == 1 ? library.text : library.marks).split(separator:"\n").map(String.init)
        return VStack(alignment:.leading) {
            HStack {
                TextField("Buscar",text:$query).textFieldStyle(.roundedBorder)
                if tab == 1 {
                    if transcript.busy { Button("Cancelar transcripción") { transcript.cancel() } }
                    else { Button("Transcribir") { library.transcribe() }.disabled(!library.audio) }
                }
            }
            if tab == 1 && !transcript.status.isEmpty { Text(transcript.status).font(.caption) }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:8) {
                    if lines.isEmpty { Text(tab == 1 ? "Todavía no hay transcripción." : "Sin marcadores.").foregroundStyle(.secondary) }
                    ForEach(lines.indices, id: \.self) { i in
                        let line = lines[i]
                        if query.isEmpty || line.localizedCaseInsensitiveContains(query) {
                            let stamp = String(line.drop(while: { $0 == "[" }).prefix(while: { $0 != " " && $0 != "]" }))
                            let label = tab == 1 ? String(line.split(separator:"]",maxSplits:1).last ?? "") : String(line.dropFirst(stamp.count))
                            Button {
                                if let t = Clip.timestamp(stamp) { library.jump(t) }
                            } label: {
                                HStack(alignment:.top) {
                                    Text(stamp).foregroundStyle(mint).monospacedDigit()
                                    Text(label).multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text("Grabaciones").font(.title3.bold())
                    Spacer()
                    Button { library.refresh() } label: { Image(systemName:"arrow.clockwise") }
                }.padding([.top,.horizontal])
                List(selection:Binding(get:{library.selection},set:{ if let url = $0 { library.select(url) } })) {
                    ForEach(library.movies,id: \.self) { url in
                        Label(url.deletingPathExtension().lastPathComponent,systemImage:"film")
                            .lineLimit(3).padding(.vertical,7).tag(url)
                    }
                }.listStyle(.sidebar).disabled(library.working)
                Button("Abrir carpeta en Finder") { NSWorkspace.shared.open(library.model.folder) }.padding()
            }.frame(width:228)
            Divider()
            VStack(alignment:.leading,spacing:12) {
                if let selected = library.selection {
                    Text(selected.lastPathComponent).font(.headline).lineLimit(1)
                    MoviePlayer(player:library.player).frame(minHeight:180).background(.black).clipShape(RoundedRectangle(cornerRadius:10))
                    Picker("Detalle",selection:$tab) {
                        Text("Editar").tag(0)
                        Text("Transcripción").tag(1)
                        Text("Marcadores").tag(2)
                    }.pickerStyle(.segmented).labelsHidden().onChange(of:tab) { _,_ in query = "" }
                    Group { if tab == 0 { editor } else { notes } }.frame(height:155,alignment:.top)
                } else {
                    ContentUnavailableView("Todavía no hay grabaciones",systemImage:"film",description:Text("Tus videos de Películas/Balero aparecerán acá."))
                }
                HStack {
                    if library.working { ProgressView().controlSize(.small) }
                    Text(library.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }.padding(18).frame(maxWidth:.infinity,maxHeight:.infinity)
        }.tint(mint).preferredColorScheme(.dark)
            .onChange(of:transcript.result) { _,_ in library.readNotes() }
    }
}
