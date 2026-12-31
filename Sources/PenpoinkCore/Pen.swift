import CoreGraphics

/// 1 本の線。座標は、すべての画面で共通のもの（左下が原点）。
public struct Stroke: Equatable, Sendable {
    public internal(set) var points: [CGPoint]
    public let style: LineStyle

    /// 点の間を曲線でつなぎ、手の動きに近い滑らかな線にする。
    public var path: CGPath {
        let path = CGMutablePath()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        for (point, next) in zip(points, points.dropFirst()).dropFirst() {
            path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
        }
        path.addLine(to: points[points.count - 1])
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
