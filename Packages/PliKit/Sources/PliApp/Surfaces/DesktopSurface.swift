import AppKit
import CoreVideo
import PliCore
import PliRender
import PliSystem

/// The overlay above the desktop (spec 10.6): the Metal glass on a capture; without Screen Recording, the glass on the
/// wallpaper, the windows melting into it as the lid starts down; or Basic mode's system blur.
@MainActor
final class DesktopSurface {
    let window: OverlayWindow
    private let glass: GlassSurfaceView?
    private let basic: BasicOverlayView
    private var configuration: SurfaceConfiguration
    private(set) var isVisible = false
    /// Hidden, and still leaving the screen.
    private(set) var isFading = false
    /// A picture waits for the next fold, or for its release.
    var holdsPicture: Bool { glass?.hasSource ?? false }
    /// When the wallpaper arrived, in host time; nil while there is none.
    private var wallpaperArrivedAt: Double?

    init(display: DisplayDescription, renderer: GlassRenderer?, configuration: SurfaceConfiguration) {
        window = OverlayWindow(frame: display.frame)
        let bounds = CGRect(origin: .zero, size: display.frame.size)
        glass = renderer.flatMap { try? GlassSurfaceView(renderer: $0, frame: bounds) }
        basic = BasicOverlayView(frame: bounds)
        self.configuration = configuration
        let container = NSView(frame: bounds)
        for view in [basic, glass].compactMap({ $0 }) as [NSView] {
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
        }
        window.contentView = container
        apply(configuration)
    }

    /// Metal on a capture, unless Basic mode is on or Metal is missing.
    var usesGlass: Bool { !configuration.basic && glass != nil }
    /// Metal on the wallpaper. Until it arrives, Basic mode's blur stands in.
    var usesWallpaper: Bool { configuration.foldsWallpaper && glass != nil && wallpaperArrivedAt != nil }

    func apply(_ configuration: SurfaceConfiguration) {
        self.configuration = configuration
        if !configuration.foldsWallpaper { wallpaperArrivedAt = nil }
        basic.parameters = configuration.glass
        arrange(coverage: 0)
    }

    /// Share of the windows the wallpaper covers. It grows over the first part of the fold, so nothing pops when the
    /// lid starts down or comes back up, and a wallpaper that arrives late fades in over `fadeIn` seconds.
    nonisolated static func wallpaperCoverage(progress: Double, sinceArrival: Double) -> Double {
        let travel = (progress / coveredAt).clamped(to: 0...1)
        let eased = travel * travel * (3 - 2 * travel)
        return min(eased, (sinceArrival / fadeIn).clamped(to: 0...1))
    }

    nonisolated static let coveredAt = 0.14
    nonisolated static let fadeIn = 0.15

    private func arrange(coverage: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glass?.isHidden = !usesGlass && !usesWallpaper
        glass?.alphaValue = usesWallpaper ? coverage : 1
        basic.isHidden = usesGlass || (usesWallpaper && coverage >= 1)
        CATransaction.commit()
    }

    func setSnapshot(_ snapshot: DesktopSnapshot) {
        wallpaperArrivedAt = nil
        setSource(snapshot.pixelBuffer)
        arrange(coverage: 0)
    }

    func setWallpaper(_ wallpaper: WallpaperSource) {
        guard configuration.foldsWallpaper, setSource(wallpaper.pixelBuffer) else { return }
        wallpaperArrivedAt = HostClock.now()
        arrange(coverage: 0)
    }

    @discardableResult
    private func setSource(_ pixelBuffer: CVPixelBuffer) -> Bool {
        guard let glass else { return false }
        do {
            try glass.setSource(pixelBuffer, halfResolution: configuration.halfResolution)
            return true
        } catch {
            glass.clearSource()
            Log.surfaces.error("desktop picture refused: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    func releaseSnapshot() {
        wallpaperArrivedAt = nil
        glass?.clearSource()
        arrange(coverage: 0)
    }

    func show() {
        isVisible = true
        isFading = false
        window.present()
    }

    func render(progress: Double) {
        guard let display = configuration.display else { return }
        if usesWallpaper, let wallpaperArrivedAt {
            arrange(coverage: Self.wallpaperCoverage(progress: progress, sinceArrival: HostClock.now() - wallpaperArrivedAt))
        }
        if usesGlass || usesWallpaper, let glass {
            glass.draw(progress: progress, parameters: configuration.glass, pixelsPerMM: display.pixelsPerMM,
                       quality: configuration.quality, reduceMotion: configuration.reduceMotion)
        }
        if !basic.isHidden { basic.render(progress: progress) }
    }

    func hide(fade: Double, completion: @escaping @MainActor () -> Void = {}) {
        isVisible = false
        isFading = true
        window.dismiss(fade: fade) { [weak self] in
            self?.isFading = false
            self?.glass?.rest()
            completion()
        }
    }

    func close() {
        isVisible = false
        window.orderOut(nil)
        window.close()
    }
}
