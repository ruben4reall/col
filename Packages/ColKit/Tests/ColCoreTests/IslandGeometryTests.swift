import CoreGraphics
import Testing
@testable import ColCore

struct IslandGeometryTests {
    let layout = IslandLayout(notch: NotchMetrics(width: 188, height: 32, centerX: 756, isHardware: true))

    @Test(arguments: [IslandState.collapsed, .peek, .expanded])
    func pathFillsItsShapeExactly(state: IslandState) {
        let shape = layout.shape(for: state)
        let box = IslandPath.make(shape, centerX: 300).boundingBoxOfPath
        #expect(abs(box.minX - (300 - shape.outerWidth / 2)) < 0.001)
        #expect(abs(box.width - shape.outerWidth) < 0.001)
        #expect(abs(box.minY) < 0.001)
        #expect(abs(box.height - shape.height) < 0.001)
    }

    @Test func everyStateMorphsWithTheSameSegments() {
        func segments(_ state: IslandState) -> [CGPathElementType] {
            var types: [CGPathElementType] = []
            IslandPath.make(layout.shape(for: state), centerX: 0).applyWithBlock { types.append($0.pointee.type) }
            return types
        }
        #expect(segments(.collapsed) == segments(.expanded))
        #expect(segments(.peek) == segments(.expanded))
    }

    @Test func theGlassRimLeavesACoreInsideTheOutline() {
        let open = IslandShape(width: 400, height: 180, earRadius: 10, cornerRadius: 34)
        let core = open.inset(by: 10)
        #expect(core.width == 380)
        #expect(core.height == 170)
        #expect(core.cornerRadius == 24)
        #expect(core.earRadius == 0)
        #expect(core.gap == 0)
        let floating = IslandShape(width: 400, height: 180, earRadius: 0, cornerRadius: 34, gap: 6)
        let floatingCore = floating.inset(by: 10)
        #expect(floatingCore.height == 160)
        #expect(floatingCore.gap == 16)
        #expect(IslandShape(width: 12, height: 6, earRadius: 0, cornerRadius: 4).inset(by: 10).width == 0)
        // The core morphs with the island: the same segments as the outline it sits in.
        let segments = { (path: CGPath) -> [CGPathElementType] in
            var types: [CGPathElementType] = []
            path.applyWithBlock { types.append($0.pointee.type) }
            return types
        }
        #expect(segments(IslandPath.make(core, centerX: 300)) == segments(IslandPath.make(open, centerX: 300)))
    }

    @Test func extremeRadiiStayInsideTheBody() {
        let tiny = IslandShape(width: 20, height: 10, earRadius: 40, cornerRadius: 90)
        let box = IslandPath.make(tiny, centerX: 0).boundingBoxOfPath
        #expect(box.height <= 10.001)
        #expect(box.maxY >= 9.999)
    }

    @Test func statesGrowInOrder() {
        let sizes = [IslandState.collapsed, .peek, .expanded].map { layout.shape(for: $0) }
        #expect(sizes[0].width < sizes[1].width && sizes[1].width < sizes[2].width)
        #expect(sizes[0].height < sizes[1].height && sizes[1].height < sizes[2].height)
    }

    @Test func collapsedWindowHugsTheNotch() {
        let size = layout.windowSize(for: .collapsed)
        #expect(size.height == 32)
        #expect(size.width == CGFloat(188 + 8))
    }

    @Test func canvasHoldsEveryStateAndTheContent() {
        let canvas = CGRect(origin: .zero, size: layout.canvasSize)
        for state in [IslandState.collapsed, .peek, .expanded] {
            #expect(canvas.contains(layout.frame(for: state)))
        }
        #expect(layout.frame(for: .expanded).contains(layout.contentFrame))
        #expect(layout.contentFrame.minY == 0)
        #expect(layout.contentFrame.width == layout.shape(for: .expanded).width)
    }

