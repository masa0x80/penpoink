import CoreGraphics
import Foundation
import Testing
@testable import PenpoinkCore

@Suite struct ConfigTests {
    @Test func templateMatchesDefaults() throws {
        #expect(try Config(toml: Config.template) == Config())
        #expect(try Config(toml: "") == Config())
    }

    @Test func readsAllValues() throws {
        let config = try Config(toml: """
            hotkey = "ctrl+shift+p"
            operationModifier = "ctrl + option"
            [line]
            color = "#0080ff80"
            width = 2.5
            """)
        #expect(config.hotkey?.symbol == "⌃⇧P")
        #expect(config.operationModifiers == [.control, .option])
        #expect(config.line.color == LineColor(red: 0, green: 128 / 255, blue: 1, alpha: 128 / 255))
        #expect(config.line.width == 2.5)
    }

    @Test func emptyHotkeyMeansUnassigned() throws {
        #expect(try Config(toml: #"hotkey = """#).hotkey == nil)
    }

    @Test(arguments: [
        ("hotkey = \"space\"", "hotkey"), ("hotkey = \"option+\"", "hotkey"), ("hotkey = 1", "hotkey"),
        ("operationModifier = \"\"", "operationModifier"), ("operationModifier = \"option+a\"", "operationModifier"),
        ("line = 3", "line"), ("line.color = \"red\"", "line.color"), ("line.color = \"#12345\"", "line.color"),
        ("line.width = 0", "line.width"), ("line.width = \"5\"", "line.width"),
    ])
    func reportsInvalidKey(toml: String, key: String) {
        #expect(throws: ConfigError(key: key)) { try Config(toml: toml) }
    }

    @Test func createsFileOnlyWhenMissing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("penpoink-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("config.toml")
        #expect(try Config.read(from: file) == nil)
        try Config.createIfMissing(at: file)
        #expect(try Config.read(from: file) == Config())
        try "line.width = 9".write(to: file, atomically: true, encoding: .utf8)
        try Config.createIfMissing(at: file)
        #expect(try Config.read(from: file)?.line.width == 9)
    }
}

@Suite struct LineStyleTests {
    @Test(arguments: [(5.0, 1.0, 6.0), (2.5, -1, 1.5), (1.5, -1, 1), (1, -1, 1), (0.5, -1, 0.5), (0.5, 1, 1.5), (199.5, 1, 200)])
    func changesWidthWithinRange(width: Double, delta: Double, expected: Double) {
        var style = LineStyle()
        style.width = width
        style.changeWidth(by: delta)
        #expect(style.width == expected)
    }
}

@Suite struct PenTests {
    private var pen = Pen()

    private mutating func move(_ x: Double, key: Bool = true, button: Bool = true) -> Bool {
        pen.update(location: CGPoint(x: x, y: 0), isKeyDown: key, isButtonDown: button, style: LineStyle())
    }

    private mutating func undo() -> Bool { pen.undo() }

    /// キーを押したままドラッグして、ボタンを離す
    private mutating func drag(_ xs: Double...) {
        _ = move(xs[0], button: false)
        for x in xs { _ = move(x) }
        _ = move(xs[xs.count - 1], button: false)
    }

    private var xs: [[Double]] { pen.strokes.map { $0.points.map { Double($0.x) } } }

    @Test mutating func drawsOnlyWhileKeyAndButtonAreDown() {
        for x in [0.0, 5] { _ = move(x, button: false) }
        #expect(pen.isArmed)
        #expect(xs.isEmpty)
        drag(10, 20, 30)
        _ = move(40, key: false, button: false)
        #expect(!pen.isArmed)
        drag(60, 70)
        #expect(xs == [[10, 20, 30], [60, 70]])
    }

    @Test mutating func ignoresKeyPressedDuringDrag() {
        _ = move(0, key: false, button: false)
        _ = move(10, key: false)
        #expect(!move(20))
        #expect(!pen.isArmed)
        drag(30, 40)
        #expect(xs == [[30, 40]])
    }

    @Test mutating func staysArmedUntilButtonIsReleased() {
        _ = move(0, button: false)
        for x in [0.0, 10] { _ = move(x) }
        #expect(!move(20, key: false))
        #expect(pen.isArmed)
        _ = move(20, key: false, button: false)
        #expect(!pen.isArmed)
        #expect(xs == [[0, 10]])
    }

    @Test mutating func discardsClickWithoutMovement() {
        _ = move(0, button: false)
        _ = move(0)
        #expect(!move(0.5))
        #expect(move(0.5, button: false))
        #expect(pen.strokes.isEmpty)
    }

    @Test mutating func undoRemovesLatestStroke() {
        #expect(!undo())
        drag(0, 20)
        drag(100, 120)
        #expect(undo())
        #expect(xs == [[0, 20]])
        #expect(undo())
        #expect(pen.strokes.isEmpty)
        drag(200, 220)
        #expect(xs == [[200, 220]])
    }

    @Test mutating func undoStopsStrokeBeingDrawn() {
        drag(0, 20)
        for x in [100.0, 120] { _ = move(x) }
        #expect(undo())
        #expect(!move(140))
        #expect(xs == [[0, 20]])
        drag(200, 220)
        #expect(xs == [[0, 20], [200, 220]])
    }

    @Test func hotkeySymbols() {
        var config = Config()
        #expect(config.hotkey?.symbol == "⌃⌥Space")
        #expect(config.undoHotkey.symbol == "⌃⌥⌫")
        #expect(config.thickerHotkeys(isJIS: false).map(\.symbol) == ["⌃⌥=", "⌃⌥+", "⌃⌥⇧="])
        #expect(config.thickerHotkeys(isJIS: true).map(\.symbol) == ["⌃⌥;", "⌃⌥+", "⌃⌥⇧;"])
        #expect(config.thinnerHotkeys.map(\.symbol) == ["⌃⌥-", "⌃⌥-"])
        // Shift を含む設定では、同じものを重ねて登録しない
        config.operationModifiers = [.command, .shift]
        #expect(config.thickerHotkeys(isJIS: false).map(\.symbol) == ["⇧⌘=", "⇧⌘+"])
    }

    @Test mutating func pathRunsFromFirstToLastPoint() {
        drag(0, 10, 20, 30)
        let path = StrokePath().extend(to: pen.strokes[0].points)
        #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 30, height: 0))
        #expect(path.currentPoint == CGPoint(x: 30, y: 0))
    }

    @Test func extendedPathMatchesPathMadeAtOnce() {
        let points = [(0, 0), (10, 5), (20, -5), (25, 10), (40, 0)].map { CGPoint(x: $0.0, y: $0.1) }
        let path = StrokePath()
        #expect(path.extend(to: []).isEmpty)
        for count in 1...points.count {
            let head = Array(points.prefix(count))
            #expect(path.extend(to: head) == StrokePath().extend(to: head))
        }
    }
}
