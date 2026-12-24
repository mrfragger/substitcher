import Cocoa
import FlutterMacOS
import CoreImage
import Vision
import AVFoundation
import ScreenCaptureKit
import AudioToolbox
import CoreAudio
import ApplicationServices

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    SvgPaletteChannel.register(with: flutterViewController.engine.binaryMessenger)
    WindowCaptureChannel.register(
      with: flutterViewController.engine.binaryMessenger, window: self)

    super.awakeFromNib()
  }
}

final class SvgPaletteChannel {
    private static let ctx = CIContext()
    private static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let queue = DispatchQueue(
        label: "substitcher.svgpalette", qos: .userInitiated, attributes: .concurrent)

    private enum Failure: Error, CustomStringConvertible {
        case load(String), noSubject, noCrop, noFace, unsupported, render(String)
        var description: String {
            switch self {
            case .load(let n): return "could not load \(n)"
            case .noSubject: return "Vision found no foreground subject"
            case .noCrop: return "no tighter crop found (the salient region fills the image)"
            case .noFace: return "Vision found no face"
            case .unsupported: return "background removal needs macOS 14 or newer"
            case .render(let m): return "could not render \(m)"
            }
        }
    }

    static func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "substitcher/svgpalette", binaryMessenger: messenger)
        channel.setMethodCallHandler { call, result in
            guard let args = call.arguments as? [String: Any], let input = args["input"] as? String else {
                result(FlutterError(code: "args", message: "missing input", details: nil))
                return
            }
            SvgPaletteChannel.queue.async {
                do {
                    switch call.method {
                    case "probe":
                        let cut = try SvgPaletteChannel.alreadyCutOut(input)
                        DispatchQueue.main.async { result(cut) }
                    case "instances":
                        let n = try SvgPaletteChannel.instanceCount(input)
                        DispatchQueue.main.async { result(n) }
                    case "faces":
                        let n = try SvgPaletteChannel.faceBoxes(try SvgPaletteChannel.load(input)).count
                        DispatchQueue.main.async { result(n) }
                    case "ocr":
                        let text = try SvgPaletteChannel.recognizeText(input)
                        DispatchQueue.main.async { result(text) }
                    case "render":
                        guard let output = args["output"] as? String,
                              let maxSide = args["maxSide"] as? Int,
                              let passes = args["smooth"] as? Int,
                              let wantCutout = args["cutout"] as? Bool
                        else { throw Failure.render("bad arguments") }
                        // mode: orig | bg | cut | crop | cropcut | face | facecut | mask   (instance is 1-based, face/facecut/mask only)
                        let mode = args["mode"] as? String ?? (wantCutout ? "cut" : "bg")
                        let instance = args["instance"] as? Int ?? 1
                        try SvgPaletteChannel.render(
                            input: input, output: output, maxSide: maxSide, passes: passes,
                            wantCutout: wantCutout, mode: mode, instance: instance)
                        DispatchQueue.main.async { result(nil) }
                    default:
                        DispatchQueue.main.async { result(FlutterMethodNotImplemented) }
                    }
                } catch {
                    DispatchQueue.main.async {
                        result(FlutterError(code: "svgpalette", message: "\(error)", details: nil))
                    }
                }
            }
        }
    }

    // MARK: - CoreImage helpers

    private static func load(_ path: String) throws -> CIImage {
        guard let img = CIImage(
            contentsOf: URL(fileURLWithPath: path), options: [.applyOrientationProperty: true])
        else { throw Failure.load((path as NSString).lastPathComponent) }
        return img
    }

    private static func origin(_ i: CIImage) -> CIImage {
        i.transformed(by: CGAffineTransform(translationX: -i.extent.minX, y: -i.extent.minY))
    }

    /// Scale so the longest side equals `maxSide` (up or down).
    private static func fit(_ image: CIImage, maxSide: Int) -> CIImage {
        let e = image.extent
        let scale = CGFloat(maxSide) / max(e.width, e.height)
        let out = image.applyingFilter(
            "CILanczosScaleTransform",
            parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1.0])
        return origin(out)
    }

    /// Scale so the longest side is at most `maxSide`; never enlarges.
    private static func fitDown(_ image: CIImage, maxSide: Int) -> CIImage {
        let e = image.extent
        let longest = max(e.width, e.height)
        guard longest > CGFloat(maxSide) else { return origin(image) }
        return fit(image, maxSide: maxSide)
    }

    private static func smooth(_ image: CIImage, passes: Int) -> CIImage {
        var out = image
        for _ in 0..<max(0, passes) { out = out.applyingFilter("CIMedianFilter") }
        return out.cropped(to: image.extent)
    }

    /// Same technology as Finder's "Remove Background". Also crops to the subject.
    /// With `instance` (1-based) only that one subject is kept; otherwise all subjects together.
    private static func cutout(_ image: CIImage, instance: Int? = nil) throws -> CIImage {
        guard #available(macOS 14.0, *) else { throw Failure.unsupported }
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        guard let obs = request.results?.first, !obs.allInstances.isEmpty else {
            throw Failure.noSubject
        }
        var chosen = obs.allInstances
        if let n = instance {
            let ids = Array(obs.allInstances).sorted()
            guard n >= 1, n <= ids.count else { throw Failure.noSubject }
            chosen = IndexSet(integer: ids[n - 1])
        }
        let buffer = try obs.generateMaskedImage(
            ofInstances: chosen, from: handler, croppedToInstancesExtent: true)
        return origin(CIImage(cvPixelBuffer: buffer))
    }

    /// Smart crop: the union of Vision's salient regions (attention first, objectness as the
    /// fallback) plus 10% padding. Throws .noCrop when that would be almost the whole image.
    private static func smartCrop(_ image: CIImage) throws -> CIImage {
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        let attention = VNGenerateAttentionBasedSaliencyImageRequest()
        try handler.perform([attention])
        var boxes = (attention.results?.first?.salientObjects ?? []).map { $0.boundingBox }
        if boxes.isEmpty {
            let objectness = VNGenerateObjectnessBasedSaliencyImageRequest()
            try handler.perform([objectness])
            boxes = (objectness.results?.first?.salientObjects ?? []).map { $0.boundingBox }
        }
        guard var box = boxes.first else { throw Failure.noSubject }
        for b in boxes.dropFirst() { box = box.union(b) }

        let e = image.extent
        // Vision's normalized boxes and CoreImage both use a bottom-left origin.
        var r = CGRect(
            x: e.minX + box.minX * e.width, y: e.minY + box.minY * e.height,
            width: box.width * e.width, height: box.height * e.height)
        r = r.insetBy(dx: -r.width * 0.1, dy: -r.height * 0.1).intersection(e)
        if r.isNull || r.width * r.height > e.width * e.height * 0.9 { throw Failure.noCrop }
        return origin(image.cropped(to: r))
    }

    /// Faces Vision finds (normalized boxes, bottom-left origin), left to right. Tiny or unsure
    /// detections are dropped so background faces and false positives do not become cards.
    private static func faceBoxes(_ image: CIImage) throws -> [CGRect] {
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        let request = VNDetectFaceRectanglesRequest()
        try handler.perform([request])
        return (request.results ?? [])
            .filter { $0.boundingBox.width >= 0.04 && $0.confidence >= 0.5 }
            .map { $0.boundingBox }
            .sorted { $0.minX < $1.minX }
    }

    /// Pixel rectangle around a normalized face box with room for hair, ears and chin.
    private static func paddedFaceRect(_ box: CGRect, in e: CGRect) throws -> CGRect {
        var r = CGRect(
            x: e.minX + box.minX * e.width, y: e.minY + box.minY * e.height,
            width: box.width * e.width, height: box.height * e.height)
        r = r.insetBy(dx: -r.width * 0.5, dy: -r.height * 0.6).intersection(e)
        guard !r.isNull, r.width >= 8, r.height >= 8 else { throw Failure.noFace }
        return r
    }

    /// Crop around face number `instance` (1-based).
    private static func faceCrop(_ image: CIImage, instance: Int) throws -> CIImage {
        let boxes = try faceBoxes(image)
        guard instance >= 1, instance <= boxes.count else { throw Failure.noFace }
        return origin(image.cropped(to: try paddedFaceRect(boxes[instance - 1], in: image.extent)))
    }

    /// Which Vision subject (1-based label) this face belongs to: the most common non-zero label
    /// of the instance mask over a 5 x 5 grid inside the face box. nil when the face is on background.
    @available(macOS 14.0, *)
    private static func subjectLabel(_ obs: VNInstanceMaskObservation, at box: CGRect) -> Int? {
        let mask = obs.instanceMask
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return nil }
        let w = CVPixelBufferGetWidth(mask), h = CVPixelBufferGetHeight(mask)
        let stride = CVPixelBufferGetBytesPerRow(mask)
        var votes = [Int: Int]()
        for i in 1...5 {
            for j in 1...5 {
                let nx = box.minX + box.width * CGFloat(i) / 6
                let ny = box.minY + box.height * CGFloat(j) / 6   // bottom-left origin
                let x = min(w - 1, max(0, Int(nx * CGFloat(w))))
                let y = min(h - 1, max(0, Int((1 - ny) * CGFloat(h))))
                let v = Int(base.load(fromByteOffset: y * stride + x, as: UInt8.self))
                if v != 0 { votes[v, default: 0] += 1 }
            }
        }
        return votes.max { $0.value < $1.value }?.key
    }

    /// Face crop with the background removed: only the subject this face belongs to is kept, so
    /// neighbouring people inside the crop are cleared. Falls back to all subjects when the face
    /// is not part of one (e.g. a face on a poster in the background).
    private static func faceCut(_ image: CIImage, instance: Int) throws -> CIImage {
        guard #available(macOS 14.0, *) else { throw Failure.unsupported }
        let boxes = try faceBoxes(image)
        guard instance >= 1, instance <= boxes.count else { throw Failure.noFace }
        let box = boxes[instance - 1]
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        guard let obs = request.results?.first, !obs.allInstances.isEmpty else {
            throw Failure.noSubject
        }
        var chosen = obs.allInstances
        if let label = subjectLabel(obs, at: box), obs.allInstances.contains(label) {
            chosen = IndexSet(integer: label)
        }
        let buffer = try obs.generateMaskedImage(
            ofInstances: chosen, from: handler, croppedToInstancesExtent: false)
        let masked = origin(CIImage(cvPixelBuffer: buffer))
        return origin(masked.cropped(to: try paddedFaceRect(box, in: masked.extent)))
    }

    // MARK: - Methods

    /// Text found in the image (Vision OCR), one line per recognised line, top to bottom.
    /// Empty string when there is no text. Low-confidence lines are dropped so photos
    /// without text do not produce noise.
    private static func recognizeText(_ path: String) throws -> String {
        var image = try load(path)
        let e = image.extent
        if max(e.width, e.height) > 3000 { image = fit(image, maxSide: 3000) }  // speed
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if #available(macOS 13.0, *) { request.automaticallyDetectsLanguage = true }
        try handler.perform([request])
        let lines = (request.results ?? [])
            .filter { $0.confidence >= 0.5 }
            .sorted { a, b in
                // Vision's origin is bottom-left: higher maxY = nearer the top.
                abs(a.boundingBox.midY - b.boundingBox.midY) > 0.01
                    ? a.boundingBox.midY > b.boundingBox.midY
                    : a.boundingBox.minX < b.boundingBox.minX
            }
            .compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    /// True when more than 2% of the image (at 128 px) is transparent.
    private static func alreadyCutOut(_ path: String) throws -> Bool {
        let small = fit(try load(path), maxSide: 128)
        let rect = small.extent.integral
        let w = Int(rect.width), h = Int(rect.height)
        guard w > 0, h > 0 else { return false }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        ctx.render(small, toBitmap: &px, rowBytes: w * 4, bounds: rect, format: .RGBA8, colorSpace: srgb)
        var transparent = 0
        var i = 3
        while i < px.count {
            if px[i] < 128 { transparent += 1 }
            i += 4
        }
        return Double(transparent) / Double(w * h) > 0.02
    }

    /// Number of separate foreground subjects Vision finds (0 before macOS 14).
    private static func instanceCount(_ path: String) throws -> Int {
        guard #available(macOS 14.0, *) else { return 0 }
        let handler = VNImageRequestHandler(ciImage: try load(path), options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        return request.results?.first?.allInstances.count ?? 0
    }

    private static func render(
        input: String, output: String, maxSide: Int, passes: Int, wantCutout: Bool,
        mode: String, instance: Int
    ) throws {
        var image = try load(input)
        if mode == "orig" {
            // Untouched look: only shrunk (never enlarged) to fit maxSide x maxSide, no smoothing.
            let small = fitDown(image, maxSide: maxSide)
            guard let cg = ctx.createCGImage(
                small, from: small.extent.integral, format: .RGBA8, colorSpace: srgb)
            else { throw Failure.render("bitmap") }
            try writePNG(cg, to: output)
            return
        }
        switch mode {
        case "crop":
            image = try smartCrop(image)
        case "cropcut":
            image = try smartCrop(image)
            if wantCutout { image = try cutout(image) }
        case "face":
            image = try faceCrop(image, instance: instance)
        case "facecut":
            image = try faceCut(image, instance: instance)
        case "mask":
            image = try cutout(image, instance: instance)
        default:  // "bg", "cut"
            if wantCutout { image = try cutout(image) }
        }
        image = smooth(fit(image, maxSide: maxSide), passes: passes)

        let rect = image.extent.integral
        guard let cg = ctx.createCGImage(image, from: rect, format: .RGBA8, colorSpace: srgb)
        else { throw Failure.render("bitmap") }
        try writePNG(cg, to: output)
    }

    private static func writePNG(_ cg: CGImage, to output: String) throws {
        guard let dest = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: output) as CFURL, "public.png" as CFString, 1, nil)
        else { throw Failure.render("png destination") }
        CGImageDestinationAddImage(dest, cg, nil)
        guard CGImageDestinationFinalize(dest) else { throw Failure.render("png write") }
    }
}

