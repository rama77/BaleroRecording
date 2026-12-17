import AppKit
import SwiftUI
import AVKit

@main @MainActor struct ControlWindowTest {
    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        let window = delegate.model.controls
        for screen in NSScreen.screens {
            let rect = ControlWindow.placement(in: screen.visibleFrame, height: 660)
            precondition(screen.visibleFrame.contains(rect))
        }
        func check(_ title: String) {
            print(title, "visible", window.isVisible, "mini", window.isMiniaturized, "frame", window.frame, "content", window.contentView?.frame as Any, "occlusion",window.occlusionState.rawValue)
            precondition(window.isVisible && !window.isMiniaturized)
            precondition((window.contentView?.frame.height ?? 0) > 200)
            precondition(NSScreen.screens.contains { $0.visibleFrame.contains(window.frame) })
        }
        Task { @MainActor in
            try await Task.sleep(for: .seconds(1))
            check("Inicio")
            let id = window.windowNumber
            window.performMiniaturize(nil)
            try await Task.sleep(for: .seconds(1))
            precondition(window.isMiniaturized)
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
            try await Task.sleep(for: .seconds(1))
            check("Restaurar")
            window.performClose(nil)
            precondition(!window.isVisible)
            delegate.showPanel()
            try await Task.sleep(for: .seconds(1))
            check("Mostrar controles")
            precondition(id == window.windowNumber)
            let model = delegate.model
            @MainActor func capture(_ name: String) throws {
                let view = window.contentView!
                let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                view.cacheDisplay(in:view.bounds,to:bitmap)
                try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/" + name + ".png"))
            }
            try capture("controls")
            model.options = true
            try await Task.sleep(for:.milliseconds(250))
            try capture("options")
            model.options = false
            model.showTools(wheel:false)
            let studio = model.studio
            let bar = studio.panel
            let number = bar.windowNumber
            precondition(!window.isVisible && bar.isVisible)
            @MainActor func checkRendering(_ name: String) throws {
                let view = bar.contentView!
                precondition(view.bounds.size == bar.frame.size)
                let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                view.cacheDisplay(in:view.bounds,to:bitmap)
                let image = bitmap.representation(using:.png,properties:[:])!
                try image.write(to:URL(fileURLWithPath:".build/" + name + ".png"))
                print(name,image.count,view.bounds)
                precondition(image.count > 4000)
            }
            try await Task.sleep(for:.milliseconds(250))
            try checkRendering("toolbar")
            delegate.openWheel()
            try await Task.sleep(for:.milliseconds(250))
            precondition(studio.wheel && bar.frame.width == 300)
            try checkRendering("radial")
            studio.choose(.box)
            let canvas = studio.canvas
            precondition(canvas.window?.ignoresMouseEvents == false && studio.palette)
            @MainActor func event(_ type:NSEvent.EventType,_ x:CGFloat) -> NSEvent {
                NSEvent.mouseEvent(with:type,location:CGPoint(x:x,y:x),modifierFlags:[],timestamp:0,
                    windowNumber:canvas.window!.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            }
            canvas.mouseDown(with:event(.leftMouseDown,40))
            canvas.mouseUp(with:event(.leftMouseUp,120))
            precondition(canvas.count == 1 && canvas.window!.ignoresMouseEvents && studio.active == nil)
            canvas.undo()
            precondition(canvas.count == 0 && !canvas.window!.isVisible)
            precondition(number == bar.windowNumber && bar.frame.height == 114)
            model.presentation(false)
            precondition(!bar.isVisible)
            check("Fin de presentación")
            model.phase = .live
            studio.show(reset:true)
            try await Task.sleep(for:.milliseconds(250))
            try checkRendering("tutorial")
            model.phase = .ready
            studio.close()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let library = Library(model,folder:folder)
            let sample = folder.appendingPathComponent("Prueba")
            try "[00:00:00.000 --> 00:00:01.000] Hola".write(to:sample.appendingPathExtension("txt"),atomically:true,encoding:.utf8)
            try "00:00:01 Marca".write(to:sample.appendingPathExtension("marcas.txt"),atomically:true,encoding:.utf8)
            let movie = sample.appendingPathExtension("mp4")
            let writer = try AVAssetWriter(outputURL:movie,fileType:.mp4)
            let input = AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:320,AVVideoHeightKey:240])
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
            writer.add(input)
            precondition(writer.startWriting())
            writer.startSession(atSourceTime:.zero)
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil,adaptor.pixelBufferPool!,&buffer)
            precondition(adaptor.append(buffer!,withPresentationTime:.zero))
            writer.endSession(atSourceTime:CMTime(value:2,timescale:1))
            input.markAsFinished()
            await writer.finishWriting()
            precondition(writer.status == .completed)
            library.select(movie)
            library.readNotes()
            precondition(library.text.contains("Hola") && library.marks.contains("Marca"))
            library.show()
            try await Task.sleep(for:.milliseconds(300))
            precondition(window.isVisible && window.browsing && window.windowNumber == id && window.frame.width >= 830)
            for _ in 0..<50 where library.player.currentItem?.status != .readyToPlay {
                try await Task.sleep(for:.milliseconds(100))
            }
            precondition(library.duration > 1 && library.player.currentItem?.status == .readyToPlay)
            library.title = "Texto de prueba"
            library.preview()
            try await Task.sleep(for:.milliseconds(800))
            precondition(library.player.currentItem?.videoComposition != nil && library.position > 0)
            print("Reproducción con texto OK")
            let standalone = folder.appendingPathComponent("Audio de prueba.m4a")
            let format = AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
            do {
                let sound = try AVAudioFile(forWriting:standalone,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:44100,AVNumberOfChannelsKey:1])
                let pcm = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:44100)!
                pcm.frameLength = 44100
                try sound.write(from:pcm)
            }
            library.refresh()
            precondition(library.movies.count == 2)
            library.select(standalone)
            try await Task.sleep(for:.milliseconds(700))
            precondition(library.audioOnly && library.audio && library.duration > 0)
            try capture("audioLibrary")
            window.performClose(nil)
            precondition(!window.browsing && window.windowNumber == id && window.frame.width == 360)
            check("Cerrar biblioteca")
            try FileManager.default.removeItem(at:folder)
            print("OK")
            app.terminate(nil)
        }
        withExtendedLifetime(delegate) { app.run() }
    }
}
