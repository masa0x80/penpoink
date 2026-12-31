import CoreGraphics
import Foundation

public struct Config: Equatable, Sendable {
    /// 書き込みモードを始める・終えるショートカット。nil なら割り当てない
    public var hotkey = Hotkey("option+control+space")
    /// 線を描く・消す・太さを変えるときに押す修飾キー
    public var operationModifiers: Modifiers = [.option, .control]
    public var line = LineStyle()

    /// 直近の線を消すショートカット
    public var undoHotkey: Hotkey { Hotkey(key: "backspace", modifiers: operationModifiers) }
    /// 線を太くするショートカット。＋ は、Shift を押しても押さなくてもよい
    public func thickerHotkeys(isJIS: Bool) -> [Hotkey] {
        let plus = isJIS ? ";" : "="
        let withShift = operationModifiers.union(.shift)
        return [Hotkey(key: plus, modifiers: operationModifiers), Hotkey(key: "keypad+", modifiers: operationModifiers)]
            + (withShift == operationModifiers ? [] : [Hotkey(key: plus, modifiers: withShift)])
    }

    /// 線を細くするショートカット
    public var thinnerHotkeys: [Hotkey] {
        ["-", "keypad-"].map { Hotkey(key: $0, modifiers: operationModifiers) }
    }

    public init() {}

    /// ファイルがなければ nil を返す。間違いがあれば、直す場所の分かる例外を投げる。
    public static func read(from url: URL) throws -> Config? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Config(toml: String(contentsOf: url, encoding: .utf8))
    }

    public init(toml: String) throws {
        let root = try TOMLDocument(toml).root
        if let value = root[["hotkey"]] {
            guard case .string(let text) = value else { throw ConfigError(key: "hotkey") }
            hotkey = Hotkey(text)
            if hotkey == nil, !text.isEmpty { throw ConfigError(key: "hotkey") }
        }
        if let value = root[["operationModifier"]] {
            guard case .string(let text) = value, let modifiers = Modifiers(text) else {
                throw ConfigError(key: "operationModifier")
            }
            operationModifiers = modifiers
        }
        if let value = root[["line"]] {
            guard case .table = value else { throw ConfigError(key: "line") }
        }
        if let value = root[["line", "color"]] {
            guard case .string(let text) = value, let color = LineColor(hex: text) else {
                throw ConfigError(key: "line.color")
            }
            line.color = color
        }
        if let value = root[["line", "width"]] {
            let width: Double? = switch value {
            case .integer(let value): Double(value)
            case .float(let value): value
            default: nil
            }
            guard let width, LineStyle.widthRange.contains(width) else { throw ConfigError(key: "line.width") }
            line.width = width
        }
    }

    /// 開発時は環境変数 PENPOINK_HOME で置き場所を切り替えられる。
    public static var standardFile: URL {
        let folder = if let root = ProcessInfo.processInfo.environment["PENPOINK_HOME"], !root.isEmpty {
            URL(fileURLWithPath: root, isDirectory: true)
        } else {
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/penpoink", isDirectory: true)
        }
        return folder.appendingPathComponent("config.toml")
    }

    /// 初回に作るファイルの内容。既定値と同じ設定になる。
    public static let template = """
        # 書き込みモードを始める・終えるキー。"" にすると割り当てない（メニューバーからは操作できる）
        hotkey = "option+control+space"

        # 線の操作で押すキー: "control" "option" "shift" "cmd"（"option+control" のような組み合わせも可）
        # 押しながらドラッグすると線を描く。Backspace で直近の線を消し、+ と - で太さを変える
        operationModifier = "option+control"

        [line]
        # 線の色: "#RRGGBB" か、不透明度を加えた "#RRGGBBAA"
        color = "#D65F5288"
        # 線の太さ（ポイント。0.5〜200）
        width = 8

        """

    /// すでにあるファイルや、リンク切れのシンボリックリンクには書き込まない。
    public static func createIfMissing(at url: URL) throws {
        let manager = FileManager.default
        guard (try? manager.attributesOfItem(atPath: url.path)) == nil else { return }
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(template.utf8).write(to: url, options: .withoutOverwriting)
    }
}

public struct ConfigError: LocalizedError, Equatable {
    public let key: String
    public var errorDescription: String? { "\(key) の値が正しくありません" }
}

public struct LineStyle: Equatable, Sendable {
    public var color = LineColor(red: 0xD6 / 255, green: 0x5F / 255, blue: 0x52 / 255, alpha: 0x88 / 255)
    public var width = 8.0
    static let widthRange = 0.5...200.0

    public init() {}

    /// 1 ポイント単位で太さを変える。細くするときは 1 で止める。
    public mutating func changeWidth(by delta: Double) {
        let minimum = min(width, 1)
        width = min(max(width + delta, minimum), Self.widthRange.upperBound)
    }
}

public struct LineColor: Equatable, Sendable {
    public let red, green, blue, alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double) {
        (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha)
    }

    /// 「#RRGGBB」か「#RRGGBBAA」
    public init?(hex: String) {
        let digits = hex.dropFirst()
        guard hex.first == "#", digits.count == 6 || digits.count == 8, digits.allSatisfy(\.isHexDigit),
              let value = UInt32(digits.count == 6 ? digits + "FF" : digits, radix: 16) else { return nil }
        func component(_ shift: UInt32) -> Double { Double((value >> shift) & 0xFF) / 255 }
        self.init(red: component(24), green: component(16), blue: component(8), alpha: component(0))
    }

    public var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
}
