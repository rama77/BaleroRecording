import SwiftUI
import AVKit
import UniformTypeIdentifiers

@MainActor final class Library: NSObject, ObservableObject {
    unowned let model: Recorder
    let player = AVPlayer()
    @Published var movies = [URL]()
    @Published var selection: URL?
    var audioOnly: Bool { selection?.pathExtension.lowercased() == "m4a" }
    @Published var duration = 0.0
    @Published var start = 0.0
    @Published var end = 0.0
    @Published var titles = [VideoText]() { didSet { refreshText() } }
    @Published var activeText: UUID?
    @Published var ranges = [ClipRange]()
    private var drafts = [URL: ([VideoText], [ClipRange], Double, Double)]()
    private var rendering: Task<Void,Never>?
    private var exporting: Task<Void,Never>?
    func cancelExport() { exporting?.cancel() }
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
        refresh()
        let host = NSHostingView(rootView:LibraryView(library:self, transcript:model.transcript))
        host.sizingOptions = []
        model.controls.showLibrary(host) { [weak self] in self?.hide() }
    }
    func hide() {
        guard !working else { return }
        player.pause()
        model.controls.showRecorder()
    }
    func manage(deleting: Bool) {
        guard let selected = selection, !working, !model.transcript.busy else { return }
        player.pause()
        do {
            let group = try RecordingFiles(selected)
            let names = group.files.map(\.lastPathComponent)
            let alert = NSAlert()
            alert.messageText = deleting ? "¿Mover a la Papelera?" : "Renombrar grabación"
            alert.informativeText = deleting ? "Se moverán estos archivos junto con la grabación." : "Escribí un nombre sin extensión. También se actualizarán los archivos asociados."
            let field = NSTextField(string:selected.deletingPathExtension().lastPathComponent)
            if deleting {
                alert.alertStyle = .warning
                let list = NSScrollView(frame:NSRect(x:0,y:0,width:370,height:min(180,24*max(2,names.count))))
                let text = NSTextView(frame:list.bounds)
                text.isEditable = false
                text.string = names.joined(separator:"\n")
                text.isVerticallyResizable = true
                list.hasVerticalScroller = true
                list.documentView = text
                alert.accessoryView = list
            } else {
                field.frame = NSRect(x:0,y:0,width:340,height:25)
                alert.accessoryView = field
                alert.window.initialFirstResponder = field
            }
            let confirm = alert.addButton(withTitle:deleting ? "Mover a la Papelera" : "Renombrar")
            confirm.hasDestructiveAction = deleting
            alert.addButton(withTitle:"Cancelar").keyEquivalent = "\u{1b}"
            alert.beginSheetModal(for:model.controls) { [weak self] response in
                guard response == .alertFirstButtonReturn, let self else { return }
                do {
                    let current = try RecordingFiles(selected)
                    guard current.files == group.files else { throw Message("Los archivos cambiaron. Volvé a intentar.") }
                    if deleting {
                        try group.trash()
                        self.refresh()
                        self.drafts[selected] = nil
                        self.status = "Grabación enviada a la Papelera."
                    } else {
                        let renamed = try group.rename(field.stringValue)
                        self.select(renamed.absoluteURL)
                        self.drafts[renamed.absoluteURL] = self.drafts.removeValue(forKey:selected)
                        self.refresh()
                        self.status = "Nombre actualizado."
                    }
                } catch { self.status = error.localizedDescription }
            }
        } catch { status = error.localizedDescription }
    }
    func refresh() {
        do {
            movies = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.contentModificationDateKey],options:.skipsHiddenFiles)
                .map { $0.absoluteURL }
                .filter { url in
                    let name = url.lastPathComponent
                    if url.pathExtension.lowercased() == "m4a" {
                        let video = url.deletingPathExtension().appendingPathExtension("mp4")
                        return !name.hasPrefix("Pista-") && !FileManager.default.fileExists(atPath:video.path)
                    }
                    return url.pathExtension.lowercased() == "mp4" && !name.hasSuffix(".mix.mp4") && !name.contains(".parte-")
                }
                .sorted { date($0) > date($1) }
            if let selection, movies.contains(where:{ $0.lastPathComponent == selection.lastPathComponent }) { readNotes() }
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
        if let selection, duration > 0 { drafts[selection] = (titles,ranges,start,end) }
        loading?.cancel()
        rendering?.cancel()
        player.pause()
        player.replaceCurrentItem(with:nil)
        titles = []
        ranges = []
        activeText = nil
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
                if let draft = drafts[url], draft.3 <= length {
                    titles = draft.0
                    activeText = titles.first?.id
                    ranges = draft.1
                    start = draft.2
                    end = draft.3
                }
            } catch { if !Task.isCancelled { status = error.localizedDescription } }
        }
    }
    func reset() {
        start = 0
        end = duration
        player.currentItem?.forwardPlaybackEndTime = .invalid
    }
    func seek(_ second: Double) {
        player.currentItem?.forwardPlaybackEndTime = .invalid
        player.seek(to:CMTime(seconds:min(duration,max(0,second)),preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero)
    }
    var position: Double {
        let t = player.currentTime().seconds
        return t.isFinite ? min(duration,max(0,t)) : 0
    }
    func addText() {
        player.pause()
        let t = position >= start && position < end - 0.05 ? position : start
        let layer = VideoText(text:"Nuevo texto",start:t,end:min(end,t+4))
        titles.append(layer)
        activeText = layer.id
        seek(t)
    }
    func refreshText(play: Bool = false) {
        rendering?.cancel()
        guard let item = player.currentItem else { return }
        let layers = titles
        if play { player.pause() }
        rendering = Task {
            do {
                if !play { try await Task.sleep(for:.milliseconds(140)) }
                let composition = try await Clip.composition(layers,on:item.asset)
                guard !Task.isCancelled, player.currentItem === item else { return }
                item.videoComposition = composition
                if play {
                    seek(start)
                    item.forwardPlaybackEndTime = CMTime(seconds:end,preferredTimescale:600)
                    player.play()
                } else if player.rate == 0 { seek(position) }
            } catch { if !Task.isCancelled { status = error.localizedDescription } }
        }
    }
    func preview() { refreshText(play:true) }
    func addRange() {
        guard end > start, !ranges.contains(where:{ $0.start == start && $0.end == end }) else { return }
        ranges.append(ClipRange(start:start,end:end))
    }
    func save(audioOnly: Bool, batch: Bool = false, join: Bool = false) {
        guard let source = selection, !working, end > start else { return }
        player.pause()
        let name = source.deletingPathExtension().lastPathComponent
        let cuts = batch || join ? ranges : [ClipRange(start:start,end:end)]
        guard !cuts.isEmpty else { return }
        var audioURL: URL?
        if audioOnly {
            let dialog = NSSavePanel()
            dialog.allowedContentTypes = [.mpeg4Audio]
            dialog.nameFieldStringValue = name + " · Audio.m4a"
            guard dialog.runModal() == .OK, let url = dialog.url else { return }
            audioURL = url
        }
        working = true
        let layers = titles
        exporting = Task {
            var saved = [URL]()
            defer {
                working = false
                exporting = nil
                if !saved.isEmpty { refresh() }
            }
            do {
                var number = 0
                let outputs = join ? Array(cuts.prefix(1)) : cuts
                let kind = join ? "Montaje" : "Clip"
                for cut in outputs {
                    try Task.checkCancellation()
                    status = "Exportando \(saved.count+1) de \(outputs.count)…"
                    var output: URL
                    repeat {
                        number += 1
                        output = folder.appendingPathComponent(name + " · " + kind + " \(number).mp4")
                    } while FileManager.default.fileExists(atPath:output.path)
                    if let audioURL { output = audioURL }
                    if join {
                        try await Clip.join(source,to:output,cuts:cuts,titles:layers)
                    } else {
                        try await Clip.export(source,to:output,start:cut.start,end:cut.end,titles:layers,audioOnly:audioOnly)
                    }
                    saved.append(output)
                }
                if !audioOnly && !batch && !join && selection == source {
                    // A prior preview may have stopped playback at the selection boundary.
                    player.currentItem?.forwardPlaybackEndTime = .invalid
                    status = "Clip guardado · " + saved[0].lastPathComponent + " · Seleccioná otro tramo del original."
                    return
                }
                status = saved.count == 1 ? "Guardado · " + saved[0].lastPathComponent : "\(saved.count) clips guardados en Grabaciones."
            } catch {
                status = (Task.isCancelled ? "Exportación cancelada." : error.localizedDescription) + " Archivos guardados: \(saved.count)."
            }
        }
    }
    func jump(_ time: Double) {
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

private struct AudioPlayer: View {
    @ObservedObject var library: Library
    var body: some View {
        TimelineView(.periodic(from:.now,by:0.2)) { _ in
            let playing = library.player.rate != 0
            let position = library.position
            HStack(spacing:14) {
                Button {
                    if playing { library.player.pause() }
                    else {
                        if library.position >= library.duration - 0.05 { library.seek(0) }
                        library.player.play()
                    }
                } label: {
                    Image(systemName:playing ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size:38)).foregroundStyle(.mint)
                }.buttonStyle(.plain).accessibilityLabel(playing ? "Pausar" : "Reproducir")
                Text(clockText(Int(position)))
                Slider(value:Binding(get:{position},set:{library.seek($0)}),in:0...max(0.01,library.duration))
                    .accessibilityLabel("Posición de reproducción")
                Text(clockText(Int(library.duration))).foregroundStyle(.secondary)
            }.monospacedDigit().padding(.horizontal,32)
        }
    }
}

private struct LibraryView: View {
    @ObservedObject var library: Library
    @ObservedObject var transcript: Transcript
    @State private var tab = 0
    @State private var query = ""
    let mint = Color(red:0.48,green:0.91,blue:0.76)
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
                    Button { library.hide() } label: {
                        Label("Controles",systemImage:"chevron.left")
                    }.disabled(library.working)
                    Spacer()
                    Button { library.refresh() } label: { Image(systemName:"arrow.clockwise") }
                }.padding([.top,.horizontal])
                List(selection:Binding(get:{library.selection},set:{ if let url = $0 { library.select(url) } })) {
                    ForEach(library.movies,id: \.self) { url in
                        Label(url.deletingPathExtension().lastPathComponent,systemImage:url.pathExtension.lowercased() == "m4a" ? "waveform" : "film")
                            .lineLimit(3).padding(.vertical,7).tag(url)
                    }
                }.listStyle(.sidebar).disabled(library.working)
                Button("Abrir carpeta en Finder") { NSWorkspace.shared.open(library.model.folder) }.padding()
            }.frame(width:210)
            Divider()
            VStack(alignment:.leading,spacing:12) {
                if let selected = library.selection {
                    HStack {
                        Text(selected.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Renombrar") { library.manage(deleting:false) }
                        Button { library.manage(deleting:true) } label: {
                            Label("Papelera",systemImage:"trash")
                        }.help("Mover a la Papelera")
                    }.disabled(library.working || transcript.busy)
                    if library.audioOnly {
                        VStack(spacing:12) {
                            Image(systemName:"waveform").font(.system(size:48)).foregroundStyle(mint)
                            Text("Solo audio").foregroundStyle(.secondary)
                            AudioPlayer(library:library).frame(height:56)
                        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(.black.opacity(0.3),in:RoundedRectangle(cornerRadius:10))
                    } else {
                        MoviePlayer(player:library.player).frame(minHeight:120,maxHeight:.infinity).background(.black).clipShape(RoundedRectangle(cornerRadius:10))
                    }
                    Picker("Detalle",selection:$tab) {
                        Text("Editar").tag(0)
                        Text("Transcripción").tag(1)
                        Text("Marcadores").tag(2)
                    }.pickerStyle(.segmented).labelsHidden().onChange(of:tab) { _,_ in query = "" }
                    if tab == 0 {
                        VideoEditor(library:library).id(selected).disabled(library.working)
                    } else { notes.frame(height:200,alignment:.top) }
                } else {
                    ContentUnavailableView("Todavía no hay grabaciones",systemImage:"film",description:Text("Tus videos y audios de Películas/Balero aparecerán acá."))
                }
                HStack {
                    if library.working { ProgressView().controlSize(.small); Button("Cancelar") { library.cancelExport() } }
                    Text(library.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }.padding(18).frame(maxWidth:.infinity,maxHeight:.infinity)
        }.background(Color(red:0.095,green:0.105,blue:0.13)).tint(mint).preferredColorScheme(.dark).environment(\.colorScheme,.dark)
            .onChange(of:transcript.result) { _,_ in library.readNotes() }
    }
}
