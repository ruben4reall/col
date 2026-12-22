import Darwin
import Dispatch

/// Gives memory back when macOS runs short of it, which comes sooner on a Mac with 8 GB: what can be made again goes,
/// and the pages the allocator keeps for the next time go with it.
@MainActor
final class MemoryCare {
    /// Drops what can be made again.
    var shed: (() -> Void)?
    private var source: DispatchSourceMemoryPressure?

    func start() {
        guard source == nil else { return }
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.shed?()
                // Off the main thread: it walks every zone.
                Task.detached(priority: .utility) { _ = malloc_zone_pressure_relief(nil, 0) }
            }
        }
        source.activate()
        self.source = source
    }

    func stop() {
        source?.cancel()
        source = nil
    }
}