    @Test func wideNotchesStillLeaveRoomAroundTheCamera() {
        let wide = IslandLayout(notch: NotchMetrics(width: 400, height: 38, centerX: 900, isHardware: true))
        #expect(wide.shape(for: .expanded).width == 560)
    }
}

struct IslandWingTests {
    let layout = IslandLayout(notch: NotchMetrics(width: 188, height: 32, centerX: 756, isHardware: true))

    @Test func wingsWidenTheCompactIsland() {
        let plain = layout.shape(for: .collapsed)
        let winged = layout.shape(for: .collapsed, wings: 40)
        #expect(winged.width - plain.width == CGFloat(80))
        #expect(winged.height == plain.height)
    }

    @Test func wingsAreCapped() {
        let capped = layout.shape(for: .collapsed, wings: 1_000)
        #expect(capped.width == 188 + IslandLayout.standardWing * 2)
        let wide = IslandLayout(notch: layout.notch, wingLimit: 160)
        #expect(wide.shape(for: .collapsed, wings: 1_000).width == CGFloat(508))
        #expect(wide.canvasSize == layout.canvasSize)
        #expect(CGRect(origin: .zero, size: wide.canvasSize).contains(wide.frame(for: .peek, wings: 1_000)))
        #expect(IslandLayout(notch: layout.notch, wingLimit: 500).wingLimit == IslandLayout.maximumWing)
        #expect(CGRect(origin: .zero, size: layout.canvasSize).contains(layout.frame(for: .peek, wings: 1_000)))
    }

    @Test func wingItemsSitBesideTheCamera() {
        let left = layout.wingCenter(leading: true, wings: 40)
        let right = layout.wingCenter(leading: false, wings: 40)
        #expect(abs((left.x + right.x) / 2 - layout.canvasSize.width / 2) < 0.001)
        #expect(right.x - left.x == CGFloat(228))
        #expect(left.y == 16)
    }

    @Test func openIslandIgnoresWings() {
        #expect(layout.shape(for: .expanded, wings: 50) == layout.shape(for: .expanded))
    }
}

struct IslandSizeTests {
    let notch = NotchMetrics(width: 188, height: 32, centerX: 756, isHardware: true)

    @Test func sizesGrowInOrder() {
        let widths = IslandSize.allCases.map { IslandLayout(notch: notch, size: $0).shape(for: .expanded).width }
        #expect(widths == widths.sorted())
        #expect(Set(widths).count == IslandSize.allCases.count)
    }

    @Test func smallShowsCompactPagesSmaller() {
        // The room a page is laid out in, the content's insets (20 at the sides, 10 above and 18 below) taken off.
        func room(_ size: IslandSize) -> CGSize {
            CGSize(width: (size.open.width - 40) / size.contentScale, height: (size.open.content - 28) / size.contentScale)
        }
        #expect(room(.small).width >= room(.compact).width)
        #expect(room(.small).height >= room(.compact).height)
        #expect(IslandSize.small.open.width < IslandSize.compact.open.width)
        #expect(IslandSize.allCases.filter { $0 != .small }.allSatisfy { $0.contentScale == 1 })
    }

    @Test func theCanvasFollowsTheSize() {
        let large = IslandLayout(notch: notch, size: .large)
        let canvas = CGRect(origin: .zero, size: large.canvasSize)
        #expect(canvas.contains(large.frame(for: .expanded)))
        #expect(large.contentFrame.width == CGFloat(540))
    }

    @Test func compactStillClearsTheCamera() {
        let wide = NotchMetrics(width: 320, height: 38, centerX: 800, isHardware: true)
        #expect(IslandLayout(notch: wide, size: .compact).shape(for: .expanded).width == CGFloat(480))
    }
}

struct FloatingIslandTests {
    let layout = IslandLayout(notch: NotchMetrics(width: 180, height: 25, centerX: 1280, isHardware: false))

