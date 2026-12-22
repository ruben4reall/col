import AppKit
import PliCore
import PliRender
import PliSystem

/// The real surfaces: the desktop overlay and the lock screen surface, rebuilt when the target display changes
/// (spec 10.6, 11).
///
/// Each one is made when the fold needs it and let go when it is over: a window that has been on screen keeps a picture
/// of its own the size of the screen, even hidden and empty (23 MB on a 14-inch MacBook Pro, twice), and macOS only
/// takes it back with the window.
@MainActor
public final class OverlayController: SurfacePresenting {
    private let renderer: GlassRenderer?
    private let lockSpace: LockScreenSpace?
    private var configuration: SurfaceConfiguration?
    private var desktop: DesktopSurface?
    private var lock: LockScreenSurface?
    private var wakeObserver: (any NSObjectProtocol)?

    public init(renderer: GlassRenderer?, lockSpace: LockScreenSpace?) {
        self.renderer = renderer
        self.lockSpace = lockSpace
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification,
                                                                         object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lock?.adopt() }
        }
    }

    public var visibleSurfaces: Set<Surface> {
        var visible: Set<Surface> = []
        if desktop?.isVisible == true { visible.insert(.desktop) }
        if lock?.isVisible == true { visible.insert(.lockScreen) }
        return visible
    }

    public func configure(_ new: SurfaceConfiguration) {
        let old = configuration
        configuration = new
        guard old?.display != new.display else {
            desktop?.apply(new)
            lock?.apply(new)
            return
        }
        desktop?.close()
        lock?.close()
        desktop = nil
        lock = nil
        guard let display = new.display else { return }
        Log.surfaces.info("surfaces for display \(display.id), \(display.pixelWidth)x\(display.pixelHeight)")
    }

    /// The surfaces that hold a window now.
    var heldSurfaces: Set<Surface> {
        var held: Set<Surface> = []
        if desktop != nil { held.insert(.desktop) }
        if lock != nil { held.insert(.lockScreen) }
        return held
    }

    private func desktopSurface() -> DesktopSurface? {
        if desktop == nil, let configuration, let display = configuration.display {
            desktop = DesktopSurface(display: display, renderer: renderer, configuration: configuration)
        }
        return desktop
    }

    private func lockSurface() -> LockScreenSurface? {
        if lock == nil, let configuration, let display = configuration.display {
            lock = LockScreenSurface(display: display, renderer: renderer, space: lockSpace, configuration: configuration)
        }
        return lock
    }

    /// Once hidden and without a picture, the desktop's window goes.
    private func letDesktopGo(_ surface: DesktopSurface) {
        guard surface === desktop, !surface.isVisible, !surface.holdsPicture else { return }
        surface.close()
        desktop = nil
    }

    private func letLockGo(_ surface: LockScreenSurface) {
        guard surface === lock, !surface.isVisible else { return }
        surface.close()
        lock = nil
    }

    public func setDesktopSnapshot(_ snapshot: DesktopSnapshot) { desktopSurface()?.setSnapshot(snapshot) }
    public func releaseDesktopSnapshot() {
        guard let desktop else { return }
        desktop.releaseSnapshot()
        // Still fading out, it goes once it is gone.
        if !desktop.isFading { letDesktopGo(desktop) }
    }
    public func setDesktopWallpaper(_ wallpaper: WallpaperSource) { desktopSurface()?.setWallpaper(wallpaper) }
    public func setLockWallpaper(_ wallpaper: WallpaperSource) { lockSurface()?.setWallpaper(wallpaper) }

    public func show(_ surface: Surface) {
        switch surface {
        case .desktop: desktopSurface()?.show()
        case .lockScreen: lockSurface()?.show()
        }
    }

    public func render(_ surface: Surface, progress: Double) {
        switch surface {
        case .desktop: desktopSurface()?.render(progress: progress)
        case .lockScreen: lockSurface()?.render(progress: progress)
        }
    }

    public func hide(_ surface: Surface, fade: Double) {
        switch surface {
        case .desktop:
            guard let desktop else { return }
            desktop.hide(fade: fade) { [weak self] in self?.letDesktopGo(desktop) }
        case .lockScreen:
            guard let lock else { return }
            lock.hide(fade: fade) { [weak self] in self?.letLockGo(lock) }
        }
    }

    public func hideAll() {
        hide(.desktop, fade: 0)
        hide(.lockScreen, fade: 0)
    }
}
