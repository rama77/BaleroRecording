import SwiftUI
import AVFoundation

private func stamp(_ seconds: Double) -> String {
    let ticks = Int((seconds*100).rounded())
    return clockText(ticks/100) + String(format:".%02d",ticks%100)
}

// Keep the hit target and initial times fixed as the handles move under the mouse.
struct TimelineDrag {
    enum Target { case start, end, selection }
    let target: Target
    let origin: Double
    let width: Double
    let duration: Double
    let initial: ClosedRange<Double>

    init(x: Double, width: Double, duration: Double, start: Double, end: Double) {
        self.origin = x
        self.width = width
        self.duration = duration
        initial = start...end
        let left = width * start / duration
        let right = width * end / duration
        if x < left && x >= left-10 { target = .start }
        else if x > right && x <= right+10 { target = .end }
        else { target = .selection }
    }

    func update(x: Double) -> (range: ClosedRange<Double>, cursor: Double) {
        let delta = (x-origin)/width*duration
        let gap = min(duration,0.01)
        switch target {
        case .start:
            let t = max(0,min(initial.upperBound-gap,initial.lowerBound+delta))
            return (t...initial.upperBound,t)
        case .end:
            let t = min(duration,max(initial.lowerBound+gap,initial.upperBound+delta))
            return (initial.lowerBound...t,t)
        case .selection:
            let anchor = min(duration,max(0,origin/width*duration))
            let t = min(duration,max(0,x/width*duration))
            guard abs(x-origin) >= 3, abs(t-anchor) >= gap else { return (initial,anchor) }
            return (min(anchor,t)...max(anchor,t),t)
        }
    }
}

private struct Filmstrip: View {
    @ObservedObject var library: Library
    @State private var frames = [Int:CGImage]()
    @State private var drag: TimelineDrag?
    private func applyDrag(at x: Double) {
        guard let change = drag?.update(x:x) else { return }
        library.start = change.range.lowerBound
        library.end = change.range.upperBound
        library.seek(change.cursor)
    }

    private let count = 12
    private var length: Double { max(0.001,library.duration) }

    var body: some View {
        GeometryReader { geo in
            let width = max(1,geo.size.width-20)
            let left = width * library.start/length
            let right = width * library.end/length
            ZStack(alignment:.topLeading) {
                HStack(spacing:1) {
                    ForEach(0..<count,id:\.self) { i in
                        ZStack {
                            Color.white.opacity(0.08)
                            if let image = frames[i] {
                                Image(decorative:image,scale:1).resizable().scaledToFill()
                            }
                        }.frame(width:max(1,(width-11)/12),height:46).clipped()
                    }
                }
                Color.black.opacity(0.63).frame(width:left,height:46)
                Color.black.opacity(0.63).frame(width:max(0,width-right),height:46).offset(x:right)
                Rectangle().strokeBorder(Color.mint,lineWidth:2).frame(width:max(0,right-left),height:46).offset(x:left)
                ForEach(library.titles) { layer in
                    Capsule().fill(layer.id == library.activeText ? Color.yellow : .orange)
                        .frame(width:max(2,width*(layer.end-layer.start)/length),height:5)
                        .offset(x:width*layer.start/length,y:49)
                }
                ForEach([left-10,right],id:\.self) { x in
                    RoundedRectangle(cornerRadius:3).fill(.mint).frame(width:10,height:46)
                        .overlay(Capsule().fill(.black.opacity(0.6)).frame(width:2,height:16)).offset(x:x)
                }
                TimelineView(.periodic(from:.now,by:0.08)) { _ in
                    Rectangle().fill(.white).frame(width:2,height:55).shadow(radius:2)
                        .offset(x:width*library.position/length)
                }
            }.padding(.horizontal,10).frame(height:56).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged { g in
                if drag == nil {
                    library.player.pause()
                    drag = TimelineDrag(x:g.startLocation.x-10,width:width,duration:length,
                                        start:library.start,end:library.end)
                }
                applyDrag(at:g.location.x-10)
            }.onEnded { g in
                applyDrag(at:g.location.x-10)
                drag = nil
            })
        }.frame(height:56)
        .help("Arrastrá sobre los fotogramas para seleccionar un tramo. Ajustá los extremos verdes o hacé clic para mover el cabezal.")
        .task(id:library.duration) {
            frames = [:]
            guard let url = library.selection, library.duration > 0 else { return }
            let generator = AVAssetImageGenerator(asset:AVURLAsset(url:url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width:220,height:130)
            for i in 0..<count {
                if Task.isCancelled { return }
                let t = length*(Double(i)+0.5)/Double(count)
                if let frame = try? await generator.image(at:CMTime(seconds:t,preferredTimescale:600)), !Task.isCancelled {
                    frames[i] = frame.image
                }
            }
        }
    }
}