    @Test func floatsBelowTheMenuBar() {
        let closed = layout.shape(for: .collapsed)
        #expect(closed.isFloating)
        #expect(closed.gap == CGFloat(31))
        #expect(closed.earRadius == 0)
        #expect(closed.cornerRadius == closed.height / 2)
    }

    @Test func pathStaysInItsFrame() {
        for state in [IslandState.collapsed, .peek, .expanded] {
            let shape = layout.shape(for: state, wings: 30)
            let box = IslandPath.make(shape, centerX: 400).boundingBoxOfPath
            #expect(abs(box.minY - shape.gap) < 0.001)
            #expect(abs(box.height - shape.height) < 0.001)
            #expect(abs(box.width - shape.width) < 0.001)
        }
    }

    @Test func morphsWithTheSameSegments() {
        func kinds(_ state: IslandState) -> [CGPathElementType] {
            var list: [CGPathElementType] = []
            IslandPath.make(layout.shape(for: state), centerX: 0).applyWithBlock { list.append($0.pointee.type) }
            return list
        }
        #expect(kinds(.collapsed) == kinds(.expanded))
    }

    @Test func windowAndContentFollowTheGap() {
        #expect(layout.windowSize(for: .collapsed).height == CGFloat(31 + 34))
        #expect(layout.contentFrame.minY == CGFloat(31))
        #expect(layout.wingCenter(leading: true, wings: 20).y == CGFloat(31 + 17))
        let canvas = CGRect(origin: .zero, size: layout.canvasSize)
        #expect(canvas.contains(layout.frame(for: .expanded)))
    }

    @Test func theHardwareNotchStillHangs() {
        let notched = IslandLayout(notch: NotchMetrics(width: 188, height: 32, centerX: 756, isHardware: true))
        #expect(notched.shape(for: .collapsed).gap == 0)
    }

@Suite struct MenuBarClearanceTests {
    let notch = NotchMetrics(width: 185, height: 32, centerX: 756, isHardware: true)

    /// How far past the notch's edges a shape reaches, on its wider side.
    func reach(_ shape: IslandShape) -> CGFloat {
        shape.outerWidth / 2 + abs(shape.offset) - notch.width / 2
    }

    @Test func wingsAndTheirSwellStayInsideTheRoomTheyWereGiven() {
        let layout = IslandLayout(notch: notch)
        for room in [CGFloat(40), 60, 90, 140] {
            let wings = WingBudget.allowed(requested: 120, left: room, right: room, overhang: layout.wingOverhang)
            guard !wings.isEmpty else { continue }
            #expect(reach(layout.shape(for: .collapsed, wings: wings)) <= room + 0.001)
            #expect(reach(layout.shape(for: .peek, wings: wings)) <= room + 0.001)
        }
    }

    @Test func aBareIslandSwellsOnlyAsFarAsTheMenuBarLetsIt() {
        var layout = IslandLayout(notch: notch, sideRoom: 9)
        #expect(reach(layout.shape(for: .peek)) <= 9 + 0.001)
        #expect(layout.shape(for: .peek).height > layout.shape(for: .collapsed).height)
        layout.sideRoom = 0
        #expect(layout.shape(for: .peek).width == notch.width)
        layout.sideRoom = nil
        #expect(layout.shape(for: .peek).width == notch.width + 14)
    }

    @Test func theCanvasDoesNotDependOnTheRoom() {
        #expect(IslandLayout(notch: notch, sideRoom: 3).canvasSize == IslandLayout(notch: notch).canvasSize)
    }
}

struct PillIslandTests {
    let notch = NotchMetrics.resolve(screenWidth: 1920, safeAreaTop: 0, leftAreaWidth: nil, rightAreaWidth: nil, menuBarHeight: 24, floating: .pill)
    var layout: IslandLayout { IslandLayout(notch: notch, floating: .pill) }

