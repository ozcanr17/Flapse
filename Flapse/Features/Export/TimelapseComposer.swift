import AVFoundation
import Foundation
import UIKit
import SwiftUI
import OSLog

private final class CancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
}

/// Timelapse oynatma hızı. Kare hızını (fps) belirler; daha yüksek fps daha hızlı,
/// akıcı bir video demek. Herkese açık bir özellik — Pro gerektirmez.
enum TimelapseSpeed: String, CaseIterable, Identifiable {
    case quarter
    case slow
    case normal
    case fast
    case turbo

    var id: String { rawValue }

    /// Saniyedeki kare sayısı. `normal` = 4 fps (eski 0.5×); diğerleri buna göre ölçeklenir.
    var framesPerSecond: Int32 {
        switch self {
        case .quarter: 1
        case .slow:    2
        case .normal:  4
        case .fast:    8
        case .turbo:   12
        }
    }

    /// Segmentli seçicide gösterilen çarpan etiketi.
    var displayName: String {
        switch self {
        case .quarter: "0.25×"
        case .slow:    "0.5×"
        case .normal:  "1×"
        case .fast:    "2×"
        case .turbo:   "3×"
        }
    }
}

/// Videonun en-boy oranı. Dikey oranlar hikaye/paylaşım, yataylar YouTube tarzı için.
enum TimelapseAspect: String, CaseIterable, Identifiable {
    case threeFour
    case nineSixteen
    case nineEighteen
    case square
    case fourThree
    case sixteenNine

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .threeFour:    "3:4"
        case .nineSixteen:  "9:16"
        case .nineEighteen: "9:18"
        case .square:       "1:1"
        case .fourThree:    "4:3"
        case .sixteenNine:  "16:9"
        }
    }

    /// Genişlik / yükseklik oranı.
    var ratio: CGFloat {
        switch self {
        case .threeFour:    3.0 / 4.0
        case .nineSixteen:  9.0 / 16.0
        case .nineEighteen: 9.0 / 18.0
        case .square:       1
        case .fourThree:    4.0 / 3.0
        case .sixteenNine:  16.0 / 9.0
        }
    }

    /// Uzun kenar sabit tutulur (Pro 2880, ücretsiz 960); kısa kenar orandan türetilir
    /// ve encoder uyumu için 16'nın katına yuvarlanır.
    func renderSize(isPro: Bool) -> CGSize {
        let long: CGFloat = isPro ? 2880 : 960
        func snap(_ value: CGFloat) -> CGFloat { (value / 16).rounded() * 16 }
        if ratio <= 1 {
            return CGSize(width: snap(long * ratio), height: long)
        }
        return CGSize(width: long, height: snap(long / ratio))
    }
}

/// Bir bindirmenin (tarih/not/uygulama etiketi) videonun hangi köşesine yerleşeceği.
enum OverlayCorner: String, CaseIterable, Identifiable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .topLeft:     String(localized: "Sol üst", bundle: .appLanguage)
        case .topRight:    String(localized: "Sağ üst", bundle: .appLanguage)
        case .bottomLeft:  String(localized: "Sol alt", bundle: .appLanguage)
        case .bottomRight: String(localized: "Sağ alt", bundle: .appLanguage)
        }
    }

    /// Metni köşeye hizalayan sol-üst çizim noktası (UIKit koordinatları).
    func origin(textSize: CGSize, canvas: CGSize, margin: CGFloat) -> CGPoint {
        let x: CGFloat
        switch self {
        case .topLeft, .bottomLeft:   x = margin
        case .topRight, .bottomRight: x = canvas.width - textSize.width - margin
        }
        let y: CGFloat
        switch self {
        case .topLeft, .topRight:       y = margin
        case .bottomLeft, .bottomRight: y = canvas.height - textSize.height - margin
        }
        return CGPoint(x: x, y: y)
    }
}

/// Kullanıcının videoya eklediği metin bindirmeleri. Tarih ve not konumu seçilebilir
/// (ve asla aynı köşeye düşmez). Uygulama etiketi her zaman SAĞ ALT köşededir; konumu
/// değiştirilemez, yalnızca Pro kullanıcı gizleyebilir.
struct TimelapseOverlayOptions: Equatable {
    var showDate: Bool = false
    var datePosition: OverlayCorner = .topLeft
    var note: String = ""
    var notePosition: OverlayCorner = .topRight
    var showAppMark: Bool = true

    /// Uygulama etiketinin sabit konumu.
    static let appMarkCorner: OverlayCorner = .bottomRight
}

/// Videoya girecek tek kare: görsel veri + çekildiği tarih (tarih bindirmesi için).
/// Video modu girdilerinde `imageData` yalnızca poster/thumbnail'dir; gerçek klip
/// `videoFileURL`'de tutulur ve `VideoClipComposer` onu kullanır.
struct TimelapseFrame: Equatable, Sendable {
    let imageData: Data
    let capturedAt: Date
    var videoFileURL: URL? = nil
}

/// Kareler arası geçiş: efekt yok ya da kısa, yumuşak bir çapraz geçiş.
enum TimelapseTransition: String, CaseIterable, Identifiable {
    case cut        // efekt yok (sert kesme)
    case smooth     // kısa çapraz geçiş (crossfade)
    case morph      // optik akışla akışkan dönüşüm (AI)
    case adaptive

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cut:    String(localized: "Efekt yok", bundle: .appLanguage)
        case .smooth: String(localized: "Yumuşak", bundle: .appLanguage)
        case .morph:  String(localized: "Akışkan", bundle: .appLanguage)
        case .adaptive: String(localized: "Akıllı", bundle: .appLanguage)
        }
    }
}

/// Manuel hizalama: kullanıcının seçtiği normalize (0…1) özne noktası tüm karelerde
/// tuvalin ortasına getirilir; `zoom` yakınlaştırma çarpanıdır.
struct ManualAlignment: Equatable, Sendable {
    var center: CGPoint
    var zoom: CGFloat
    var rotation: Double = 0
    var targetDiameter: CGFloat? = nil
}

struct TimelapseExportSettings: Equatable {
    static let outputFPS: Int32 = 30
    var slowEndingFrames: Int = 0
    /// Video modunda kliplerin KENDİ sesi korunsun mu? Kapatılırsa yalnızca
    /// seçilen müzik duyulur. Fotoğraf projelerinde anlamsızdır, yok sayılır.
    var keepsClipAudio: Bool = true
    let renderSize: CGSize
    let framesPerSecond: Int32
    let includesWatermark: Bool          // ücretsiz katmanda uygulama etiketi zorunlu
    var overlay: TimelapseOverlayOptions = TimelapseOverlayOptions()
    /// Akıllı Hizalama (Pro): dışa aktarımda özneyi yüz/belirginlik tespitiyle sabitler.
    var smartAlignment: Bool = false
    /// Manuel hizalama (Pro): ayarlıysa Akıllı Hizalama'nın yerine geçer.
    var manualAnchor: ManualAlignment? = nil
    /// Kare başına manuel hizalama (Pro): her fotoğraf ayrı ayrı hizalanmışsa dolu.
    var manualAnchors: [ManualAlignment]? = nil
    /// Kareler arası geçiş.
    var transition: TimelapseTransition = .cut
    var transitionPlan: [TimelapseTransition]? = nil
    /// Akıllı Hizalama'nın hangi özneyi kilitleyeceği (yüz / gövde / karın / grup).
    var alignmentSubject: AlignmentSubject = .auto
    /// Kare ölçeği: 1 = doğal doldurma; <1 uzaklaşır (kenar boşluğu siyah), >1 yakınlaşır.
    var zoom: CGFloat = 1
    /// Videoya eklenecek müzik dosyası (yoksa sessiz).
    var soundtrackURL: URL? = nil
    /// Ritim senkronu: doluysa her kare bir sonraki vuruşa kadar gösterilir.
    var beatTimes: [Double]? = nil
    /// Müziğin videoyla başlayacağı nokta (sn). Kullanıcı "Başlangıç Noktası" ekranından
    /// seçmemişse 0 — parça baştan çalar.
    var soundtrackStartTime: Double = 0

