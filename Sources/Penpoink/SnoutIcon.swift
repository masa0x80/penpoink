import AppKit

/// メニューバーに出すブタの鼻。アプリのアイコンと同じく、底が平らで上が丸い。
enum SnoutIcon {
    private nonisolated static let size = NSSize(width: 19, height: 16)

    /// isFilled なら塗りつぶして鼻の穴を抜き、そうでなければ輪郭と鼻の穴を描く。
    static func image(isFilled: Bool) -> NSImage {
        let image = NSImage(size: size, flipped: true) { @Sendable _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, isFilled: isFilled)
            return true
        }
        // メニューバーの明るさに合わせて、システムが色を付ける
        image.isTemplate = true
        return image
    }

    private nonisolated static func draw(in context: CGContext, isFilled: Bool) {
        let frame = CGRect(x: 1, y: 1.5, width: 17, height: 13)
        let nostrils = CGMutablePath()
        for x in [frame.midX - 2.7, frame.midX + 2.7] {
            nostrils.addEllipse(in: CGRect(x: x - 1.2, y: 6.4, width: 2.4, height: 4))
        }
        context.setFillColor(.black)
        context.setStrokeColor(.black)
        if isFilled {
            context.addPath(outline(in: frame))
            context.addPath(nostrils)
            context.fillPath(using: .evenOdd)
        } else {
            let lineWidth = 1.6
            context.setLineWidth(lineWidth)
            context.addPath(outline(in: frame.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)))
            context.strokePath()
            context.addPath(nostrils)
            context.fillPath()
        }
    }

    /// 座標は左上が原点
    private nonisolated static func outline(in rect: CGRect) -> CGPath {
        let domeHeight = rect.height * 0.58
        let corner = rect.width / 4
        let shoulder = rect.minY + domeHeight
        let path = CGMutablePath()
        path.addArc(
            center: .zero, radius: 1, startAngle: .pi, endAngle: 2 * .pi, clockwise: false,
            transform: CGAffineTransform(translationX: rect.midX, y: shoulder).scaledBy(x: rect.width / 2, y: domeHeight))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.midX, y: rect.maxY), radius: corner)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: shoulder), radius: corner)
        path.closeSubpath()
        return path
    }
}