    @Test func restsInsideTheMenuBarClearOfTheTopEdge() {
        let closed = layout.shape(for: .collapsed)
        #expect(closed.isFloating)
        #expect(closed.gap > 0)
        #expect(closed.gap + closed.height <= 24 - closed.gap + 0.001)
        #expect(closed.cornerRadius == closed.height / 2)
        #expect(closed.width == NotchMetrics.pillWidth)
        // The window hugs the pill, so the rest of the menu bar keeps its clicks.
        #expect(layout.windowSize(for: .collapsed).height <= 24)
    }

    @Test func opensAsACardWithFourRoundCorners() {
        let open = layout.shape(for: .expanded)
        #expect(open.isFloating)
        #expect(open.earRadius == 0)
        #expect(open.width >= IslandSize.standard.open.width)
        let canvas = CGRect(origin: .zero, size: layout.canvasSize)
        #expect(canvas.contains(layout.frame(for: .expanded)))
    }

    @Test func wingItemsSitOnTheMenuBarsMiddleLine() {
        #expect(layout.wingCenter(leading: true, wings: 30).y == 12)
    }

    @Test func sharesTheMenuBarAndHasNoEars() {
        #expect(layout.sharesMenuBar)
        #expect(layout.wingOverhang == 0)
        #expect(!IslandLayout(notch: notch, floating: .below).sharesMenuBar)
    }

    @Test func everyStateMorphsWithTheSameSegments() {
        func kinds(_ state: IslandState) -> [CGPathElementType] {
            var list: [CGPathElementType] = []
            IslandPath.make(layout.shape(for: state, wings: 20), centerX: 0).applyWithBlock { list.append($0.pointee.type) }
            return list
        }
        #expect(kinds(.collapsed) == kinds(.expanded))
        #expect(kinds(.peek) == kinds(.expanded))
    }
}

struct DrawnNotchTests {
    @Test func hangsFromTheTopEdgeLikeARealNotch() {
        let notch = NotchMetrics.resolve(screenWidth: 2560, safeAreaTop: 0, leftAreaWidth: nil, rightAreaWidth: nil, menuBarHeight: 25, floating: .notch)
        let layout = IslandLayout(notch: notch, floating: .notch)
        let closed = layout.shape(for: .collapsed)
        #expect(closed.gap == 0)
        #expect(closed.height == 25)
        #expect(closed.width == 180)
        #expect(layout.sharesMenuBar)
    }

    @Test func aRealNotchIgnoresTheStyle() {
        let notch = NotchMetrics(width: 185, height: 32, centerX: 756, isHardware: true)
        #expect(IslandLayout(notch: notch, floating: .pill).shape(for: .collapsed) == IslandLayout(notch: notch).shape(for: .collapsed))
        #expect(IslandLayout(notch: notch, floating: .notch).shape(for: .collapsed) == IslandLayout(notch: notch).shape(for: .collapsed))
    }

    @Test func aRealNotchCanStillFloatBelowTheMenuBar() {
        let notch = NotchMetrics(width: 185, height: 32, centerX: 756, isHardware: true)
        let below = IslandLayout(notch: notch, floating: .below)
        #expect(below.shape(for: .collapsed).gap == CGFloat(38))
        #expect(!below.sharesMenuBar)
    }
}

@Suite struct OneSidedWingTests {
    let layout = IslandLayout(notch: NotchMetrics(width: 190, height: 32, centerX: 756, isHardware: true))

    @Test func aSingleWingPullsTheBodyToItsSide() {
        let shape = layout.shape(for: .collapsed, wings: Wings(leading: 0, trailing: 60))
        #expect(shape.width == CGFloat(190 + 60))
        #expect(shape.offset == CGFloat(30))
        // The body starts exactly at the notch's left edge and ends 60 points past its right edge.
        let frame = layout.frame(for: .collapsed, wings: Wings(leading: 0, trailing: 60))
        let notchLeft = layout.canvasSize.width / 2 - 95
        #expect(abs(frame.minX + shape.earRadius - notchLeft) < 0.001)
    }