    static func current(
        isPro: Bool,
        speed: TimelapseSpeed = .normal,
        speedMultiplier: Double? = nil,
        aspect: TimelapseAspect = .threeFour,
        zoom: Double = 1,
        overlay: TimelapseOverlayOptions = TimelapseOverlayOptions(),
        smartAlignment: Bool = false,
        manualAnchor: ManualAlignment? = nil,
        manualAnchors: [ManualAlignment]? = nil,
        transition: TimelapseTransition = .cut,
        transitionPlan: [TimelapseTransition]? = nil,
        alignmentSubject: AlignmentSubject = .auto,
        soundtrackURL: URL? = nil,
        beatTimes: [Double]? = nil,
        soundtrackStartTime: Double = 0
    ) -> TimelapseExportSettings {
        let unlocked = FeatureGate.isUnlocked(.highResExport, isPro: isPro)
        let fps = speedMultiplier.map { Int32(min(12, max(1, ($0 * 4).rounded()))) } ?? speed.framesPerSecond
        return TimelapseExportSettings(
            renderSize: aspect.renderSize(isPro: unlocked),
            framesPerSecond: fps,
            includesWatermark: !unlocked,
            overlay: overlay,
            smartAlignment: smartAlignment,
            manualAnchor: manualAnchor,
            manualAnchors: manualAnchors,
            transition: transition,
            transitionPlan: transitionPlan,
            alignmentSubject: alignmentSubject,
            zoom: CGFloat(min(2, max(0.5, zoom))),
            soundtrackURL: soundtrackURL,
            beatTimes: beatTimes,
            soundtrackStartTime: soundtrackStartTime
        )
    }
}

enum TimelapseComposerError: Error, Equatable {
    case notEnoughFrames
    case frameDecodingFailed
    case writerFailed
}

enum TimelapseFrameLayout {
    static func losslessZoom(_ requested: CGFloat) -> CGFloat {
        min(requested, 1)
    }

