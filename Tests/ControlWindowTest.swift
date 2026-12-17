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
            for _ in 0..<100 where !window.isVisible { try await Task.sleep(for:.milliseconds(50)) }
            // Wait for the delayed launch correction before testing manual moves.
            try await Task.sleep(for:.milliseconds(900))
            check("Inicio")
            for screen in NSScreen.screens {
                window.present(on:screen)
                try await Task.sleep(for:.milliseconds(350))
                let visible = CGWindowListCopyWindowInfo(.optionOnScreenOnly,kCGNullWindowID) as? [[String:Any]]
                precondition(visible?.contains { $0[kCGWindowNumber as String] as? Int == window.windowNumber } == true,
                             "macOS dejó el panel fuera de vista en \(screen.localizedName)")
                precondition(screen.visibleFrame.contains(window.frame), "Destino \(screen.visibleFrame), panel \(window.frame)")
            }
            let id = window.windowNumber
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows:true)
            try await Task.sleep(for:.milliseconds(150))
            window.orderOut(nil)
            try await Task.sleep(for:.milliseconds(650))
            check("Recuperar ventana oculta al abrir")
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows:true)
            try await Task.sleep(for:.milliseconds(100))
            window.performClose(nil)
            try await Task.sleep(for:.milliseconds(650))
            precondition(!window.isVisible)
            delegate.showPanel()
            window.performMiniaturize(nil)
            try await Task.sleep(for: .seconds(1))
            precondition(window.isMiniaturized)
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
            try await Task.sleep(for: .seconds(1))
            check("Restaurar")
            window.performClose(nil)
            precondition(!window.isVisible)
            delegate.applicationDidBecomeActive(Notification(name: NSApplication.didBecomeActiveNotification))
            check("Activar después de cerrar")
            window.performClose(nil)
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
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
            window.orderOut(nil)
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: true)
            try await Task.sleep(for:.milliseconds(200))
            check("Dock con barra flotante")
            precondition(bar.isVisible && model.phase == .live)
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
            for frame in 0..<20 {
                while !input.isReadyForMoreMediaData { try await Task.sleep(for:.milliseconds(10)) }
                precondition(adaptor.append(buffer!,withPresentationTime:CMTime(value:Int64(frame),timescale:10)))
            }
            writer.endSession(atSourceTime:CMTime(value:2,timescale:1))
            input.markAsFinished()
            await writer.finishWriting()
            precondition(writer.status == .completed)
            model.movie = movie
            model.system = false
            model.mic = ""
            for showBar in [false, true] {
                model.phase = .live
                if showBar { studio.show(reset:true) }
                window.orderOut(nil)
                model.phase = .paused
                model.stop()
                for _ in 0..<50 where model.phase != .ready {
                    try await Task.sleep(for:.milliseconds(50))
                }
                precondition(model.phase == .ready && !bar.isVisible)
                check(showBar ? "Fin con barra" : "Fin sin barra")
            }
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
            library.start = 0
            library.end = 0.9
            library.addRange()
            library.addRange()
            library.start = 1
            library.end = 2
            library.addRange()
            precondition(library.ranges.count == 2)
            library.reset()
            try capture("editor")
            library.addText(); library.titles[0].text = "Texto de prueba"
            library.preview()
            try await Task.sleep(for:.milliseconds(800))
            precondition(library.player.currentItem?.videoComposition != nil && library.position > 0)
            print("Reproducción con texto OK")
            library.player.pause()
            library.save(audioOnly:false,batch:true)
            for _ in 0..<150 where library.working { try await Task.sleep(for:.milliseconds(100)) }
            print(library.status)
            precondition(!library.working && library.movies.count == 3 && library.selection == movie)
            precondition(library.titles.count == 1 && library.ranges.count == 2)
            let item = library.player.currentItem!
            let original = try Data(contentsOf:movie)
            let hit = TimelineDrag(x:300,width:1000,duration:2,start:0.4,end:1.2)
            precondition(hit.update(x:302).range == 0.4...1.2)
            let handle = TimelineDrag(x:195,width:1000,duration:2,start:0.4,end:1.2)
            precondition(abs(handle.update(x:295).range.lowerBound-0.6) < 0.001)
            let right = TimelineDrag(x:605,width:1000,duration:2,start:0.4,end:1.2)
            precondition(abs(right.update(x:705).range.upperBound-1.4) < 0.001)
            for (from,to,expected) in [(100.0,400.0,0.2...0.8),(900.0,500.0,1.0...1.8)] {
                let gesture = TimelineDrag(x:from,width:1000,duration:library.duration,start:library.start,end:library.end)
                let selected = gesture.update(x:to)
                precondition(selected.range == expected)
                library.start = selected.range.lowerBound
                library.end = selected.range.upperBound
                library.seek(selected.cursor)
                try await Task.sleep(for:.milliseconds(200))
                let position = library.position
                let before = Set(library.movies)
                library.save(audioOnly:false)
                for _ in 0..<150 where library.working { try await Task.sleep(for:.milliseconds(100)) }
                let created = Set(library.movies).subtracting(before)
                precondition(created.count == 1 && library.selection == movie && library.player.currentItem === item)
                precondition(abs(library.position-position) < 0.05 && !item.forwardPlaybackEndTime.isValid)
                let length = try await AVURLAsset(url:created.first!).load(.duration).seconds
                precondition(abs(length-(expected.upperBound-expected.lowerBound)) < 0.12)
            }
            let after = try Data(contentsOf:movie)
            precondition(after == original && library.ranges.count == 2 && library.titles.count == 1)
            print("Selección en ambos sentidos y dos clips consecutivos con el original intacto OK")
            let standalone = folder.appendingPathComponent("Audio de prueba.m4a")
            let format = AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
            do {
                let sound = try AVAudioFile(forWriting:standalone,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:44100,AVNumberOfChannelsKey:1])
                let pcm = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:44100)!
                pcm.frameLength = 44100
                try sound.write(from:pcm)
            }
            library.refresh()
            precondition(library.movies.count == 6)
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