// MARK: - Window capture (Quran Juz videos)

/// Dart side: lib/services/juz_capture_service.dart
final class WindowCaptureChannel {
    private static var channel: FlutterMethodChannel?
    /// A `WindowRecorder` while recording (typed loosely for older macOS).
    private static var recorder: AnyObject?
    private static let volumeKeys = VolumeKeyInterceptor()

    static func register(with messenger: FlutterBinaryMessenger, window: NSWindow) {
        let channel = FlutterMethodChannel(name: "substitcher/capture", binaryMessenger: messenger)
        self.channel = channel
        channel.setMethodCallHandler { [weak window] call, result in
            guard #available(macOS 15.0, *) else {
                result(FlutterError(code: "capture", message: "Capture needs macOS 15 or newer", details: nil))
                return
            }
            Task { @MainActor in
                do {
                    switch call.method {
                    case "permission":
                        result(CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess())
                    case "accessibility":
                        // Shows the system prompt when not yet allowed.
                        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                        result(AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary))
                    case "start":
                        guard let window,
                              let args = call.arguments as? [String: Any],
                              let output = args["output"] as? String,
                              let x = args["x"] as? Double, let y = args["y"] as? Double,
                              let w = args["w"] as? Double, let h = args["h"] as? Double,
                              let fps = args["fps"] as? Int,
                              let hevc = args["hevc"] as? Bool,
                              let hideVolume = args["hideVolume"] as? Bool
                        else { throw WindowCaptureError("bad arguments") }
                        guard recorder == nil else { throw WindowCaptureError("already recording") }
                        let next = WindowRecorder(window: window)
                        next.onFailure = { message in
                            WindowCaptureChannel.channel?.invokeMethod("failed", arguments: message)
                        }
                        recorder = next
                        do {
                            try await next.start(
                                output: URL(fileURLWithPath: output),
                                area: CGRect(x: x, y: y, width: w, height: h),
                                fps: fps, hevc: hevc)
                        } catch {
                            try? await next.stop()
                            recorder = nil
                            throw error
                        }
                        // Only while recording; the keys are normal otherwise.
                        if hideVolume { volumeKeys.start() }
                        result(nil)
                    case "stop":
                        volumeKeys.stop()
                        let current = recorder as? WindowRecorder
                        defer { recorder = nil }
                        try await current?.stop()
                        result(nil)
                    default:
                        result(FlutterMethodNotImplemented)
                    }
                } catch {
                    result(FlutterError(code: "capture", message: error.localizedDescription, details: nil))
                }
            }
        }
    }
}