    static func aspectFitRect(for image: CGSize, canvas: CGSize) -> CGRect {
        guard image.width > 0, image.height > 0, canvas.width > 0, canvas.height > 0 else { return .zero }
        let scale = min(canvas.width / image.width, canvas.height / image.height)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(
            x: (canvas.width - size.width) / 2,
            y: (canvas.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }

    /// Uniform scale needed to contain all output corners after rotating about
    /// a tracked point, without moving that point off its fixed output position.
    static func coveringScale(image: CGSize, canvas: CGSize, source: CGPoint, target: CGPoint, roll: CGFloat) -> CGFloat {
        let undoRoll = CGAffineTransform(rotationAngle: -roll)
        return [CGPoint.zero, CGPoint(x: canvas.width, y: 0), CGPoint(x: 0, y: canvas.height),
                CGPoint(x: canvas.width, y: canvas.height)].reduce(0) { required, corner in
            let ray = CGPoint(x: corner.x - target.x, y: corner.y - target.y).applying(undoRoll)
            let x = ray.x >= 0 ? image.width - source.x : source.x
            let y = ray.y >= 0 ? image.height - source.y : source.y
            return max(required, abs(ray.x) / max(x, 1), abs(ray.y) / max(y, 1))
        }
    }
}

protocol TimelapseComposing {
    func makeVideo(
        from frames: [TimelapseFrame],
        settings: TimelapseExportSettings,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL
}

struct TimelapseComposer: TimelapseComposing {
    static let outroDuration: Double = 2
    private static let alignmentLog = Logger(subsystem: "rozcan.Flapse", category: "SmartAlignment")
    typealias SubjectDetector = @Sendable (Data, AlignmentSubject, () -> Bool) -> FrameAnchor?
    struct PairTrack: Sendable {
        let anchors: [FrameAnchor?]
        let mirrored: [Bool]
    }
    typealias PairDetector = @Sendable ([Data], () -> Bool) -> PairTrack
    typealias FaceTrackDetector = @Sendable ([Data], AlignmentSubject, () -> Bool, (Int) -> Void) -> [FrameAnchor?]
    private let detectSubject: SubjectDetector
    private let detectPair: PairDetector
    private let detectFaceTrack: FaceTrackDetector?

    init() {
        self.init(detectSubject: { data, subject, cancelled in
            FrameAligner.anchor(in: data, subject: subject, cancelled: cancelled)
        }, detectFaceTrack: { photos, subject, cancelled, onScan in
            FrameAligner.faceTrack(for: photos, subject: subject, cancelled: cancelled, onScan: onScan)
        })
    }

    init(detectSubject: @escaping SubjectDetector, detectFaceTrack: FaceTrackDetector? = nil) {
        self.init(detectPair: { photos, cancelled in
            let mirrored = FrameAligner.coupleMirrorFlags(for: photos)
            let anchors = zip(photos, mirrored).map { data, flipped in
                cancelled() ? nil : autoreleasepool { FrameAligner.pairAnchor(in: data, mirrored: flipped) }
            }
            return PairTrack(anchors: anchors, mirrored: mirrored)
        }, detectSubject: detectSubject, detectFaceTrack: detectFaceTrack)
    }

    init(detectPair: @escaping PairDetector, detectSubject: @escaping SubjectDetector,
         detectFaceTrack: FaceTrackDetector? = nil) {
        self.detectSubject = detectSubject
        self.detectPair = detectPair
        self.detectFaceTrack = detectFaceTrack
    }

    static func journeyDays(in frames: [TimelapseFrame]) -> Int {
        guard let first = frames.first?.capturedAt, let last = frames.last?.capturedAt else { return frames.count }
        return max(1, (Calendar.current.dateComponents([.day], from: first, to: last).day ?? 0) + 1)
    }

    static func minimumSubjectEvidence(for subject: AlignmentSubject, frameCount: Int) -> Int {
        // A handful of confident single-animal detections must not lock onto a
        // secondary pet when most of a long sequence has no unique candidate.
        if subject == .animal { return max(2, frameCount / 2 + 1) }
        if subject == .ball { return 1 }
        return max(2, (frameCount + 2) / 3)
    }

    func makeVideo(
        from frames: [TimelapseFrame],
        settings: TimelapseExportSettings,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard frames.count >= 2 else { throw TimelapseComposerError.notEnoughFrames }
        let token = CancellationToken()
        let outroAssets = await Self.outroAssets(days: Self.journeyDays(in: frames))
        let silent = try await withTaskCancellationHandler {
            try await Task.detached(priority: .userInitiated) {
                try Self.render(frames: frames, settings: settings, outroAssets: outroAssets,
                                detectSubject: detectSubject, detectPair: detectPair, detectFaceTrack: detectFaceTrack,
                                isCancelled: { token.isCancelled }, onProgress: onProgress)
            }.value
        } onCancel: {
            token.cancel()
        }
        guard let audio = settings.soundtrackURL else { return silent }
        defer { try? FileManager.default.removeItem(at: silent) }
        return try await SoundtrackMuxer.mux(videoURL: silent, audioURL: audio, startOffset: settings.soundtrackStartTime)
    }

    struct OutroAssets: @unchecked Sendable {
        let logo: CGImage?
        let canvas: UIColor
        let ink: UIColor
        let qr: CGImage?
        let copy: OutroCopy
        let locale: Locale
    }

    struct OutroCopy: Equatable, Sendable {
        let subtitle: String
        let credit: String

        init(days: Int, bundle: Bundle, locale: Locale) {
            subtitle = String(localized: "\(days) günlük değişim", bundle: bundle, locale: locale)
            credit = String(localized: "Flapse ile hazırlandı", bundle: bundle, locale: locale)
        }
    }

    private static func qrCode(for url: URL) -> CGImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(url.absoluteString.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        return CIContext().createCGImage(scaled, from: scaled.extent)
    }

    /// Kapanış kartı, uygulama açılışıyla birebir aynı görünsün: gerçek LogoMark ve
    /// kullanıcının temasındaki zemin/metin renkleri bir kez hazırlanır.
    /// `internal` (VideoClipComposer video-modu outro klibi için bu görsel varlıkları
    /// ve kare üretimini yeniden kullanır — aynı outro tasarımı, ayrı üretim yolu).
    @MainActor
    static func outroAssets(days: Int) -> OutroAssets {
        let locale = Locale(identifier: AppLanguage.currentLocale.identifier)
        let copy = OutroCopy(days: days, bundle: .appLanguage, locale: locale)
        let renderer = ImageRenderer(content: LogoMark(size: 512))
        renderer.scale = 1
        renderer.isOpaque = false
        let defaults = UserDefaults.standard
        let configuration = ThemePreference.configuration(
            themeID: defaults.string(forKey: AppTheme.storageKey) ?? AppTheme.filmNegative.rawValue,
            customEnabled: defaults.bool(forKey: ThemePreference.customEnabledKey),
            primaryHex: defaults.string(forKey: ThemePreference.primaryHexKey) ?? ThemePreference.defaultPrimaryHex,
            secondaryHex: defaults.string(forKey: ThemePreference.secondaryHexKey) ?? ThemePreference.defaultSecondaryHex
        )
        let traits = UITraitCollection(userInterfaceStyle: configuration.preferredColorScheme == .dark ? .dark : .light)
        return OutroAssets(
            logo: renderer.cgImage,
            canvas: UIColor(configuration.palette.canvas).resolvedColor(with: traits),
            ink: UIColor(configuration.palette.ink).resolvedColor(with: traits),
            qr: qrCode(for: LegalLinks.appSite),
            copy: copy,
            locale: locale
        )
    }

    private static func render(
        frames: [TimelapseFrame],
        settings: TimelapseExportSettings,
        outroAssets: OutroAssets,
        detectSubject: SubjectDetector,
        detectPair: PairDetector,
        detectFaceTrack: FaceTrackDetector?,
        isCancelled: @escaping @Sendable () -> Bool,
        onProgress: @Sendable (Double) -> Void
    ) throws -> URL {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("timelapse-\(UUID().uuidString)")
            .appendingPathExtension("mp4")

        let width = Int(settings.renderSize.width)
        let height = Int(settings.renderSize.height)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        var completed = false
        defer {
            if !completed {
                if writer.status == .writing { writer.cancelWriting() }
                try? FileManager.default.removeItem(at: outputURL)
            }
        }
        func abortIfCancelled() throws {
            if isCancelled() { throw CancellationError() }
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        writer.add(input)

        guard writer.startWriting() else { throw TimelapseComposerError.writerFailed }
        writer.startSession(atSourceTime: .zero)

        let useSmart = settings.smartAlignment && settings.manualAnchor == nil && settings.manualAnchors == nil
        let subject = settings.alignmentSubject
        let candidatePair = useSmart && subject == .group ? detectPair(frames.map(\.imageData), isCancelled) : nil
        let pair = candidatePair.flatMap { value in
            value.anchors.count == frames.count && value.mirrored.count == frames.count ? value : nil
        }
        let mirrorFlags = pair?.mirrored ?? Array(repeating: false, count: frames.count)
        let checksSemanticAnchors = useSmart && !subject.usesSceneRegistration
        let progressStep = max(1, frames.count / 40)
        let faceTrack = useSmart && subject.usesFaceTrack
            ? detectFaceTrack?(frames.map(\.imageData), subject, isCancelled) { index in
                if index % progressStep == 0 { onProgress(0.16 * Double(index) / Double(frames.count)) }
            } : nil
        try abortIfCancelled()
        let rawAnchors: [FrameAnchor?] = try pair?.anchors ?? faceTrack ?? (checksSemanticAnchors && subject != .group
            ? try frames.enumerated().map { index, frame in
                try abortIfCancelled()
                if index % progressStep == 0 { onProgress(0.10 * Double(index) / Double(frames.count)) }
                return autoreleasepool { detectSubject(frame.imageData, subject, isCancelled) }
            }
            : Array(repeating: nil, count: frames.count))
        // Smooth detections in the *output*, not by replacing an actual source
        // coordinate with the median position of a different photograph.
        let usableCount = rawAnchors.reduce(0) { $0 + ($1 == nil ? 0 : 1) }
        let canTrackSubject = usableCount >= minimumSubjectEvidence(for: subject, frameCount: frames.count)
        // An unresolved face identity must not be replaced by a nearby adult's
        // features through registration. Keep the original framing in those shots.
        let anchors = canTrackSubject && subject != .group && subject != .ball && faceTrack == nil
            ? FrameAligner.recoveredSubjectAnchors(rawAnchors, frames: frames.map(\.imageData), cancelled: isCancelled)
            : rawAnchors
        let reference: FrameAnchor?
        if canTrackSubject && (subject == .group || subject == .animal) {
            let anchors = rawAnchors.compactMap { $0 }
            let x = anchors.map(\.center.x).sorted()[anchors.count / 2]
            let y = anchors.map(\.center.y).sorted()[anchors.count / 2]
            // A shared target nearer to the natural position (especially for
            // a dog's high nose in a distant frame) reduces synthetic padding.
            let center = subject == .animal
                ? CGPoint(x: min(max(x, 0.42), 0.58), y: min(max(y, 0.35), 0.55))
                : CGPoint(x: x, y: y)
            reference = FrameAnchor(center: center, height: 1, roll: 0)
        } else {
            reference = canTrackSubject ? rawAnchors.lazy.compactMap { $0 }.first : nil
        }

        let sceneTransforms: [CGAffineTransform?]
        var planeProjections = [Int: PlanarSubjectRegistration.Projection]()
        if useSmart, subject != .group, subject != .ball, faceTrack == nil, subject.usesSceneRegistration || !canTrackSubject {
            // Match the output aspect so normalization projects into the same
            // crop used by the renderer, including mixed portrait/landscape input.
            sceneTransforms = FrameAligner.sceneTransforms(
                for: frames.map(\.imageData),
                working: FrameAligner.registrationCanvas(for: settings.renderSize),
                trackPlane: subject == .auto,
                structuralFallback: subject,
                onProjection: { planeProjections[$0] = $1 },
                cancelled: isCancelled
            ) { index in
                if index % progressStep == 0 { onProgress(0.18 * Double(index) / Double(frames.count)) }
            }
        } else {
            sceneTransforms = Array(repeating: nil, count: frames.count)
        }
        if useSmart {
            let followed = anchors.reduce(0) { $0 + ($1 == nil ? 0 : 1) }
            let registered = sceneTransforms.reduce(0) { $0 + ($1 == nil || $1 == .identity ? 0 : 1) }
            alignmentLog.debug("mode=\(subject.rawValue, privacy: .public) frames=\(frames.count) detected=\(usableCount) followed=\(canTrackSubject ? followed : 0) registered=\(registered)")
        }

        // Sabit 30 fps çıktı; her fotoğraf `holdFrames` kadar tutulur (hız bunu belirler).
        // Yumuşak geçiş, fotoğrafın SON birkaç karesini bir sonrakine kısa bir çapraz
        // geçişle bindirir — böylece video da geçiş de akıcı olur, süre uzamaz ve geçiş
        // her zaman kısa kalır (hızlı hızlarda otomatik daha da kısalır).
        let outputFPS = TimelapseExportSettings.outputFPS
        let holdFrames = max(1, Int((Double(outputFPS) / Double(settings.framesPerSecond)).rounded()))
        let baseTransition = max(2, Int((0.2 * Double(outputFPS)).rounded()))

        let slowStart = frames.count - min(frames.count, max(0, settings.slowEndingFrames))
        var beatFrameIndices: [Int64]?
        if let beats = settings.beatTimes, beats.count >= 2 {
            let quantized = beats.prefix(frames.count).map {
                Int64(($0 * Double(outputFPS)).rounded())
            }
            if quantized.count == frames.count,
               zip(quantized, quantized.dropFirst()).allSatisfy({ $1 > $0 }) {
                beatFrameIndices = quantized
            }
        }
        var presentationIndex: Int64 = 0

        func append(_ cgImage: CGImage) throws {
            while !input.isReadyForMoreMediaData {
                try abortIfCancelled()
                guard writer.status == .writing else { throw writer.error ?? TimelapseComposerError.writerFailed }
                usleep(3000)
            }
            let buffer = try pixelBuffer(for: cgImage, adaptor: adaptor, width: width, height: height)
            let time = CMTime(value: presentationIndex, timescale: outputFPS)
            guard adaptor.append(buffer, withPresentationTime: time) else {
                throw TimelapseComposerError.writerFailed
            }
            presentationIndex += 1
        }

        let dateFormatter = makeDateFormatter(locale: outroAssets.locale)
        let hasManualBall = subject == .ball && (settings.manualAnchor?.targetDiameter != nil
            || settings.manualAnchors?.contains(where: { $0.targetDiameter != nil }) == true)
        let backdropContext = useSmart || hasManualBall ? CIContext(options: [.cacheIntermediates: false]) : nil
        func keyframe(_ index: Int) throws -> CGImage {
            guard var image = UIImage(data: frames[index].imageData) else {
                throw TimelapseComposerError.frameDecodingFailed
            }
            if mirrorFlags[index], let mirrored = horizontallyMirrored(image) {
                image = mirrored
            }
            var frameSettings = settings
            if let perFrame = settings.manualAnchors, index < perFrame.count {
                frameSettings.manualAnchor = perFrame[index]
            }
            guard let composed = composeFrame(
                image,
                dateLabel: settings.overlay.showDate ? dateFormatter.string(from: frames[index].capturedAt) : nil,
                anchor: anchors[index],
                reference: reference,
                sceneTransform: sceneTransforms[index],
                planeProjection: planeProjections[index],
                backdropContext: backdropContext,
                settings: frameSettings
            ) else { throw TimelapseComposerError.frameDecodingFailed }
            return composed
        }

        try abortIfCancelled()
        var current = try keyframe(0)

        for index in frames.indices {
            try abortIfCancelled()
            let next = try index + 1 < frames.count ? autoreleasepool { try keyframe(index + 1) } : nil

            let transition = settings.transition == .adaptive
                ? settings.transitionPlan.flatMap { index < $0.count ? $0[index] : nil } ?? .smooth
                : settings.transition
            let wantsTransition = transition != .cut
            let transitionBudget = transition == .morph
                ? max(2, Int((0.30 * Double(outputFPS)).rounded()))
                : baseTransition
            let transitionFrames: Int
            let solidFrames: Int
            if let beatFrameIndices {
                let targetFrame = beatFrameIndices[index]
                if next != nil, wantsTransition {
                    let previousBeat = index > 0 ? beatFrameIndices[index - 1] : 0
                    let available = max(1, Int(targetFrame - max(presentationIndex, previousBeat)))
                    transitionFrames = min(transitionBudget, available)
                    let transitionStart = targetFrame - Int64((transitionFrames - 1) / 2)
                    solidFrames = max(0, Int(transitionStart - presentationIndex))
                } else {
                    transitionFrames = 0
                    solidFrames = max(0, Int(targetFrame - presentationIndex))
                }
            } else {
                let hold = index >= slowStart ? holdFrames * 2 : holdFrames
                transitionFrames = wantsTransition ? min(hold - 1, transitionBudget) : 0
                solidFrames = hold - transitionFrames
            }

            for _ in 0..<solidFrames {
                try autoreleasepool { try append(current) }
            }

            if transitionFrames > 0, let next {
                var didMorph = false
                if transition == .morph {
                    didMorph = try autoreleasepool {
                        try FlowMorpher.renderMorphFrames(
                            from: current,
                            to: next,
                            steps: transitionFrames,
                            canvas: settings.renderSize
                        ) { try append($0) }
                    }
                }
                if !didMorph {
                    for step in 1...transitionFrames {
                        try autoreleasepool {
                            let t = CGFloat(step) / CGFloat(transitionFrames)
                            let progress = t * t * (3 - 2 * t)
                            if let blended = blend(current, next, progress: progress, size: settings.renderSize) {
                                try append(blended)
                            }
                        }
                    }
                }
            }

            let preparation = useSmart ? 0.18 : 0.0
            if index % progressStep == 0 || index == frames.count - 1 {
                onProgress(preparation + (0.96 - preparation) * Double(index + 1) / Double(frames.count))
            }
            if let next { current = next }
        }

        let outroFrames = Int(Double(outputFPS) * outroDuration)
        let lastComposed = UIImage(cgImage: current)
        var finalOutro: CGImage?
        for step in 0..<outroFrames {
            try abortIfCancelled()
            let t = CGFloat(step) / CGFloat(outroFrames - 1)
            if t >= 0.65, let cached = finalOutro {
                try autoreleasepool { try append(cached) }
                continue
            }
            try autoreleasepool {
                if let frame = outroFrame(base: lastComposed, t: t, assets: outroAssets, size: settings.renderSize) {
                    if t >= 0.65 { finalOutro = frame }
                    try append(frame)
                }
            }
        }

        input.markAsFinished()
        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting { finished.signal() }
        finished.wait()

        guard writer.status == .completed else { throw TimelapseComposerError.writerFailed }
        completed = true
        if settings.soundtrackURL == nil { onProgress(1) }
        return outputURL
    }

    static func makeDateFormatter(locale: Locale) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.locale = locale
        return formatter
    }

    // Akıllı Hizalama hedefi: özne karenin yatayda ortasına, dikeyde biraz yukarısına ve
    // sabit bir yüksekliğe oturtulur; böylece tüm karelerde aynı yerde ve boyutta durur.

    private static func horizontallyMirrored(_ image: UIImage) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: image.size, format: format).image { context in
            context.cgContext.translateBy(x: image.size.width, y: 0)
            context.cgContext.scaleBy(x: -1, y: 1)
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func composeFrame(
        _ image: UIImage,
        dateLabel: String?,
        anchor: FrameAnchor?,
        reference: FrameAnchor?,
        sceneTransform: CGAffineTransform?,
        planeProjection: PlanarSubjectRegistration.Projection?,
        backdropContext: CIContext?,
        settings: TimelapseExportSettings
    ) -> CGImage? {
        let size = settings.renderSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.black.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))

            let zoom = settings.alignmentSubject == .group && settings.manualAnchor == nil
                ? TimelapseFrameLayout.losslessZoom(settings.zoom)
                : settings.zoom
            let subjectFillsEdges = zoom >= 1 && settings.smartAlignment && settings.manualAnchor == nil
                && anchor != nil && reference != nil
            let sceneFillsEdges = zoom >= 1 && settings.smartAlignment && settings.manualAnchor == nil
                && settings.alignmentSubject != .group && sceneTransform != nil
            if !subjectFillsEdges && !sceneFillsEdges {
                drawGenerativeFill(image, canvas: size, context: context.cgContext)
            }

            if zoom != 1 {
                context.cgContext.saveGState()
                context.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
                context.cgContext.scaleBy(x: zoom, y: zoom)
                context.cgContext.translateBy(x: -size.width / 2, y: -size.height / 2)
            }

            let isBall = settings.alignmentSubject == .ball
            let ballTransform: CGAffineTransform? = if isBall, let manual = settings.manualAnchor,
                                                      let diameter = manual.targetDiameter {
                SportsBallLayout.placement(image: image.size, canvas: size, center: manual.center,
                                           diameterInPixels: diameter * min(image.size.width, image.size.height),
                                           rotation: manual.rotation)
            } else if isBall, settings.smartAlignment, let anchor, reference != nil {
                SportsBallLayout.placement(image: image.size, canvas: size, center: anchor.center,
                                           diameterInPixels: anchor.height * image.size.height)
            } else {
                nil
            }

            if let ballTransform {
                let ctx = context.cgContext
                drawAlignedEdges(image, imageToCanvas: ballTransform, canvas: size, context: ctx, renderer: backdropContext)
                ctx.saveGState()
                ctx.concatenate(ballTransform)
                image.draw(at: .zero)
                ctx.restoreGState()
            } else if let manual = settings.manualAnchor, !isBall {
                let ctx = context.cgContext
                ctx.saveGState()
                if manual.rotation != 0 {
                    ctx.translateBy(x: size.width / 2, y: size.height / 2)
                    ctx.rotate(by: CGFloat(manual.rotation) * .pi / 180)
                    ctx.translateBy(x: -size.width / 2, y: -size.height / 2)
                }
                image.draw(in: manualRect(for: image, manual: manual, canvas: size))
                ctx.restoreGState()
            } else if !isBall, settings.smartAlignment, let anchor, let reference {
                drawAligned(image, anchor: anchor, reference: reference, subject: settings.alignmentSubject,
                            canvas: size, context: context.cgContext, backdropContext: backdropContext)
            } else if settings.alignmentSubject == .group {
                image.draw(in: TimelapseFrameLayout.aspectFitRect(for: image.size, canvas: size))
            } else if settings.smartAlignment, let sceneTransform {
                if let planeProjection, let backdropContext,
                   let corrected = projectedPlane(image, projection: planeProjection, canvas: size, renderer: backdropContext) {
                    let fit = aspectFillRect(for: image, canvas: size)
                    let initial = CGAffineTransform(scaleX: fit.width / image.size.width, y: fit.height / image.size.height)
                        .concatenating(CGAffineTransform(translationX: fit.minX, y: fit.minY))
                        .concatenating(FrameAligner.canvasTransform(from: sceneTransform, canvas: size))
                    drawAlignedEdges(image, imageToCanvas: initial, canvas: size, context: context.cgContext,
                                     renderer: backdropContext, force: true)
                    corrected.draw(in: CGRect(origin: .zero, size: size))
                } else {
                    drawSceneAligned(image, transform: sceneTransform, canvas: size, context: context.cgContext,
                                     backdropContext: backdropContext)
                }
            } else {
                image.draw(in: aspectFillRect(for: image, canvas: size))
            }

            if zoom != 1 {
                context.cgContext.restoreGState()
            }

            drawOverlays(size: size, dateLabel: dateLabel, settings: settings)
        }
        return rendered.cgImage
    }