    @Test func theWindowStaysCentredAndCoversTheShape() {
        let wings = Wings(leading: 0, trailing: 60)
        let window = layout.windowSize(for: .collapsed, wings: wings)
        let frame = layout.frame(for: .collapsed, wings: wings)
        let windowMinX = (layout.canvasSize.width - window.width) / 2
        #expect(frame.minX >= windowMinX - 0.001)
        #expect(frame.maxX <= windowMinX + window.width + 0.001)
    }

    @Test func aSingleWingShowsTheValue() {
        let music = CompactPresentation(leading: .symbol("music.note", tint: .white), trailing: .equalizer(tint: .white, playing: true))
        #expect(music.fitted(to: Wings(leading: 0, trailing: 40)) == CompactPresentation(trailing: .equalizer(tint: .white, playing: true)))
        #expect(music.fitted(to: Wings(leading: 40, trailing: 0)) == CompactPresentation(leading: .equalizer(tint: .white, playing: true)))
        #expect(music.fitted(to: Wings(40)) == music)
        #expect(music.fitted(to: .none) == nil)
        let build = CompactPresentation(leading: .symbol("hammer.fill", tint: .orange), trailing: .text("Building", tint: .orange))
        #expect(build.fitted(to: Wings(leading: 32, trailing: 0)) == CompactPresentation(leading: .symbol("hammer.fill", tint: .orange)))
        #expect(build.fitted(to: Wings(leading: 0, trailing: 90)) == CompactPresentation(trailing: .text("Building", tint: .orange)))
        let alone = CompactPresentation(leading: .symbol("mic.fill", tint: .orange))
        #expect(alone.fitted(to: Wings(leading: 0, trailing: 40)) == CompactPresentation(trailing: .symbol("mic.fill", tint: .orange)))
    }
}

}


@Suite struct BeneathTheCameraTests {
    let notch = NotchMetrics(width: 185, height: 32, centerX: 756, isHardware: true)
    var layout: IslandLayout { IslandLayout(notch: notch) }
    let strip = Wings.beneath(leading: 15, trailing: 60)

    @Test func theIslandGrowsDownNeverSideways() {
        let closed = layout.shape(for: .collapsed, wings: strip)
        #expect(closed.width == notch.width)
        #expect(closed.offset == 0)
        #expect(closed.height == notch.height + IslandLayout.beneathHeight)
        // Only the small ears reach past the notch, as they do on the bare island.
        #expect(closed.outerWidth - notch.width <= IslandLayout.wingEar * 2 + 0.001)
        let peek = layout.shape(for: .peek, wings: strip)
        #expect(peek.width == notch.width)
        #expect(peek.height > closed.height)
        #expect(layout.shape(for: .expanded, wings: strip) == layout.shape(for: .expanded))
    }

    @Test func itsItemsSitBelowTheCameraAgainstTheEnds() {
        let mid = layout.canvasSize.width / 2
        let lead = layout.wingCenter(leading: true, wings: strip)
        let trail = layout.wingCenter(leading: false, wings: strip)
        #expect(lead.y > notch.height)
        #expect(lead.y == trail.y)
        #expect(abs(lead.x - (mid - notch.width / 2 + IslandLayout.beneathInset + 7.5)) < 0.001)
        #expect(abs(trail.x - (mid + notch.width / 2 - IslandLayout.beneathInset - 30)) < 0.001)
    }

    @Test func theWindowCoversTheStrip() {
        let window = layout.windowSize(for: .collapsed, wings: strip)
        #expect(window.height == notch.height + IslandLayout.beneathHeight)
        #expect(window.width <= notch.width + IslandLayout.wingEar * 2 + 0.001)
    }

    @Test func itIsNeitherEmptyNorOneSidedAndKeepsBothItems() {
        #expect(!strip.isEmpty)
        #expect(!Wings.beneath(leading: 0, trailing: 20).isOneSided)
        let mic = CompactPresentation(leading: .image(key: "privacy.app"), trailing: .symbol("mic.fill", tint: .orange))
        #expect(mic.fitted(to: strip) == mic)
    }