struct WindowCaptureError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// Records one window (picture and this app's sound) to an mp4. Other apps'
/// windows are never in the video, even when they overlap. One instance per
/// recording.
@available(macOS 15.0, *)
@MainActor
final class WindowRecorder: NSObject, SCStreamDelegate, SCRecordingOutputDelegate {
    private weak var window: NSWindow?
    private var stream: SCStream?
    private var activity: NSObjectProtocol?
    private var previousLevel = NSWindow.Level.normal
    private var didStart = false
    private var didFinish = false
    private var failure: Error?
    var onFailure: ((String) -> Void)?

    init(window: NSWindow) {
        self.window = window
        super.init()
    }

    /// `area` is in fractions (0...1) of the Flutter view, origin top-left.
    func start(output url: URL, area: CGRect, fps: Int, hevc: Bool) async throws {
        guard let window, let view = window.contentViewController?.view else {
            throw WindowCaptureError("no window")
        }
        // Flutter stops drawing a window that is completely covered, which
        // would freeze the video, so the window stays on top while recording.
        previousLevel = window.level
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleDisplaySleepDisabled, .idleSystemSleepDisabled],
            reason: "Recording a Juz video")

        guard let screen = window.screen,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { throw WindowCaptureError("the window is not on a screen") }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == number.uint32Value }),
              let target = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) })
        else { throw WindowCaptureError("could not find the window to record") }

        let filter = SCContentFilter(display: display, including: [target])

        // AppKit counts from the bottom left, ScreenCaptureKit from the top left.
        let onScreen = window.convertToScreen(view.convert(view.bounds, to: nil))
        let left = onScreen.minX - screen.frame.minX
        let top = screen.frame.maxY - onScreen.maxY
        let source = CGRect(
            x: left + area.minX * onScreen.width,
            y: top + area.minY * onScreen.height,
            width: area.width * onScreen.width,
            height: area.height * onScreen.height
        ).intersection(CGRect(origin: .zero, size: screen.frame.size))
        guard source.width >= 16, source.height >= 16 else {
            throw WindowCaptureError("the capture area is too small or off screen")
        }

        let scale = CGFloat(filter.pointPixelScale)
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = source
        configuration.width = Int(source.width * scale) / 2 * 2
        configuration.height = Int(source.height * scale) / 2 * 2
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(fps))
        configuration.showsCursor = false
        configuration.capturesAudio = true
        configuration.excludesCurrentProcessAudio = false
        configuration.sampleRate = 48000
        configuration.channelCount = 2
        configuration.scalesToFit = true

        let recording = SCRecordingOutputConfiguration()
        recording.outputURL = url
        recording.outputFileType = .mp4
        recording.videoCodecType = hevc ? .hevc : .h264

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addRecordingOutput(SCRecordingOutput(configuration: recording, delegate: self))
        try await stream.startCapture()
        self.stream = stream

        // Return only once the file is really being written, so that playback
        // can start without losing the first word.
        for _ in 0..<100 where !didStart && failure == nil {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        if let failure { throw failure }
        if !didStart { throw WindowCaptureError("recording did not start") }
    }

    func stop() async throws {
        defer {
            window?.level = previousLevel
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            activity = nil
        }
        guard let stream else { return }
        self.stream = nil
        try? await stream.stopCapture()
        for _ in 0..<600 where !didFinish && failure == nil { // up to 30 s
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        if let failure { throw failure }
        if !didFinish { throw WindowCaptureError("the video file was not finished in time") }
    }

    private func fail(_ error: Error) {
        guard failure == nil else { return }
        failure = error
        onFailure?(error.localizedDescription)
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in self.fail(error) }
    }

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in self.didStart = true }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in self.didFinish = true }
    }

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in self.fail(error) }
    }
}