    /// İçerik-duyarlı kenar uzatma: fotoğraf bantlı bölgelere aynalanarak taşırılır ve
    /// bu uzantı yumuşatılır. Fotoğraf kendi sahnesinin devamıymış gibi görünen bir zemin
    /// kazanır (bulanık kutu yerine).
    private static func drawGenerativeFill(_ image: UIImage, canvas: CGSize, context: CGContext) {
        let fitScale = min(canvas.width / max(image.size.width, 1), canvas.height / max(image.size.height, 1))
        let fitSize = CGSize(width: image.size.width * fitScale, height: image.size.height * fitScale)
        let fitOrigin = CGPoint(x: (canvas.width - fitSize.width) / 2, y: (canvas.height - fitSize.height) / 2)
        let fitRect = CGRect(origin: fitOrigin, size: fitSize)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let mirrored = UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            let cg = ctx.cgContext
            for row in -1...1 {
                for column in -1...1 {
                    cg.saveGState()
                    let tx = fitRect.midX + CGFloat(column) * fitSize.width
                    let ty = fitRect.midY + CGFloat(row) * fitSize.height
                    cg.translateBy(x: tx, y: ty)
                    cg.scaleBy(x: column.isMultiple(of: 2) ? 1 : -1, y: row.isMultiple(of: 2) ? 1 : -1)
                    image.draw(in: CGRect(x: -fitSize.width / 2, y: -fitSize.height / 2, width: fitSize.width, height: fitSize.height))
                    cg.restoreGState()
                }
            }
        }