    @Test func aPillCannotHangBeneath() {
        let pill = IslandLayout(notch: NotchMetrics(width: 72, height: 24, centerX: 960, isHardware: false), floating: .pill)
        #expect(!pill.canHangBeneath)
        #expect(pill.shape(for: .collapsed, wings: strip).height < 24)
        let drawn = IslandLayout(notch: NotchMetrics(width: 185, height: 24, centerX: 960, isHardware: false), floating: .notch)
        #expect(drawn.canHangBeneath)
        #expect(!IslandLayout(notch: notch, floating: .below).canHangBeneath)
    }
}

/// Around a camera in a hole of the screen, where macOS draws an island of its own.
struct HoleIslandTests {
    let layout = IslandLayout(notch: HoleMetricsTests.metrics, size: .small)
    /// macOS's island grown for an activity: about 140 points, on the camera's line.
    let grown: CGFloat = 140

    @Test func floatsOnTheCamerasLine() {
        let rest = layout.shape(for: .collapsed)
        #expect(rest.isFloating)
        #expect(rest.gap == 5)
        #expect(rest.height == 35)
        #expect(rest.width == 59)
        #expect(layout.rowHeight == 35)
        #expect(layout.sharesMenuBar)
    }

    @Test func itsWingsStartBeyondMacOSsIsland() {
        let wings = Wings(40)
        #expect(layout.shape(for: .collapsed, wings: wings).width == layout.notch.width + 80)
        let center = layout.canvasSize.width / 2
        #expect(center - layout.wingCenter(leading: true, wings: wings).x - 20 >= grown / 2)
        #expect(layout.wingCenter(leading: false, wings: wings).x - 20 - center >= grown / 2)
        // On the middle line of the camera.
        #expect(layout.wingCenter(leading: true, wings: wings).y == 22.5)
    }

    @Test func withNoRoomItGoesUnderTheMenuBarNotOverIt() {
        let beneath = Wings.beneath(leading: 15, trailing: 60)
        let strip = layout.frame(for: .collapsed, wings: beneath)
        #expect(layout.canHangBeneath)
        #expect(strip.minY > layout.notch.height)
        #expect(layout.windowSize(for: .collapsed, wings: beneath).height == strip.maxY)
        let item = layout.wingCenter(leading: false, wings: beneath)
        #expect(item.y == strip.midY)
        #expect(item.x + 30 < strip.maxX)
        // The menus keep their clicks and their pointer.
        #expect(layout.hoverFrame(for: .collapsed, wings: beneath) == strip)
    }

    @Test func opensAsACardThatKeepsTheCameraInItsTopRow() {
        let open = layout.shape(for: .expanded)
        #expect(open.gap == 5)
        #expect(open.height == 35 + layout.size.open.content)
        #expect(open.width >= layout.notch.width + 160)
    }

    @Test func thePointerFindsItAgainstTheTopEdge() {
        let hover = layout.hoverFrame(for: .collapsed)
        #expect(hover.minY == 0)
        #expect(hover.maxY == 40)
        #expect(hover.height >= 36)
    }

    @Test func itSwellsOnlyWhereTheMenusLeaveRoom() {
        var layout = layout
        layout.sideRoom = 0
        #expect(layout.shape(for: .peek).width == 59)
        layout.sideRoom = 30
        #expect(layout.shape(for: .peek).width == 73)
    }

    @Test func belowTheMenuBarItIsTheSameIslandAsAnywhere() {
        let below = IslandLayout(notch: HoleMetricsTests.metrics, size: .small, floating: .below)
        #expect(below.style == .below)
        #expect(!below.circlesCamera)
        #expect(below.shape(for: .collapsed).gap > below.notch.height)
    }
}

