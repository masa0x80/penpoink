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

/// ポインターの位置に、線と同じ色（不透明度も含む）の輪を描く。
///
/// NSCursor の形を変える方法では、ポインターを速く振って拡大されたときに矢印へ戻ってしまう。
final class RingView: NSView {
    private let ring = CAShapeLayer()
    private let origin: CGPoint
    private var shape: Shape?

    /// 輪の大きさ
    private struct Shape: Equatable {
        /// 輪の線の中心を通る円の直径
        let diameter: CGFloat
        let lineWidth: CGFloat

        /// 外側の直径を線の太さの 6 倍にし、ボタンを押している間は線の太さに揃える。輪の線の太さも比例させる。
        init(width: CGFloat, isPressed: Bool) {
            // 細い線でも見失わず、太い線でも画面を覆わない範囲に収める
            let outer = isPressed ? width : max(18, min(width * 6, width + 125))
            lineWidth = min(max(3, min(width * 1.2, 30)), outer / 2)
            diameter = outer - lineWidth
        }

        var path: CGPath {
            CGPath(ellipseIn: CGRect(x: -diameter / 2, y: -diameter / 2, width: diameter, height: diameter), transform: nil)
        }
    }

    /// origin は、このビューの左下の、全画面で共通の座標
    init(frame: NSRect, origin: CGPoint) {
        self.origin = origin
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        isHidden = true
        ring.fillColor = nil
        layer?.addSublayer(ring)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError() }

    func show(at location: CGPoint, style: LineStyle, isPressed: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        resize(to: Shape(width: style.width, isPressed: isPressed), animated: !isHidden)
        isHidden = false
        ring.strokeColor = style.color.cgColor
        ring.contentsScale = window?.backingScaleFactor ?? 2
        ring.position = CGPoint(x: location.x - origin.x, y: location.y - origin.y)
    }

    private func resize(to newShape: Shape, animated: Bool) {
        guard newShape != shape else { return }
        // 動いている途中でも、今見えている大きさから続ける
        let current = ring.presentation() ?? ring
        let changes = [("path", current.path as Any?), ("lineWidth", current.lineWidth as Any?)]
        let isFirst = shape == nil
        shape = newShape
        ring.path = newShape.path
        ring.lineWidth = newShape.lineWidth
        ring.removeAllAnimations()
        guard animated, !isFirst else { return }
        for (key, value) in changes {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = value
            // 標準の .easeOut より、初めを速く、終わりをゆっくりにする
            animation.duration = 0.35
            animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
            ring.add(animation, forKey: key)
        }
    }
}