// MARK: - Volume keys (from FoxCapture2)

/// Hides the macOS volume pop-up while a recording is running.
///
/// macOS draws that overlay itself and it ends up in screen recordings, so
/// instead of fighting it the volume keys are swallowed here and the volume is
/// changed directly through Core Audio. That needs an event tap, which macOS
/// only allows with the Accessibility permission.
///
/// Only active between `start()` and `stop()`; outside a recording the keys
/// behave exactly as usual.
final class VolumeKeyInterceptor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retryTimer: Timer?

    var isRunning: Bool { eventTap != nil || retryTimer != nil }

    /// Starts intercepting. Returns false when the Accessibility permission is
    /// missing: the system prompt is shown, and interception begins by itself
    /// as soon as it is granted.
    @discardableResult
    func start() -> Bool {
        if eventTap != nil { return true }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(options), installTap() { return true }

        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if AXIsProcessTrusted(), self.installTap() {
                timer.invalidate()
                self.retryTimer = nil
            }
        }
        return false
    }

    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    // MARK: - Event tap

    private func installTap() -> Bool {
        let mask = CGEventMask(1 << 14) // NX_SYSDEFINED: media / volume keys
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let interceptor = Unmanaged<VolumeKeyInterceptor>.fromOpaque(refcon).takeUnretainedValue()
                return interceptor.handle(type: type, event: event)
            },
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else { return false }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // macOS switches a tap off if it is slow or after some user input.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        guard type.rawValue == 14,
              let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == 8 else { // NX_SUBTYPE_AUX_CONTROL_BUTTONS
            return Unmanaged.passUnretained(event)
        }

        let keyCode = Int((nsEvent.data1 & 0xFFFF0000) >> 16)
        let keyState = (nsEvent.data1 & 0x0000FF00) >> 8 // 0xA = down, 0xB = up
        // 0 = Sound Up, 1 = Sound Down, 7 = Mute
        guard keyCode == 0 || keyCode == 1 || keyCode == 7 else {
            return Unmanaged.passUnretained(event)
        }

        // Keep system shortcuts working (Option+Volume opens Sound settings, ...).
        let mods = nsEvent.modifierFlags.intersection([.command, .control, .option, .shift])
        let optionShift: NSEvent.ModifierFlags = [.option, .shift]
        if mods != [] && mods != .shift && mods != optionShift {
            return Unmanaged.passUnretained(event)
        }

        if keyState == 0xA {
            // If this output has no software volume, let macOS handle the key.
            if !change(keyCode: keyCode, fine: mods == optionShift) {
                return Unmanaged.passUnretained(event)
            }
        }
        return nil // swallow key-down and key-up
    }

    // MARK: - Core Audio

    private func defaultOutputDevice() -> AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return (status == noErr && device != kAudioObjectUnknown) ? device : nil
    }

    private func isSettable(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Bool {
        var address = address
        guard AudioObjectHasProperty(device, &address) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(device, &address, &settable) == noErr && settable.boolValue
    }

    /// The device's main volume when it has one, otherwise its left/right channels.
    private func volumeAddresses(for device: AudioDeviceID) -> [AudioObjectPropertyAddress] {
        let main = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        if isSettable(device, main) { return [main] }
        return [1, 2]
            .map {
                AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: AudioObjectPropertyElement($0))
            }
            .filter { isSettable(device, $0) }
    }

    private func volume(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Float {
        var address = address
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
        return value
    }

    private func setVolume(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress, _ value: Float) {
        var address = address
        var value = Float32(value)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    private var muteAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
    }

    private func isMuted(_ device: AudioDeviceID) -> Bool {
        var address = muteAddress
        guard AudioObjectHasProperty(device, &address) else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted)
        return muted != 0
    }

    @discardableResult
    private func setMuted(_ device: AudioDeviceID, _ muted: Bool) -> Bool {
        var address = muteAddress
        guard isSettable(device, address) else { return false }
        var value: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    /// Returns false when the output device can't be controlled in software.
    private func change(keyCode: Int, fine: Bool) -> Bool {
        guard let device = defaultOutputDevice() else { return false }
        if keyCode == 7 { return setMuted(device, !isMuted(device)) }

        let addresses = volumeAddresses(for: device)
        guard !addresses.isEmpty else { return false }

        let steps: Float = fine ? 64 : 16
        let current = addresses.map { volume(device, $0) }.max() ?? 0
        let index = (current * steps).rounded() // snap to the step grid like macOS
        let target = min(max((keyCode == 0 ? index + 1 : index - 1) / steps, 0), 1)
        addresses.forEach { setVolume(device, $0, target) }

        if keyCode == 0 && isMuted(device) { setMuted(device, false) } // volume up unmutes
        return true
    }
}
