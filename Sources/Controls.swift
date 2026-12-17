import SwiftUI
import AVFoundation

struct PanelGrip: NSViewRepresentable {
    final class Handle: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with event: NSEvent) {
            NSCursor.closedHand.push()
            defer { NSCursor.pop() }
            window?.performDrag(with: event)
        }
    }
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ nsView: Handle, context: Context) {}
}

struct Controls: View {
    @ObservedObject var model: Recorder
    let red = Color(red: 1, green: 0.38, blue: 0.33)
    let mint = Color(red: 0.48, green: 0.91, blue: 0.76)
    var live: Bool { model.phase == .live }
    var paused: Bool { model.phase == .paused }
    var ready: Bool { model.phase == .ready }

    func amount(_ value: Int64?) -> String {
        guard let value else { return "—" }
        return value == 0 ? "0 MB" : ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
    func row<V: View>(_ icon: String, _ title: String, @ViewBuilder _ view: () -> V) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).frame(width: 18).foregroundStyle(.secondary)
            Text(title).fontWeight(.medium)
            Spacer(minLength: 4)
            view().frame(maxWidth: 192, alignment: .trailing)
        }.frame(height: 25)
    }
    var settings: some View {
        VStack(spacing: 7) {
            HStack {
                Label("Controles", systemImage: "record.circle").font(.headline)
                Spacer()
                Button { model.controls.performClose(nil) } label: {
                    Label("Ocultar  " + model.shortcut, systemImage: "eye.slash")
                        .help("Volvé con el ícono ◎ de la barra de menú, el Dock o " + model.shortcut)
                }.foregroundStyle(.secondary)
            }.buttonStyle(.plain)
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle().fill(live ? red : mint).frame(width: 7, height: 7)
                        Text(model.phase.rawValue.uppercased()).tracking(1.4).font(.system(size: 10, weight: .bold))
                    }.foregroundStyle(live ? red : mint)
                    Text(String(format: "%02d:%02d:%02d", model.seconds/3600, model.seconds/60%60, model.seconds%60))
                        .font(.system(size: 27,weight: .medium,design: .rounded)).monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Text(amount(model.bytes) + (model.audioOnly ? " de audio" : " de video"))
                    Text(amount(model.free) + " libres").foregroundStyle(.secondary)
                }.font(.system(size: 12)).monospacedDigit()
            }.padding(9).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 13)).overlay(PanelGrip())
            if live || paused {
                HStack {
                    Button { model.togglePause() } label: {
                        Label((paused ? "Continuar" : "Pausar") + (model.missingKeys.contains("P") ? "" : "  ⌃⌥P"),
                              systemImage: paused ? "play.fill" : "pause.fill").frame(maxWidth: .infinity)
                    }.controlSize(.large)
                    if live && !model.hideOnStart && !model.audioOnly {
                        Button { model.studio.choose(.zoom) } label: {
                            Image(systemName: model.zoomed ? "minus.magnifyingglass" : "plus.magnifyingglass")
                            Text(model.zoomed ? "1×" : "2×")
                        }.help("Elegí dónde ampliar con un clic").disabled(model.switching)
                        Button { model.rectangle() } label: {
                            Image(systemName: "rectangle.dashed")
                        }.help("Arrastrá para dibujar un recuadro · ⌃⌥D")
                    }
                }
                if live {
                    if !model.mic.isEmpty { MeterBar(label: "Micrófono", level: model.micLevel) }
                    if model.system { MeterBar(label: "Sistema", level: model.systemLevel) }
                }
            }
            if ready && !model.options {
                if model.presenting {
                    Button("Finalizar presentación") { model.presentation(false) }
                } else {
                    Picker("Modo", selection: Binding(get: { model.hideOnStart }, set: { model.preset(meeting: $0) })) {
                        Text("Tutorial").tag(false)
                        Text("Reunión").tag(true)
                    }.pickerStyle(.segmented).labelsHidden()
                    Text(model.hideOnStart ? "Sin barra flotante · Usá el reloj de la barra de menú." : "Barra flotante con dibujos y zoom · Excluida del video")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Probá las herramientas sin grabar").font(.caption).foregroundStyle(.secondary)
                }
            }
            if (ready && !model.options) || (live && !model.hideOnStart && !model.audioOnly) {
                HStack {
                    Button { model.showTools(wheel:false) } label: {
                        Label("Mostrar barra", systemImage:"rectangle.bottomthird.inset.filled").frame(maxWidth:.infinity)
                    }
                    Button { model.showTools(wheel:true) } label: {
                        Label("Menú circular", systemImage:"circle.grid.2x2").frame(maxWidth:.infinity)
                    }
                }.controlSize(.large).disabled(model.screen == nil)
            }
            if model.audioOnly {
                Label("Solo audio · " + model.audio.rawValue,systemImage:"waveform").foregroundStyle(mint)
                if !model.mic.isEmpty {
                    Text(model.microphones.first { $0.uniqueID == model.mic }?.localizedName ?? "Micrófono")
                }
                if model.system { Text("Audio del sistema") }
            } else if model.options && ready {
                Options(model: model, transcript: model.transcript)
            } else {
                VStack(spacing: 4) {
                    HStack {
                        Label("Pantallas", systemImage: "display").fontWeight(.medium)
                        Spacer()
                        if ready {
                            Button { model.labels.show(model.screens, selected: model.display) } label: {
                                Label("Identificar", systemImage: "number.square").foregroundStyle(mint)
                            }.buttonStyle(.plain)
                        }
                        Button { model.refresh() } label: {
                            Image(systemName: "arrow.clockwise").frame(width: 26, height: 22)
                        }.buttonStyle(.plain).accessibilityLabel("Actualizar dispositivos")
                    }
                    ForEach(Array(model.screens.enumerated()), id: \.element.id) { index, screen in
                        let active = model.display == screen.id
                        Button { model.select(screen) } label: {
                            HStack {
                                Text("\(index+1)").bold()
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(model.location(screen)).fontWeight(.semibold)
                                    Text(screen.localizedName).font(.caption).lineLimit(1).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(Int(screen.frame.width * screen.backingScaleFactor))×\(Int(screen.frame.height * screen.backingScaleFactor))").font(.caption).foregroundStyle(.secondary)
                                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            }.padding(.horizontal, 10).frame(height: 36)
                                .foregroundStyle(active ? mint : .white)
                                .background((active ? mint : Color.white).opacity(active ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(model.switching || (!ready && !live))
                    }
                    row("video", "Cámara") {
                        if live {
                            Button {
                                let ids = [""] + model.cameras.map(\.uniqueID)
                                model.chooseCamera(ids[((ids.firstIndex(of: model.lens) ?? 0)+1)%ids.count])
                            } label: {
                                HStack {
                                    Text(model.cameras.first { $0.uniqueID == model.lens }?.localizedName ?? "Apagada").lineLimit(1)
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                }
                            }
                        } else {
                            Picker("", selection: Binding(get: { model.lens }, set: model.chooseCamera)) {
                                Text("Apagada").tag("")
                                ForEach(model.cameras, id: \.uniqueID) { d in Text(d.localizedName).tag(d.uniqueID) }
                            }.disabled(!ready)
                        }
                    }
                    if !model.lens.isEmpty {
                        row("circle.dashed", "Tamaño") {
                            Slider(value: $model.size, in: 100...340, step: 10)
                        }
                        row("person.crop.circle", "Desenfoque") {
                            HStack {
                                Slider(value: $model.blur, in: 0...1, step: 0.05)
                                    .accessibilityLabel("Desenfoque del fondo")
                                Text(model.blur == 0 ? "No" : "\(Int((model.blur*100).rounded()))%")
                                    .font(.caption.monospacedDigit()).frame(width: 36, alignment: .trailing)
                            }
                        }
                    }
                    if model.blurFailed {
                        Text("No se pudo separar el fondo. Poné el desenfoque en cero para volver a la cámara normal.")
                            .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    }
                    Divider().padding(.vertical, 3)
                    row("mic", "Micrófono") {
                        Picker("", selection: $model.mic) {
                            Text("Apagado").tag("")
                            ForEach(model.microphones, id: \.uniqueID) { d in Text(d.localizedName).tag(d.uniqueID) }
                        }.disabled(!ready)
                    }
                    row("speaker.wave.2", "Audio del sistema") {
                        Toggle("", isOn: $model.system).toggleStyle(.switch).controlSize(.small).disabled(!ready)
                    }
                }.labelsHidden().tint(mint)
            }
            if live {
                HStack {
                    Button { model.mark() } label: {
                        Label(model.missingKeys.contains("M") ? "Marca" : "Marca  ⌃⌥M", systemImage: "bookmark").frame(maxWidth: .infinity)
                    }
                    if !model.audioOnly {
                        Button { model.snapshot() } label: {
                            Label(model.missingKeys.contains("S") ? "Captura" : "Captura  ⌃⌥S", systemImage: "camera").frame(maxWidth: .infinity)
                        }.disabled(model.takingShot)
                    }
                }.controlSize(.large)
            }
            TranscriptStatus(transcript: model.transcript)
            if !model.note.isEmpty {
                Text(model.note).font(.callout).fixedSize(horizontal: false,vertical: true).textSelection(.enabled)
            }
        }.fixedSize(horizontal:false,vertical:true)
    }

    var body: some View {
        VStack(spacing: 9) {
            ViewThatFits(in: .vertical) {
                settings
                ScrollView(.vertical) { settings }.scrollBounceBehavior(.basedOnSize)
            }
            Spacer(minLength:0)
            if ready && !model.presenting {
                Button { model.options.toggle() } label: {
                    HStack {
                        Image(systemName: model.options ? "arrow.left" : "slider.horizontal.3")
                        Text(model.options ? "Volver a pantallas y dispositivos" : "Opciones · " + model.video.rawValue + " · " + model.audio.rawValue).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        Image(systemName: "chevron.right")
                    }.foregroundStyle(mint).font(.callout).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if ready {
                HStack(spacing:8) {
                    Button { model.start() } label: {
                        Label(model.screenAllowed ? "Grabar pantalla" : "Permitir pantalla",systemImage:"display")
                            .frame(maxWidth:.infinity).frame(height:44).background(red,in:RoundedRectangle(cornerRadius:11))
                    }
                    Button { model.start(onlyAudio:true) } label: {
                        Label("Grabar solo audio",systemImage:"waveform")
                            .frame(maxWidth:.infinity).frame(height:44).background(mint,in:RoundedRectangle(cornerRadius:11))
                    }.help("Guarda un M4A con las fuentes activas. Apagá Audio del sistema para usar solo el micrófono.")
                }.buttonStyle(.plain).foregroundStyle(.black).font(.system(size:13,weight:.semibold))
            } else {
                Button { model.stop() } label: {
                    Label(live || paused ? "Detener y guardar" : model.phase.rawValue + "…",systemImage:"stop.fill")
                        .font(.system(size:15,weight:.semibold)).frame(maxWidth:.infinity).frame(height:44)
                        .background(red,in:RoundedRectangle(cornerRadius:12)).foregroundStyle(.black)
                }.buttonStyle(.plain).disabled(!live && !paused)
            }
            HStack {
                Button { model.library.show() } label: {
                    Label("Grabaciones", systemImage: "film")
                }.buttonStyle(.plain).foregroundStyle(mint).disabled(!ready || model.presenting)
                Spacer()
                Text(model.audioOnly ? "M4A" : model.mic.isEmpty && !model.system ? "MP4 sin audio" : ready ? "Video o audio" : "MP4  +  M4A").foregroundStyle(.secondary)
            }.font(.system(size: 12,weight: .medium))
        }.padding(14).frame(width: 360)
            .background(Color(red: 0.095,green: 0.105,blue: 0.13), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white.opacity(0.14)))
            .preferredColorScheme(.dark).environment(\.colorScheme, .dark)
    }
}

private struct MeterBar: View {
    let label: String
    let level: Double
    var body: some View {
        HStack {
            Text(label).font(.caption).frame(width: 72, alignment: .leading)
            GeometryReader { geo in
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(level > 0.95 ? Color.red : level > 0.8 ? .yellow : .mint)
                    .frame(width: geo.size.width * level)
                    .animation(.linear(duration: 0.07), value: level)
            }.frame(height: 7)
        }.accessibilityElement(children: .combine)
            .accessibilityValue("\(Int(level*100))%")
    }
}
