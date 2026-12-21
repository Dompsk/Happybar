import AppKit
import Testing
@testable import Happybar

@Test
@MainActor
func liquidGlassMaskReusesLayerAndUpdatesGeometry() throws {
    guard #available(macOS 26.0, *) else { return }

    let view = LiquidGlassContainerView(frame: CGRect(x: 0, y: 0, width: 300, height: 80))
    view.layout()
    let mask = try #require(view.layer?.mask)
    let initialContents = try #require(mask.contents as AnyObject?)

    view.layout()
    #expect(view.layer?.mask === mask)
    #expect((mask.contents as AnyObject?) === initialContents)

    view.updateMaskParameters(usePillMode: true, topCornerRadius: 16, bottomCornerRadius: 14)
    view.layout()
    let pillContents = try #require(mask.contents as AnyObject?)
    #expect(view.layer?.mask === mask)
    #expect(pillContents !== initialContents)

    view.setFrameSize(CGSize(width: 320, height: 90))
    view.layout()
    #expect(view.layer?.mask === mask)
    let resizedContents = try #require(mask.contents as AnyObject?)
    #expect(resizedContents !== pillContents)
    #expect(mask.frame.size == view.bounds.size)
}
