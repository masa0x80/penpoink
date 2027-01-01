import AppKit
import PenpoinkCore

/// 描くためのキーを押している間だけ出す、クリックを受け取る透明なウインドウ。下のアプリにクリックを渡さず、
/// 本物のポインターを隠せるようにする。
final class CaptureWindow: OverlayWindow {
    override init(frame: NSRect) {
        super.init(frame: frame)
        // 明示的に false にすると、透明な部分でもクリックを受け取る
        ignoresMouseEvents = false
    }

    /// 最前面でないアプリは、キー入力を受けるウインドウがないとポインターを隠せない。
    override var canBecomeKey: Bool { true }
    /// 警告音を鳴らさない
    override func keyDown(with _: NSEvent) {}
}

/// 先端がポインターの位置を指す、線と同じ色（不透明度も含む）の矢印を描く。
///
/// NSCursor の形を変える方法では、ポインターを速く振って拡大されたときに本物の矢印へ戻ってしまう。
final class ArrowView: NSView {
    private let arrow = CAShapeLayer()
    private let origin: CGPoint
    private var size: CGFloat?
    private var shown: Appearance?

    private struct Appearance: Equatable {
        let location: CGPoint
        let style: LineStyle
        let isPressed: Bool
        let scale: CGFloat
    }

    /// origin は、このビューの左下の、全画面で共通の座標
    init(frame: NSRect, origin: CGPoint) {
        self.origin = origin
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        isHidden = true
        layer?.addSublayer(arrow)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError() }

    func show(at location: CGPoint, style: LineStyle, isPressed: Bool) {
        let appearance = Appearance(
            location: location, style: style, isPressed: isPressed, scale: window?.backingScaleFactor ?? 2)
        guard isHidden || appearance != shown else { return }
        shown = appearance
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        resize(to: Self.size(width: style.width, isPressed: isPressed), animated: !isHidden)
        isHidden = false
        arrow.fillColor = style.color.cgColor
        arrow.contentsScale = appearance.scale
        arrow.position = CGPoint(x: location.x - origin.x, y: location.y - origin.y)
    }

    /// 線の太さの 6 倍にし、線を描いている間は見えないよう 0 にする。
    private static func size(width: CGFloat, isPressed: Bool) -> CGFloat {
        // 細い線でも見失わず、太い線でも画面を覆わない範囲に収める
        isPressed ? 0 : max(18, min(width * 6, width + 125))
    }

    /// 先端が原点にあり、左上を指す矢印
    private static func path(size: CGFloat) -> CGPath {
        /// 先端の角度の半分
        let halfAngle = CGFloat.pi / 10
        func point(_ distance: CGFloat, _ angle: CGFloat) -> CGPoint {
            CGPoint(x: size * distance * cos(angle), y: size * distance * sin(angle))
        }
        let axis = -CGFloat.pi / 4
        let path = CGMutablePath()
        path.addLines(between: [
            .zero, point(1.03, axis + halfAngle), point(0.76, axis), point(1.03, axis - halfAngle),
        ])
        path.closeSubpath()
        return path
    }

    private func resize(to newSize: CGFloat, animated: Bool) {
        guard newSize != size else { return }
        // 動いている途中でも、今見えている大きさから続ける
        let current = (arrow.presentation() ?? arrow).path
        let isFirst = size == nil
        size = newSize
        arrow.path = Self.path(size: newSize)
        arrow.removeAllAnimations()
        guard animated, !isFirst else { return }
        let animation = CABasicAnimation(keyPath: "path")
        animation.fromValue = current
        // 標準の .easeOut より、初めを速く、終わりをゆっくりにする
        animation.duration = 0.35
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
        arrow.add(animation, forKey: "path")
    }
}
