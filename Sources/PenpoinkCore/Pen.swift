import CoreGraphics

/// 1 本の線。座標は、すべての画面で共通のもの（左下が原点）。
public struct Stroke: Equatable, Sendable {
    public internal(set) var points: [CGPoint]
    public let style: LineStyle

}

/// 点の間を曲線でつなぎ、手の動きに近い滑らかな線にする。点が増えたときは、増えた分だけを継ぎ足す。
public final class StrokePath {
    /// 最後の点へ向かう直線を除いた、もう形の変わらない部分
    private let curves = CGMutablePath()
    public private(set) var pointCount = 0

    public init() {}

    /// points は、前に渡したものの後ろに点を足したもの。
    public func extend(to points: [CGPoint]) -> CGPath {
        for index in pointCount..<max(pointCount, points.count) {
            let point = points[index]
            if index == 0 {
                curves.move(to: point)
            } else if index > 1 {
                let control = points[index - 1]
                curves.addQuadCurve(
                    to: CGPoint(x: (control.x + point.x) / 2, y: (control.y + point.y) / 2), control: control)
            }
        }
        pointCount = max(pointCount, points.count)
        guard points.count > 1, let last = points.last, let path = curves.mutableCopy() else { return CGMutablePath() }
        path.addLine(to: last)
        return path
    }
}

/// ポインターとキーとボタンの状態を受け取り、線に変える。
public struct Pen: Sendable {
    public private(set) var strokes: [Stroke] = []
    /// ボタンを押せば描ける状態か。描き始めたあとは、キーを先に離してもボタンを離すまで続く
    public private(set) var isArmed = false
    public private(set) var isDrawing = false
    /// 線を消したあと、押したままのボタンで続きを描かないよう、一度離されるのを待つ
    private var waitsForRelease = false

    public init() {}

    /// 線が変わったら true を返す。
    public mutating func update(location: CGPoint, isKeyDown: Bool, isButtonDown: Bool, style: LineStyle) -> Bool {
        if !isButtonDown {
            // ボタンを押したあとでキーを押したもの（下のアプリでのドラッグ）では描かない
            isArmed = isKeyDown
            waitsForRelease = false
        }
        guard isArmed, isKeyDown, isButtonDown, !waitsForRelease else {
            guard isDrawing else { return false }
            isDrawing = false
            // クリックしただけで動かさなかったものは残さない
            guard let last = strokes.last, last.points.count < 2 else { return false }
            strokes.removeLast()
            return true
        }
        guard isDrawing, let last = strokes.last?.points.last else {
            strokes.append(Stroke(points: [location], style: style))
            isDrawing = true
            return true
        }
        guard hypot(location.x - last.x, location.y - last.y) >= 1 else { return false }
        strokes[strokes.count - 1].points.append(location)
        return true
    }

    /// 直近の線を消す。線が変わったら true を返す。
    public mutating func undo() -> Bool {
        isDrawing = false
        waitsForRelease = true
        return strokes.popLast() != nil
    }
}
