import AppKit
import PenpoinkCore
import Testing
@testable import Penpoink

@Suite struct InkTests {
    /// 左下が原点の座標で、色の付いた点の不透明度を返す。
    private func alpha(of view: NSView, at point: CGPoint) throws -> Double {
        let (width, height) = (Int(view.bounds.width), Int(view.bounds.height))
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        view.layer?.render(in: context)
        let data = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return Double(data[(height - 1 - Int(point.y)) * width * 4 + Int(point.x) * 4 + 3]) / 255
    }

    @Test func drawsAtScreenPosition() throws {
        // メインの左上にある画面を想定し、原点をずらす
        let view = InkView(frame: NSRect(x: 0, y: 0, width: 200, height: 100), origin: CGPoint(x: -200, y: 50))
        var style = LineStyle()
        style.color = try #require(LineColor(hex: "#FF0000"))
        var pen = Pen()
        _ = pen.update(location: .zero, isKeyDown: true, isButtonDown: false, style: style)
        for x in stride(from: -180.0, through: -100, by: 10) {
            _ = pen.update(location: CGPoint(x: x, y: 80), isKeyDown: true, isButtonDown: true, style: style)
            view.show(pen.strokes)
        }
        #expect(try alpha(of: view, at: CGPoint(x: 50, y: 30)) == 1)
        #expect(try alpha(of: view, at: CGPoint(x: 50, y: 60)) == 0)
        #expect(try alpha(of: view, at: CGPoint(x: 150, y: 30)) == 0)
        view.show([])
        #expect(try alpha(of: view, at: CGPoint(x: 50, y: 30)) == 0)
    }

    @Test func windowPassesMouseThroughAndIsShared() {
        let window = InkWindow(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        #expect(window.ignoresMouseEvents)
        #expect(window.sharingType == .readOnly)
        #expect(!window.canBecomeKey)
        #expect(window.frame == NSRect(x: 0, y: 0, width: 100, height: 100))
    }

    @Test func captureWindowTakesClicksWithoutActivatingApp() {
        let window = CaptureWindow(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        #expect(!window.ignoresMouseEvents)
        #expect(window.canBecomeKey)
        #expect(window.styleMask.contains(.nonactivatingPanel))
    }

    @Test func ringFollowsPointerInLineColor() throws {
        let view = RingView(frame: NSRect(x: 0, y: 0, width: 200, height: 100), origin: CGPoint(x: -200, y: 50))
        var style = LineStyle()
        style.width = 10
        style.color = try #require(LineColor(hex: "#0000FF80"))
        // 外側の直径は 60、輪の線の太さは 12 なので、中心から 18〜30 離れたところに輪がある
        view.show(at: CGPoint(x: -150, y: 100), style: style, isPressed: false)
        for x in [69.0, 79] { #expect(abs(try alpha(of: view, at: CGPoint(x: x, y: 50)) - 0.5) < 0.05) }
        for x in [66.0, 81] { #expect(try alpha(of: view, at: CGPoint(x: x, y: 50)) == 0) }
        #expect(try alpha(of: view, at: CGPoint(x: 50, y: 50)) == 0)
        view.show(at: CGPoint(x: -50, y: 100), style: style, isPressed: false)
        #expect(try alpha(of: view, at: CGPoint(x: 68, y: 50)) == 0)
        #expect(abs(try alpha(of: view, at: CGPoint(x: 175, y: 50)) - 0.5) < 0.05)
        // 押すと、外側の直径が線の太さと同じ 10 になる
        view.show(at: CGPoint(x: -50, y: 100), style: style, isPressed: true)
        #expect(try alpha(of: view, at: CGPoint(x: 175, y: 50)) == 0)
        #expect(abs(try alpha(of: view, at: CGPoint(x: 153, y: 50)) - 0.5) < 0.05)
    }

    @Test func hotkeyRepeatsUntilReleased() async throws {
        let center = HotkeyCenter()
        var counts = [0, 0]
        // 実際には使われない組み合わせで登録する
        let keys = try ["f11", "f12"].map { try #require(Hotkey("ctrl+option+shift+cmd+" + $0)) }
        let once = try #require(center.register(keys[0]) { counts[0] += 1 })
        let repeating = try #require(center.register(keys[1], repeats: true) { counts[1] += 1 })
        defer { [once, repeating].forEach(center.unregister) }
        let wait = NSEvent.keyRepeatDelay + NSEvent.keyRepeatInterval * 5
        center.press(once)
        try await Task.sleep(for: .seconds(wait))
        center.press(repeating)
        #expect(counts == [1, 1])
        try await Task.sleep(for: .seconds(wait))
        center.stopRepeating()
        let count = counts[1]
        #expect(count > 1)
        try await Task.sleep(for: .seconds(wait))
        #expect(counts == [1, count])
    }

    @Test(arguments: [false, true])
    func snoutIconFillsWhileActive(isFilled: Bool) throws {
        let image = SnoutIcon.image(isFilled: isFilled)
        #expect(image.isTemplate)
        let bitmap = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        let scale = Double(bitmap.pixelsWide) / image.size.width
        func isOpaque(_ x: Double, _ y: Double) -> Bool {
            (bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.alphaComponent ?? 0) > 0.5
        }
        // 鼻の穴の間と、鼻の穴
        #expect(isOpaque(9.5, 8.5) == isFilled)
        #expect(isOpaque(6.8, 8.5) != isFilled)
    }

    @Test func readsModifierFlags() {
        #expect(Modifiers(NSEvent.ModifierFlags([.option, .capsLock])) == .option)
        #expect(Modifiers(NSEvent.ModifierFlags([.option, .command])) == [.option, .command])
    }
}