/// A MacBook Neo: 1204 points wide, no notch, a menu bar of 30 points.
@Suite struct MacBookNeoIslandTests {
    static let notch = NotchMetrics.resolve(screenWidth: 1204, safeAreaTop: 0, leftAreaWidth: nil, rightAreaWidth: nil, menuBarHeight: 30, floating: .island)
    var layout: IslandLayout { IslandLayout(notch: Self.notch, size: .small, floating: .island) }
    var crowded: IslandLayout { var layout = layout; layout.isCrowded = true; return layout }

    @Test func atRestItIsACapsuleInsideTheMenuBar() {
        let rest = layout.shape(for: .collapsed)
        #expect(rest.isFloating && rest.cornerRadius == rest.height / 2)
        #expect(rest.gap == 3 && rest.gap + rest.height == 27)
        #expect(rest.width / rest.height > 3 && rest.width / rest.height < 4)
    }

    @Test(arguments: [22, 24, 25, 30, 33, 37, 45] as [CGFloat]) func itFitsEveryMenuBar(height: CGFloat) {
        let notch = NotchMetrics.resolve(screenWidth: 1204, safeAreaTop: 0, leftAreaWidth: nil, rightAreaWidth: nil, menuBarHeight: height, floating: .island)
        let layout = IslandLayout(notch: notch, floating: .island)
        let rest = layout.shape(for: .collapsed), busy = layout.shape(for: .collapsed, wings: 34)
        #expect(rest.gap >= 2 && rest.gap + rest.height <= height)
        #expect(busy.height >= rest.height && busy.height >= 28)
        // It comes forward, never far over the window below.
        #expect(busy.gap + busy.height <= max(height + 8, 38))
        for state in [IslandState.collapsed, .peek, .expanded] {
            for wings in [Wings.none, 34, .beneath(leading: 34, trailing: 90)] {
                let frame = layout.frame(for: state, wings: wings)
                #expect(frame.minX >= 0 && frame.maxX <= layout.canvasSize.width && frame.maxY <= layout.canvasSize.height)
            }
        }
    }

    /// Half a circle at each end, whichever way up.
    @Test func itsEndsAreRound() {
        let rest = layout.shape(for: .collapsed)
        let path = IslandPath.make(rest, centerX: 100)
        let radius = rest.height / 2, middle = rest.gap + radius
        let left = 100 - rest.width / 2 + radius
        for step in 0...20 {
            let angle = CGFloat(step) / 20 * .pi
            let direction = CGPoint(x: -sin(angle), y: cos(angle))
            #expect(path.contains(CGPoint(x: left + direction.x * (radius - 0.15), y: middle + direction.y * (radius - 0.15))))
            #expect(!path.contains(CGPoint(x: left + direction.x * (radius + 0.15), y: middle + direction.y * (radius + 0.15))))
        }
        #expect(path.boundingBoxOfPath == layout.frame(for: .collapsed).offsetBy(dx: 100 - layout.canvasSize.width / 2, dy: 0))
    }

    /// Without a camera to go around, the pages follow one another in one run, and never go under the buttons.
    @Test func itsPagesShareOneRow() throws {
        let plan = try #require(TabRow.plan(pages: 7, buttons: 2, span: 360))
        #expect(plan.left == 7 && plan.right == 0)
        #expect(plan.cell * 9 <= 360)
        let tight = try #require(TabRow.plan(pages: 9, buttons: 2, span: 250))
        #expect(tight.cell < plan.cell && tight.cell * 11 <= 250)
        #expect(TabRow.plan(pages: 9, buttons: 2, span: 60) == nil)
        #expect(TabRow.plan(pages: 0, buttons: 2, span: 360) == nil)
    }

    @Test func openItStandsClearOfEveryEdge() {
        let open = layout.shape(for: .expanded)
        #expect(open.gap == 8 && open.width == 400 && open.isFloating)
        #expect(layout.contentFrame.minY == 8)
        #expect(layout.rowHeight == 36 && layout.cameraWidth == 0)
        #expect(crowded.shape(for: .expanded) == open)
        #expect(crowded.canvasSize == layout.canvasSize)
    }

