import AppKit
import CoreVideo
import Metal
import PliCore
import Testing
@testable import PliRender

@MainActor @Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil, "needs a GPU"))
struct GlassSurfaceViewTests {
    private func pixelBuffer(width: Int, height: Int) throws -> CVPixelBuffer {
        let attributes: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [CFString: Any]() as CFDictionary,
                                           kCVPixelBufferMetalCompatibilityKey: true]
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        return try #require(buffer)
    }

    @Test func aPixelBufferBecomesATextureWithoutACopy() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let importer = try PixelBufferImporter(device: device)
        let buffer = try pixelBuffer(width: 64, height: 40)
        let mapped = try importer.texture(for: buffer)
        #expect(mapped.texture.width == 64 && mapped.texture.height == 40)
        #expect(mapped.texture.pixelFormat == .bgra8Unorm)
        let surface = try #require(CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue())
        #expect(mapped.texture.iosurface === surface)   // the same memory, not a copy
    }

    @Test func aBufferWithoutAnIOSurfaceIsRefused() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let importer = try PixelBufferImporter(device: device)
        var plain: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, 8, 8, kCVPixelFormatType_32BGRA, nil, &plain)
        #expect(throws: RenderError.allocationFailed) { try importer.texture(for: try #require(plain)) }
    }

    @Test func theDrawableFollowsTheBoundsAtTheBackingScale() throws {
        let view = try GlassSurfaceView(renderer: try GlassRenderer(), frame: NSRect(x: 0, y: 0, width: 100, height: 50))
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        #expect(view.drawableSize == CGSize(width: 100 * scale, height: 50 * scale))
        view.setFrameSize(NSSize(width: 30, height: 20))
        #expect(view.drawableSize == CGSize(width: 30 * scale, height: 20 * scale))
    }

    @Test func itDrawsBlackWithoutAPictureAndTheGlassWithOne() throws {
        let view = try GlassSurfaceView(renderer: try GlassRenderer(), frame: NSRect(x: 0, y: 0, width: 64, height: 40))
        #expect(!view.hasSource)
        #expect(view.draw(progress: 0.5, parameters: .duo, pixelsPerMM: 10))
        try view.setSource(try pixelBuffer(width: 128, height: 80), halfResolution: false)
        #expect(view.hasSource)
        #expect(view.draw(progress: 0.5, parameters: .duo, pixelsPerMM: 10, quality: .light, reduceMotion: true))
        view.clearSource()
        #expect(!view.hasSource)
    }

    /// Tells when the object it is attached to goes.
    private final class Departure {
        let gone: () -> Void
        init(_ gone: @escaping () -> Void) { self.gone = gone }
        deinit { gone() }
    }

    /// The picture of the desktop is not kept in memory once the fold is over, and no later than that.
    @Test func thePictureIsLetGo() async throws {
        let view = try GlassSurfaceView(renderer: try GlassRenderer(), frame: NSRect(x: 0, y: 0, width: 64, height: 40))
        nonisolated(unsafe) var gone = false
        try autoreleasepool {
            let picture = try pixelBuffer(width: 128, height: 80)
            objc_setAssociatedObject(picture, "departure", Departure { gone = true }, .OBJC_ASSOCIATION_RETAIN)
            try view.setSource(picture, halfResolution: false)
            #expect(view.draw(progress: 0.5, parameters: .duo, pixelsPerMM: 10))
        }
        autoreleasepool { view.clearSource() }
        for _ in 0..<50 where !gone { try await Task.sleep(for: .milliseconds(20)) }
        #expect(gone)
    }

    /// At rest it holds no picture of its own, and the next frame is whole again.
    @Test func atRestItHoldsNothing() throws {
        let view = try GlassSurfaceView(renderer: try GlassRenderer(), frame: NSRect(x: 0, y: 0, width: 64, height: 40))
        #expect(!view.holdsFrames)
        #expect(view.draw(progress: 0.5, parameters: .duo, pixelsPerMM: 10))
        #expect(view.holdsFrames && view.layer?.sublayers?.count == 1)
        view.rest()
        view.setFrameSize(NSSize(width: 32, height: 20))
        #expect(!view.holdsFrames && view.layer?.sublayers?.isEmpty != false)
        #expect(view.draw(progress: 0.5, parameters: .duo, pixelsPerMM: 10))
        let metal = try #require(view.layer?.sublayers?.first as? CAMetalLayer)
        #expect(metal.drawableSize == view.drawableSize && metal.frame == view.bounds)
    }
}
