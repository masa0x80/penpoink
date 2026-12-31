/// 修飾キーの組み合わせ。値は Carbon のビットと同じ。
public struct Modifiers: OptionSet, Equatable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let command = Modifiers(rawValue: 0x0100)
    public static let shift = Modifiers(rawValue: 0x0200)
    public static let option = Modifiers(rawValue: 0x0800)
    public static let control = Modifiers(rawValue: 0x1000)

    /// 「option」や「ctrl+option」のような文字列から作る。修飾キー以外を含むか、空なら nil。
    public init?(_ text: String) {
        self = []
        for name in Self.names(in: text) {
            guard let modifier = Modifiers(name: name) else { return nil }
            insert(modifier)
        }
        if isEmpty { return nil }
    }

    init?(name: String) {
        switch name {
        case "cmd", "command": self = .command
        case "shift": self = .shift
        case "opt", "option", "alt": self = .option
        case "ctrl", "control": self = .control
        default: return nil
        }
    }

    /// 画面に出す形（例: ⌃⌥）
    public var symbol: String {
        [(Modifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .filter { contains($0.0) }.map(\.1).joined()
    }

    static func names(in text: String) -> [String] {
        text.lowercased().split(separator: "+", omittingEmptySubsequences: false).map { $0.filter { !$0.isWhitespace } }
    }
}