    @Test func itStaysCentredWhateverItShows() {
        for wings in [Wings(34), Wings(leading: 34, trailing: 100), Wings(leading: 100, trailing: 0), .beneath(leading: 34, trailing: 100)] {
            #expect(layout.shape(for: .collapsed, wings: wings).offset == 0)
        }
        let one = Wings(leading: 0, trailing: 34)
        #expect(layout.wingCenter(leading: false, wings: one).x == layout.canvasSize.width / 2)
        #expect(layout.shape(for: .collapsed, wings: one).width >= layout.bareWidth)
    }

    @Test func itsItemsSitAtItsTwoEnds() {
        let wings = Wings(leading: 34, trailing: 100)
        let frame = layout.frame(for: .collapsed, wings: wings)
        let left = layout.wingCenter(leading: true, wings: wings), right = layout.wingCenter(leading: false, wings: wings)
        #expect(left.x == frame.minX + 17 && right.x == frame.maxX - 50)
        #expect(left.y == frame.midY && right.y == frame.midY)
    }

    @Test func menusInItsPlaceLeaveAHandleBelowThem() {
        let handle = crowded.frame(for: .collapsed)
        #expect(handle.minY > 30 && handle.height <= 6 && handle.width < layout.bareWidth)
        // A little more than it shows, and nothing of the menu bar.
        #expect(crowded.hoverFrame(for: .collapsed).contains(handle) && crowded.hoverFrame(for: .collapsed).minY >= 30)
        #expect(crowded.shape(for: .peek).height > 20)
        // Free, it can be reached by pushing the pointer against the top of the screen.
        #expect(layout.hoverFrame(for: .collapsed).minY == 0)
        #expect(crowded.shape(for: .collapsed, wings: .beneath(leading: 34, trailing: 34)).gap > 30)
    }

    @Test func underThePointerItSwellsOnlyAsFarAsTheMenusLetIt() {
        var tight = layout
        tight.sideRoom = 21
        #expect(tight.shape(for: .peek).width == layout.bareWidth)
        tight.sideRoom = 28
        #expect(tight.shape(for: .peek).width == layout.bareWidth + 6)
        tight.sideRoom = nil
        #expect(tight.shape(for: .peek).width == layout.bareWidth + 14)
    }

    @Test func anActivityStaysInTheMenuBarWhenItFits() {
        #expect(WingBudget.island(leading: 34, trailing: 34, left: 34, right: 200) == Wings(34))
        #expect(WingBudget.island(leading: 34, trailing: 34, left: nil, right: nil) == Wings(34))
        #expect(WingBudget.island(leading: 0, trailing: 0, left: 0, right: 0) == .none)
        // A long title gives up some width first.
        #expect(WingBudget.island(leading: 34, trailing: 140, left: 60, right: 300) == Wings(leading: 34, trailing: 86))
    }

    @Test func otherwiseItComesBelowTheMenuBarWhole() {
        #expect(WingBudget.island(leading: 34, trailing: 34, left: 20, right: 300) == .beneath(leading: 34, trailing: 34))
        #expect(WingBudget.island(leading: 34, trailing: 140, left: 40, right: 300) == .beneath(leading: 34, trailing: 140))
        // Unread, the menu bar lends it room for an icon and a short line, no more.
        #expect(WingBudget.island(leading: 34, trailing: 52, left: nil, right: nil, readable: false) == Wings(leading: 34, trailing: 52))
        #expect(WingBudget.island(leading: 34, trailing: 140, left: nil, right: nil, readable: false) == Wings(leading: 34, trailing: 70))
        #expect(WingBudget.island(leading: 60, trailing: 140, left: nil, right: nil, readable: false).beneath)
    }
}