        context.interpolationQuality = .high
        if let softened = blurredBackdrop(mirrored, tinyLongSide: 64) {
            softened.draw(in: CGRect(origin: .zero, size: canvas))
        } else {
            mirrored.draw(in: CGRect(origin: .zero, size: canvas))
        }
        UIColor.black.withAlphaComponent(0.16).setFill()
        UIRectFillUsingBlendMode(CGRect(origin: .zero, size: canvas), .normal)
    }

    /// Siyah bantları önlemek için fotoğrafın aşırı küçültülmüş hâli zemin olarak serilir;
    /// büyütülürken yumuşayan pikseller ucuz ve her ortamda çalışan bir "blur" verir.
    /// `tinyLongSide` küçüldükçe bulanıklık artar.
    private static func blurredBackdrop(_ image: UIImage, tinyLongSide: CGFloat = 12) -> UIImage? {
        let long = max(image.size.width, image.size.height, 1)
        let scale = max(tinyLongSide, 2) / long
        let tinySize = CGSize(
            width: max(image.size.width * scale, 2),
            height: max(image.size.height * scale, 2)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let tiny = UIGraphicsImageRenderer(size: tinySize, format: format).image { context in
            context.cgContext.interpolationQuality = .medium
            image.draw(in: CGRect(origin: .zero, size: tinySize))
        }
        let midSize = CGSize(width: tinySize.width * 12, height: tinySize.height * 12)
        return UIGraphicsImageRenderer(size: midSize, format: format).image { context in
            context.cgContext.interpolationQuality = .high
            tiny.draw(in: CGRect(origin: .zero, size: midSize))
        }
    }

    /// Görseli tuvali dolduracak şekilde ortalar (hizalama kapalıyken varsayılan).
    private static func aspectFillRect(for image: UIImage, canvas: CGSize, offset: CGSize = .zero) -> CGRect {
        let scale = max(canvas.width / max(image.size.width, 1), canvas.height / max(image.size.height, 1))
        let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(
            x: (canvas.width - drawSize.width) / 2 + offset.width * drawSize.width,
            y: (canvas.height - drawSize.height) / 2 - offset.height * drawSize.height,
            width: drawSize.width,
            height: drawSize.height
        )
    }

    /// Normalize (0…1) tuval koordinatlarındaki görsel kayıt dönüşümünü gerçek çıktı
    /// boyutuna taşır. X/Y ölçekleri farklı tuval oranlarında ayrıca dönüştürülür;
    /// böylece 9:16 fotoğraf 16:9 videoya yazılırken hizalama büyüyüp kaymaz.
    private static func drawSceneAligned(
        _ image: UIImage,
        transform: CGAffineTransform,
        canvas: CGSize,
        context: CGContext,
        backdropContext: CIContext?
    ) {
        let pixelTransform = FrameAligner.canvasTransform(from: transform, canvas: canvas)
        let rect = aspectFillRect(for: image, canvas: canvas)
        let imageToCanvas = CGAffineTransform(scaleX: rect.width / max(image.size.width, 1),
                                              y: rect.height / max(image.size.height, 1))
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY))
            .concatenating(pixelTransform)
        drawAlignedEdges(image, imageToCanvas: imageToCanvas, canvas: canvas, context: context, renderer: backdropContext)
        context.saveGState()
        context.concatenate(pixelTransform)
        image.draw(in: rect)
        context.restoreGState()
    }

    /// Extend the transformed photo's edge pixels, not a reflected copy of the
    /// entire scene. This prevents a second blurry face outside the true framing.
    /// Work on a small proxy; the actual photograph is still rendered at full quality.
    private static func drawAlignedEdges(
        _ image: UIImage, imageToCanvas: CGAffineTransform, canvas: CGSize,
        context: CGContext, renderer: CIContext?, force: Bool = false
    ) {
        let inverse = imageToCanvas.inverted()
        let source = CGRect(origin: .zero, size: image.size).insetBy(dx: -0.5, dy: -0.5)
        let corners = [CGPoint.zero, CGPoint(x: canvas.width, y: 0),
                       CGPoint(x: 0, y: canvas.height), CGPoint(x: canvas.width, y: canvas.height)]
        guard force || !corners.allSatisfy({ source.contains($0.applying(inverse)) }), let renderer else { return }
        let proxyScale = 144 / max(image.size.width, image.size.height, 1)
        let proxySize = CGSize(width: max((image.size.width * proxyScale).rounded(), 1),
                               height: max((image.size.height * proxyScale).rounded(), 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let proxy = UIGraphicsImageRenderer(size: proxySize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: proxySize))
        }
        guard let cgImage = proxy.cgImage else { return }
        let outputScale = 144 / max(canvas.width, canvas.height, 1)
        let output = CGRect(x: 0, y: 0, width: ceil(canvas.width * outputScale),
                            height: ceil(canvas.height * outputScale))
        // Core Image uses bottom-left; camera/renderer geometry uses top-left.
        let toInput = CGAffineTransform(a: image.size.width / proxySize.width, b: 0, c: 0,
                                       d: -image.size.height / proxySize.height, tx: 0, ty: image.size.height)
        let toOutput = CGAffineTransform(a: output.width / canvas.width, b: 0, c: 0,
                                        d: -output.height / canvas.height, tx: 0, ty: output.height)
        let extensionImage = CIImage(cgImage: cgImage).clampedToExtent()
            .transformed(by: toInput.concatenating(imageToCanvas).concatenating(toOutput))
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 7])
        if let cg = renderer.createCGImage(extensionImage, from: output) {
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: canvas))
        }
    }

    private static func projectedPlane(
        _ image: UIImage, projection: PlanarSubjectRegistration.Projection, canvas: CGSize, renderer: CIContext
    ) -> UIImage? {
        guard projection.imageCorners.count == 4 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let oriented = UIGraphicsImageRenderer(size: canvas, format: format).image { _ in
            image.draw(in: aspectFillRect(for: image, canvas: canvas))
        }
        guard let pixels = oriented.cgImage else { return nil }
        let bounds = CGRect(origin: .zero, size: canvas)
        let corners = projection.imageCorners.map { CIVector(x: $0.x * canvas.width, y: (1 - $0.y) * canvas.height) }
        let warped = CIImage(cgImage: pixels).applyingFilter("CIPerspectiveTransform", parameters: [
            "inputTopLeft": corners[0], "inputTopRight": corners[1],
            "inputBottomRight": corners[2], "inputBottomLeft": corners[3]
        ])
        return renderer.createCGImage(warped, from: bounds).map { UIImage(cgImage: $0) }
    }

    /// Manuel hizalama: seçilen özne noktasını tuval ortasına getirip zoom uygular.
    private static func manualRect(for image: UIImage, manual: ManualAlignment, canvas: CGSize) -> CGRect {
        let base = max(canvas.width / max(image.size.width, 1), canvas.height / max(image.size.height, 1))
        let scale = base * max(manual.zoom, 0.2)
        let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let point = CGPoint(x: manual.center.x * drawSize.width, y: manual.center.y * drawSize.height)
        return CGRect(
            x: canvas.width * 0.5 - point.x,
            y: canvas.height * 0.5 - point.y,
            width: drawSize.width,
            height: drawSize.height
        )
    }

    /// İki tam kareyi yumuşak çapraz geçişle harmanlar (crossfade).
    /// Video kapanışı: son kare tema zeminine yumuşakça karışır, ardından logo uygulama
    /// açılışındaki gibi dönerek ve yaylanarak belirir; "Flapse" yazısı altına gelir.
    static func outroFrame(base: UIImage, t: CGFloat, assets: OutroAssets, size: CGSize) -> CGImage? {
        let fadeP = min(1, max(0, t / 0.2))
        let animP = min(1, max(0, (t - 0.16) / 0.34))
        let textP = min(1, max(0, (t - 0.4) / 0.18))

        func easeOut(_ x: CGFloat) -> CGFloat { 1 - pow(1 - x, 3) }
        func easeOutBack(_ x: CGFloat) -> CGFloat {
            let c1: CGFloat = 1.70158
            let c3 = c1 + 1
            return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            let ctx = context.cgContext

            assets.canvas.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            if fadeP < 1 {
                base.draw(in: CGRect(origin: .zero, size: size), blendMode: .normal, alpha: 1 - fadeP)
            }

            guard animP > 0 else { return }

            let shortSide = min(size.width, size.height)
            let logoSize = shortSide * 0.20
            let text = "Flapse" as NSString
            let fontSize = logoSize * 0.22
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .semibold),
                .foregroundColor: assets.ink.withAlphaComponent(textP)
            ]
            let textSize = text.size(withAttributes: attributes)
            let spacing = logoSize * 0.2
            let contentHeight = logoSize + spacing + textSize.height
            let logoCenter = CGPoint(
                x: size.width / 2,
                y: (size.height - contentHeight) / 2 + logoSize / 2 - (size.width > size.height ? shortSide * 0.11 : 0)
            )

            let rotation = CGFloat(-120) * (1 - easeOut(animP)) * .pi / 180
            let scale = 0.6 + 0.4 * easeOutBack(animP)
            ctx.saveGState()
            ctx.translateBy(x: logoCenter.x, y: logoCenter.y)
            ctx.rotate(by: rotation)
            ctx.scaleBy(x: scale, y: scale)
            ctx.setAlpha(min(1, animP * 1.6))
            let logoRect = CGRect(x: -logoSize / 2, y: -logoSize / 2, width: logoSize, height: logoSize)
            if let logo = assets.logo {
                UIImage(cgImage: logo).draw(in: logoRect)
            } else {
                drawLogoMark(in: logoRect, alpha: 1)
            }
            ctx.restoreGState()

            if textP > 0 {
                let titleOrigin = CGPoint(
                    x: (size.width - textSize.width) / 2,
                    y: logoCenter.y + logoSize / 2 + spacing
                )
                text.draw(at: titleOrigin, withAttributes: attributes)

                let subtitle = assets.copy.subtitle as NSString
                let subtitleAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: fontSize * 0.62, weight: .medium),
                    .foregroundColor: assets.ink.withAlphaComponent(0.82 * textP)
                ]
                let subtitleSize = subtitle.size(withAttributes: subtitleAttributes)
                subtitle.draw(
                    at: CGPoint(
                        x: (size.width - subtitleSize.width) / 2,
                        y: titleOrigin.y + textSize.height + fontSize * 0.35
                    ),
                    withAttributes: subtitleAttributes
                )

                if let qr = assets.qr {
                    let qrSide = shortSide * (size.width > size.height ? 0.145 : 0.125)
                    let padding = qrSide * 0.15
                    let boxSide = qrSide + padding * 2
                    let boxRect = CGRect(
                        x: (size.width - boxSide) / 2,
                        y: size.height - boxSide - shortSide * 0.085,
                        width: boxSide,
                        height: boxSide
                    )
                    ctx.saveGState()
                    ctx.setAlpha(textP)
                    let boxPath = UIBezierPath(roundedRect: boxRect, cornerRadius: boxSide * 0.18)
                    UIColor.white.setFill()
                    boxPath.fill()
                    ctx.interpolationQuality = .none
                    UIImage(cgImage: qr).draw(in: boxRect.insetBy(dx: padding, dy: padding))
                    ctx.restoreGState()

                    let caption = assets.copy.credit as NSString
                    let captionAttributes: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: max(fontSize * 0.52, shortSide * 0.028), weight: .semibold),
                        .foregroundColor: assets.ink.withAlphaComponent(0.80 * textP)
                    ]
                    let captionSize = caption.size(withAttributes: captionAttributes)
                    caption.draw(
                        at: CGPoint(
                            x: (size.width - captionSize.width) / 2,
                            y: boxRect.minY - captionSize.height - qrSide * 0.18
                        ),
                        withAttributes: captionAttributes
                    )
                }
            }
        }
        return image.cgImage
    }

    private static func blend(_ first: CGImage, _ second: CGImage, progress: CGFloat, size: CGSize) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            UIColor.black.setFill()
            UIRectFill(rect)
            UIImage(cgImage: first).draw(in: rect, blendMode: .normal, alpha: 1)
            UIImage(cgImage: second).draw(in: rect, blendMode: .normal, alpha: Double(progress))
        }
        return rendered.cgImage
    }

    /// Özneyi hedef konum, boyut VE açıya getirir: ölçekler, döndürür (yüz roll'ü) ve
    /// kaydırır. Yüzsüz kareler için roll 0'dır (yalnızca konum + boyut hizalanır).
    private static func drawAligned(
        _ image: UIImage,
        anchor: FrameAnchor,
        reference: FrameAnchor,
        subject: AlignmentSubject,
        canvas: CGSize,
        context: CGContext,
        backdropContext: CIContext?
    ) {
        let fitScale = min(canvas.width / max(image.size.width, 1), canvas.height / max(image.size.height, 1))
        let fillScale = max(canvas.width / max(image.size.width, 1), canvas.height / max(image.size.height, 1))
        let sourcePoint = CGPoint(x: anchor.center.x * image.size.width, y: anchor.center.y * image.size.height)
        if subject == .group {
            let fit = TimelapseFrameLayout.aspectFitRect(for: image.size, canvas: canvas)
            let target = CGPoint(x: fit.minX + reference.center.x * fit.width,
                                 y: fit.minY + reference.center.y * fit.height)
            let scale = fittingVisibleSubject(anchor.extent, image: image.size, canvas: canvas,
                                              source: sourcePoint, target: target, roll: 0, preferred: fitScale)
            let placement = CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(CGAffineTransform(translationX: target.x - sourcePoint.x * scale,
                                                y: target.y - sourcePoint.y * scale))
            drawAlignedEdges(image, imageToCanvas: placement, canvas: canvas, context: context, renderer: backdropContext)
            context.saveGState()
            context.concatenate(placement)
            image.draw(at: .zero)
            context.restoreGState()
            return
        }
        var scale: CGFloat
        let targetY: CGFloat
        let roll: CGFloat
        if subject.preservesSubjectScale {
            scale = fillScale
            targetY = subject == .belly ? 0.55 : 0.48
            roll = 0
        } else {
            targetY = subject == .animal ? reference.center.y : 0.42
            let height = (subject == .animal ? 0.27 : 0.34) * canvas.height
            let natural = height / max(anchor.height * image.size.height, 1)
            let minScale = subject == .animal ? fitScale * 0.85 : fitScale
            scale = min(max(natural, minScale), max(fillScale * (subject == .animal ? 1.75 : 1.35), fitScale))
            // A tilted animal eye line also encodes pose, especially on a
            // close three-quarter view. Preserve most of that pose instead of
            // turning the whole photograph to make the eye line horizontal.
            let maxRoll: CGFloat = subject == .animal ? 0.14 : 0.32
            roll = -min(max(anchor.roll, -maxRoll), maxRoll)
        }
        let targetX = subject == .animal ? reference.center.x : 0.5
        let target = CGPoint(x: targetX * canvas.width, y: targetY * canvas.height)
        let subjectInImage = sourcePoint
        if !subject.preservesSubjectScale {
            let required = TimelapseFrameLayout.coveringScale(image: image.size, canvas: canvas,
                                                            source: subjectInImage, target: target, roll: roll)
            let faceBudget = canvas.height * 0.45 / max(anchor.height * image.size.height, 1)
            let cropBudget = min(faceBudget, fillScale * 1.65)
            // Prefer a full bleed only where it neither clips the head nor
            // needlessly magnifies an extreme edge pose.
            if required <= cropBudget { scale = max(scale, required) }
        }
        scale = fittingVisibleSubject(anchor.extent, image: image.size, canvas: canvas,
                                      source: sourcePoint, target: target, roll: roll, preferred: scale)
        let imageToCanvas = CGAffineTransform(translationX: -subjectInImage.x, y: -subjectInImage.y)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(rotationAngle: roll))
            .concatenating(CGAffineTransform(translationX: target.x, y: target.y))
        drawAlignedEdges(image, imageToCanvas: imageToCanvas, canvas: canvas, context: context, renderer: backdropContext)

        context.saveGState()
        context.concatenate(imageToCanvas)
        image.draw(at: .zero)
        context.restoreGState()
    }

    /// Backs the camera out only if the proposed pan/roll would cut an already
    /// visible anatomical point. Does not resize subjects to a uniform height.
    private static func fittingVisibleSubject(
        _ extent: CGRect?, image: CGSize, canvas: CGSize, source: CGPoint, target: CGPoint,
        roll: CGFloat, preferred: CGFloat
    ) -> CGFloat {
        guard let extent, !extent.isEmpty, !extent.isNull, !extent.isInfinite else { return preferred }
        let rotate = CGAffineTransform(rotationAngle: roll)
        let xs = [extent.minX, extent.maxX]
        let ys = [extent.minY, extent.maxY]
        var allowed = preferred
        let margin = min(canvas.width, canvas.height) * 0.025
        for x in xs {
            for y in ys {
                let p = CGPoint(x: x * image.width - source.x, y: y * image.height - source.y).applying(rotate)
                if p.x > 0 { allowed = min(allowed, (canvas.width - target.x - margin) / p.x) }
                if p.x < 0 { allowed = min(allowed, (target.x - margin) / -p.x) }
                if p.y > 0 { allowed = min(allowed, (canvas.height - target.y - margin) / p.y) }
                if p.y < 0 { allowed = min(allowed, (target.y - margin) / -p.y) }
            }
        }
        return max(preferred * 0.63, allowed)
    }

    /// Tarih / not / uygulama etiketini seçilen köşelere çizer. Ücretsiz katmanda
    /// uygulama etiketi (filigran) her zaman görünür; Pro kullanıcı gizleyebilir.
    private static func drawOverlays(size: CGSize, dateLabel: String?, settings: TimelapseExportSettings) {
        let overlay = settings.overlay
        let margin = size.width * 0.03
        let fontSize = size.height * 0.022

        func draw(_ string: String, at corner: OverlayCorner) {
            guard let label = overlayLabel(string, canvas: size, corner: corner) else { return }
            overlayLabelFill.setFill()
            UIBezierPath(roundedRect: label.background, cornerRadius: label.radius).fill()
            label.text.draw(in: label.frame)
        }

        if let dateLabel {
            draw(dateLabel, at: overlay.datePosition)
        }
        draw(overlay.note, at: overlay.notePosition)
        // Uygulama etiketi her zaman sağ altta; ücretsiz katmanda zorunlu, Pro'da gizlenebilir.
        if settings.includesWatermark || overlay.showAppMark {
            drawAppMark(canvas: size, margin: margin, fontSize: fontSize)
        }
    }

    static let overlayLabelFill = UIColor.black.withAlphaComponent(0.56)

    static func overlayLabel(_ string: String, canvas: CGSize, corner: OverlayCorner)
        -> (text: NSAttributedString, frame: CGRect, background: CGRect, radius: CGFloat)? {
        let value = string.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !value.isEmpty else { return nil }
        let size = min(canvas.height * 0.022, canvas.width * 0.046)
        let dx = size * 0.42
        let dy = size * 0.20
        let maxWidth = canvas.width * 0.45 - 2 * dx
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: size, weight: .semibold),
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraph
        ]
        let text = NSAttributedString(string: value, attributes: attributes)
        let textSize = CGSize(width: min(maxWidth, ceil(text.size().width)), height: ceil(text.size().height))
        let backgroundSize = CGSize(width: textSize.width + 2 * dx, height: textSize.height + 2 * dy)
        let origin = corner.origin(textSize: backgroundSize, canvas: canvas, margin: canvas.width * 0.03)
        let background = CGRect(origin: origin, size: backgroundSize)
        return (text, background.insetBy(dx: dx, dy: dy), background, size * 0.28)
    }

    private static func drawAppMark(canvas: CGSize, margin: CGFloat, fontSize: CGFloat) {
        let mark = appMark(canvas: canvas, margin: margin, fontSize: fontSize)
        UIColor.black.withAlphaComponent(0.68).setFill()
        UIBezierPath(roundedRect: mark.background, cornerRadius: mark.radius).fill()
        mark.text.draw(in: mark.frame)
    }

    static func appMark(canvas: CGSize, margin: CGFloat, fontSize: CGFloat) -> (text: NSAttributedString, frame: CGRect, background: CGRect, radius: CGFloat) {
        let size = max(fontSize, min(canvas.width, canvas.height) * 0.030)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: size, weight: .semibold),
            .foregroundColor: UIColor.white,
            .kern: size * 0.07
        ]
        let text = NSAttributedString(string: "FLAPSE", attributes: attributes)
        let textSize = text.size()
        let dx = size * 0.42
        let dy = size * 0.20
        let frame = CGRect(x: canvas.width - margin - textSize.width - dx, y: canvas.height - margin - textSize.height - dy,
                           width: ceil(textSize.width), height: ceil(textSize.height))
        return (text, frame, frame.insetBy(dx: -dx, dy: -dy), size * 0.28)
    }

    private static func drawLogoMark(in rect: CGRect, alpha: CGFloat = 0.5) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        context.setAlpha(alpha)
        UIColor(red: 0.18, green: 0.545, blue: 0.341, alpha: 1).setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: rect.width * 0.24).fill()
        let aperture = rect.insetBy(dx: rect.width * 0.26, dy: rect.width * 0.26)
        context.setStrokeColor(UIColor.white.cgColor)
        context.setLineWidth(rect.width * 0.06)
        context.strokeEllipse(in: aperture)
        context.restoreGState()
    }

    static func pixelBuffer(
        for image: CGImage,
        adaptor: AVAssetWriterInputPixelBufferAdaptor,
        width: Int,
        height: Int
    ) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        if let pool = adaptor.pixelBufferPool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        }
        if buffer == nil {
            let attributes = [
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true
            ] as CFDictionary
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &buffer)
        }
        guard let buffer else { throw TimelapseComposerError.writerFailed }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { throw TimelapseComposerError.writerFailed }

        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}