private struct TimeField: View {
    let label: String
    let time: Double
    let update: (Double) -> Void
    @State private var input = ""
    @FocusState private var editing: Bool
    var body: some View {
        TextField(label,text:$input).monospacedDigit().textFieldStyle(.roundedBorder).frame(width:100)
            .focused($editing).accessibilityLabel(label)
            .onAppear { input = stamp(time) }
            .onChange(of:time) { _,t in if !editing { input = stamp(t) } }
            .onSubmit { editing = false }
            .onChange(of:editing) { _,active in
                if !active {
                    if let t = Clip.timestamp(input) ?? Double(input.replacingOccurrences(of:",",with:".")), t.isFinite, t >= 0 {
                        update(t)
                    }
                    input = stamp(time)
                }
            }
    }
}

struct VideoEditor: View {
    @ObservedObject var library: Library
    @State private var mode = 0
    var valid: Bool { library.end > library.start && library.duration > 0 }
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            if !library.audioOnly { Filmstrip(library:library) }
            HStack {
                Button("Inicio aquí") { setStart(library.position) }
                TimeField(label:"Inicio",time:library.start,update:setStart)
                Button("Fin aquí") { setEnd(library.position) }
                TimeField(label:"Fin",time:library.end,update:setEnd)
                Spacer()
                Text(stamp(library.end-library.start)).foregroundStyle(.mint).monospacedDigit()
                Button("Todo") { library.reset() }.help("Seleccionar la grabación completa")
            }
            if !library.audioOnly {
                HStack {
                    Picker("Herramienta",selection:$mode) {
                        Text("Clips · \(library.ranges.count)").tag(0)
                        Text("Textos · \(library.titles.count)").tag(1)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:210)
                    Spacer()
                    if mode == 0 {
                        Button("Añadir selección") { library.addRange() }
                            .disabled(library.ranges.contains { $0.start == library.start && $0.end == library.end })
                        Button("Unir en MP4") { library.save(audioOnly:false,join:true) }
                            .disabled(library.ranges.count < 2).help("Unir los tramos en el orden de la lista")
                        Button("Exportar clips") { library.save(audioOnly:false,batch:true) }.disabled(library.ranges.isEmpty)
                    } else {
                        Button("Añadir texto") { library.addText() }
                    }
                }
                Group {
                    if mode == 0 { clipList }
                    else { textControls }
                }.frame(height:94,alignment:.topLeading)
            }
            HStack {
                Button { library.preview() } label: { Label("Ver selección",systemImage:"play.fill") }
                Spacer()
                Button("Guardar audio…") { library.save(audioOnly:true) }.disabled(!library.audio)
                if !library.audioOnly {
                    Button("Crear clip MP4") { library.save(audioOnly:false) }.buttonStyle(.borderedProminent)
                        .help("Guardar solo la selección y seguir editando el original")
                }
            }
        }.disabled(!valid).controlSize(.small)
    }

    func setStart(_ time: Double) {
        library.start = min(max(0,library.end-0.01),time)
        library.player.pause()
        library.seek(library.start)
    }
    func setEnd(_ time: Double) {
        library.end = min(library.duration,max(library.start+0.01,time))
        library.player.pause()
        library.seek(library.end)
    }

    var clipList: some View {
        ScrollView(.horizontal) {
            HStack(spacing:8) {
                if library.ranges.isEmpty {
                    Label("Arrastrá sobre el video en la línea de tiempo y pulsá Crear clip MP4.",systemImage:"scissors")
                        .foregroundStyle(.secondary).padding(.vertical,22)
                }
                ForEach(library.ranges) { range in
                    HStack {
                        Button {
                            library.start = range.start
                            library.end = range.end
                            library.seek(range.start)
                        } label: {
                            VStack(alignment:.leading,spacing:6) {
                                Text(stamp(range.end-range.start)).foregroundStyle(.mint).bold()
                                Text(stamp(range.start)+" – "+stamp(range.end)).monospacedDigit()
                            }
                        }.buttonStyle(.plain)
                        if let index = library.ranges.firstIndex(of:range), index > 0 {
                            Button { library.ranges.swapAt(index,index-1) } label: {
                                Image(systemName:"arrow.left.circle")
                            }.buttonStyle(.plain).help("Mover antes del tramo anterior")
                        }
                        Button { library.ranges.removeAll { $0.id == range.id } } label: {
                            Image(systemName:"xmark.circle")
                        }.buttonStyle(.plain).help("Quitar de la lista")
                    }.padding(12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:8))
                }
            }
        }
    }

    @ViewBuilder var textControls: some View {
        if let selected = library.titles.first(where:{ $0.id == library.activeText }) {
            TextInspector(library:library,layer:Binding(get:{
                library.titles.first { $0.id == selected.id } ?? selected
            },set:{ value in
                if let i = library.titles.firstIndex(where:{ $0.id == selected.id }) { library.titles[i] = value }
            })).id(selected.id)
        } else {
            Label("Ubicá el cursor en el video y añadí un texto. Podés ajustar cuándo aparece y desaparece.",systemImage:"textformat")
                .foregroundStyle(.secondary).padding(.vertical,22)
        }
    }
}

