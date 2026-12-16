import SwiftUI

struct Options: View {
    @ObservedObject var model: Recorder
    @ObservedObject var transcript: Transcript
    let mint = Color(red: 0.48, green: 0.91, blue: 0.76)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Menú circular", selection: $model.wheelShortcut) {
                ForEach(WheelShortcut.allCases, id: \.self) { Text($0.rawValue) }
            }
            Picker("Zoom del video", selection: $model.zoomMode) {
                ForEach(ZoomMode.allCases, id: \.self) { Text($0.rawValue) }
            }.disabled(model.hideOnStart)
            Picker("Video", selection: $model.video) {
                ForEach(VideoQuality.allCases, id: \.self) { Text($0.rawValue) }
            }
            Picker("Audio", selection: $model.audio) {
                ForEach(AudioQuality.allCases, id: \.self) { Text($0.rawValue) }
            }
            Divider()
            Toggle("Resaltar clics en el video", isOn: $model.clicks)
            Toggle("Transcribir al terminar · TXT", isOn: $model.makeText)
                .disabled(model.mic.isEmpty && !model.system)
            Text("Whisper en español · Procesamiento local, sin conexión.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !transcript.busy {
                Button("Transcribir un audio existente…") { transcript.pick() }
            }
            Divider()
            VStack(spacing: 6) {
                ForEach(["B","M","S","R","P","Z","D"], id: \.self) { key in
                    HStack {
                        Text(["B":"Mostrar u ocultar","M":"Agregar marcador","S":"Capturar y marcar","R":"Detener y guardar","P":"Pausar o continuar","Z":"Zoom 2× en el puntero","D":"Activar recuadro"][key]!)
                        Spacer()
                        Text(model.missingKeys.contains(key) ? "En uso" : "⌃⌥" + key)
                            .foregroundStyle(model.missingKeys.contains(key) ? Color.orange : mint)
                    }
                }
            }.font(.callout)
        }.toggleStyle(.switch).controlSize(.small).tint(mint)
    }
}

struct TranscriptStatus: View {
    @ObservedObject var transcript: Transcript
    var body: some View {
        if !transcript.status.isEmpty {
            HStack {
                Text(transcript.status).font(.caption).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if transcript.busy {
                    Button("Cancelar") { transcript.cancel() }
                } else {
                    if let result = transcript.result {
                        Button("Abrir TXT") { NSWorkspace.shared.open(result) }
                    }
                    Button { transcript.status = "" } label: { Image(systemName: "xmark") }
                }
            }.controlSize(.small)
        }
    }
}
