import CoreGraphics
import Foundation
import Testing
@testable import ApolloShellCore

struct HotCornersTests {
    let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)

    @Test func parsesDockPrefs() {
        let h = HotCorners(prefs: ["wvous-br-corner": NSNumber(value: 14), "wvous-tl-corner": "1",
                                   "wvous-tr-corner": NSNumber(value: 0), "autohide": true])
        #expect(h.action(.bottomRight) == 14)
        #expect(h.action(.bottomLeft) == 0)
        #expect(h.isReserved(.bottomRight))
        #expect(!h.isReserved(.topLeft))
        #expect(!h.isReserved(.topRight))
        #expect(!h.isReserved(.bottomLeft))
        #expect(h.reserved == [.bottomRight])
        #expect(HotCorners(prefs: [:]) == .none)
        #expect(HotCorners.keys == ["wvous-tl-corner", "wvous-tr-corner", "wvous-bl-corner", "wvous-br-corner"])
    }

    @Test func pointsNearReservedCorner() {
        let h = HotCorners([.bottomRight: 14])
        #expect(h.isReserved(CGPoint(x: 1727, y: 0), in: screen))
        #expect(h.isReserved(CGPoint(x: 1700, y: 20), in: screen))
        #expect(!h.isReserved(CGPoint(x: 1690, y: 0), in: screen))
        #expect(!h.isReserved(CGPoint(x: 0, y: 0), in: screen))
        #expect(!HotCorners.none.isReserved(CGPoint(x: 1727, y: 0), in: screen))
        #expect(HotCorners.corner(near: CGPoint(x: 3, y: 1110), in: screen) == .topLeft)
        #expect(HotCorners.corner(near: CGPoint(x: 800, y: 500), in: screen) == nil)
    }

    @Test func otherScreensUseTheirOwnCorners() {
        let right = CGRect(x: 1728, y: 0, width: 1920, height: 1080)
        let h = HotCorners([.bottomLeft: 2])
        #expect(h.isReserved(CGPoint(x: 1730, y: 2), in: right))
        #expect(!h.isReserved(CGPoint(x: 1730, y: 2), in: screen))
    }

    @Test func mirrorSwapsSides() {
        let h = HotCorners([.bottomRight: 14, .topLeft: 2]).mirrored
        #expect(h.reserved == [.topRight, .bottomLeft])
    }

    @Test func trimsWideStripAwayFromCorner() {
        let h = HotCorners([.bottomRight: 14])
        let strip = CGRect(x: 1200, y: -2, width: 528, height: 4)
        let t = h.trimmed(strip, in: screen)
        #expect(t.minX == 1200)
        #expect(t.maxX == 1728 - HotCorners.reach)
        #expect(HotCorners.none.trimmed(strip, in: screen) == strip)
        let far = CGRect(x: 600, y: -2, width: 400, height: 4)
        #expect(h.trimmed(far, in: screen) == far)
    }

    @Test func trimsTallStripAwayFromCorner() {
        let h = HotCorners([.topLeft: 5, .bottomLeft: 3])
        let t = h.trimmed(CGRect(x: 0, y: 0, width: 2, height: 1117), in: screen)
        #expect(t.minY == HotCorners.reach)
        #expect(t.maxY == 1117 - HotCorners.reach)
    }

    @Test func stripFullyInsideCornerVanishes() {
        let h = HotCorners([.bottomRight: 14])
        let t = h.trimmed(CGRect(x: 1710, y: 0, width: 18, height: 4), in: screen)
        #expect(t.width == 0)
    }
}

struct WindowManagerPrefsTests {
    @Test func macOSDefaultsWhenKeysMissing() {
        let w = WindowManagerPrefs(prefs: [:])
        #expect(!w.stageManager)
        #expect(w.edgeTiling && w.topTiling && w.optionTiling && w.tileMargins)
        #expect(w.edgeGap == WindowManagerPrefs.tileMargin)
        #expect(!w.stripShown)
    }

    @Test func readsChangedValues() {
        let w = WindowManagerPrefs(prefs: ["GloballyEnabled": NSNumber(value: true), "AutoHide": NSNumber(value: false),
                                           "EnableTiledWindowMargins": NSNumber(value: false),
                                           "EnableTilingByEdgeDrag": NSNumber(value: false)])
        #expect(w.stageManager && w.stripShown)
        #expect(!w.tileMargins && w.edgeGap == 0)
        #expect(!w.edgeTiling && w.topTiling)
    }

    @Test func stripOnlyCollidesWithLeftBar() {
        var w = WindowManagerPrefs()
        w.stageManager = true
        #expect(w.stripCovered(by: .left))
        #expect(!w.stripCovered(by: .right))
        #expect(!w.stripCovered(by: .top))
        w.stripHidden = true
        #expect(!w.stripCovered(by: .left))
    }
}

struct TiledClampTests {
    let screen = CGRect(x: 0, y: 25, width: 1728, height: 1092)

    @Test func leftTileWithMarginKeepsMarginFromBar() {
        let tile = CGRect(x: 8, y: 33, width: 852, height: 1076)
        let r = WindowClamp.clampedFrame(window: tile, screen: screen, reservedWidth: 44, edgeGap: 16)
        #expect(r == CGRect(x: 52, y: 33, width: 808, height: 1076))
        #expect(WindowClamp.clampedFrame(window: r!, screen: screen, reservedWidth: 44, edgeGap: 16) == nil)
    }

    @Test func withoutMarginsTileIsPushedNotShrunk() {
        let tile = CGRect(x: 8, y: 33, width: 852, height: 1076)
        let r = WindowClamp.clampedFrame(window: tile, screen: screen, reservedWidth: 44)
        #expect(r?.minX == 44)
        #expect(r?.width == 852)
    }

    @Test func flushTileStillShrinksWithMargins() {
        let tile = CGRect(x: 0, y: 25, width: 864, height: 1092)
        let r = WindowClamp.clampedFrame(window: tile, screen: screen, reservedWidth: 44, edgeGap: 16)
        #expect(r == CGRect(x: 44, y: 25, width: 820, height: 1092))
    }

    @Test func rightBarMirrorsMargin() {
        let tile = CGRect(x: 868, y: 33, width: 852, height: 1076)
        let r = WindowClamp.clampedFrame(window: tile, screen: screen, reservedWidth: 44, side: .right, edgeGap: 16)
        #expect(r == CGRect(x: 868, y: 33, width: 808, height: 1076))
    }

    @Test func topBarKeepsMarginBelowBar() {
        let tile = CGRect(x: 8, y: 33, width: 1712, height: 538)
        let r = WindowClamp.clampedFrame(window: tile, screen: screen, reservedWidth: 44, side: .top, edgeGap: 16)
        #expect(r == CGRect(x: 8, y: 77, width: 1712, height: 494))
    }

    @Test func bottomBarKeepsMarginAboveBar() {
        let tile = CGRect(x: 8, y: 579, width: 1712, height: 530)
        let r = WindowClamp.clampedFrame(window: tile, screen: screen, reservedWidth: 44, side: .bottom, edgeGap: 16)
        #expect(r == CGRect(x: 8, y: 579, width: 1712, height: 486))
    }

    @Test func handPlacedWindowFarFromEdgeIsMoved() {
        let w = CGRect(x: 30, y: 200, width: 600, height: 400)
        let r = WindowClamp.clampedFrame(window: w, screen: screen, reservedWidth: 44, edgeGap: 16)
        #expect(r == CGRect(x: 44, y: 200, width: 600, height: 400))
    }
}