private struct TextInspector: View {
    @ObservedObject var library: Library
    @Binding var layer: VideoText
    var body: some View {
        VStack(spacing:6) {
            HStack {
                Menu("Textos") {
                    ForEach(library.titles) { title in
                        Button(String(title.text.prefix(32))+" · "+stamp(title.start)) {
                            library.player.pause()
                            library.activeText = title.id
                            library.seek(title.start)
                        }
                    }
                }.frame(width:85)
                TextField("Escribí el texto",text:$layer.text,axis:.vertical)
                    .lineLimit(1...2).textFieldStyle(.roundedBorder)
                    .onChange(of:layer.text) { _,s in if s.count > 300 { layer.text = String(s.prefix(300)) } }
                Picker("Color",selection:$layer.color) {
                    ForEach(["Blanco","Amarillo","Menta","Coral"],id:\.self) { Text($0) }
                }.labelsHidden().frame(width:92)
                Toggle("Fondo",isOn:$layer.background)
                Button(role:.destructive) {
                    let id = layer.id
                    library.activeText = library.titles.first { $0.id != id }?.id
                    library.titles.removeAll { $0.id == id }
                } label: { Image(systemName:"trash") }.help("Eliminar texto")
            }
            HStack {
                Button("Desde aquí") { setStart(library.position) }
                TimeField(label:"Inicio del texto",time:layer.start,update:setStart)
                Button("Hasta aquí") { setEnd(library.position) }
                TimeField(label:"Fin del texto",time:layer.end,update:setEnd)
                Button("Usar selección") {
                    layer.start = library.start
                    layer.end = library.end
                    library.seek(layer.start)
                }
                Spacer()
                Button("Ver") { library.player.pause(); library.seek(layer.start) }
            }
            HStack {
                Text("Tamaño")
                Slider(value:$layer.size,in:3...16,step:0.5)
                Text("Horizontal")
                Slider(value:$layer.x,in:0...1)
                Text("Vertical")
                Slider(value:$layer.y,in:0...1)
            }
        }
    }
    func setStart(_ t: Double) {
        layer.start = max(0,min(layer.end-0.01,t))
        library.seek(layer.start)
    }
    func setEnd(_ t: Double) {
        layer.end = min(library.duration,max(layer.start+0.01,t))
        library.seek(max(layer.start,layer.end-0.1))
    }
}
