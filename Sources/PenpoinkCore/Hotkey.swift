/// 「option+space」のような文字列で表すショートカット。
public struct Hotkey: Equatable, Sendable {
    public let keyCode: UInt32
    public let modifiers: Modifiers

    /// key は keyCodes にある名前
    init(key: String, modifiers: Modifiers) {
        keyCode = Self.keyCodes[key]!
        self.modifiers = modifiers
    }

    public init?(_ text: String) {
        var modifiers: Modifiers = []
        var keyCode: UInt32?
        for name in Modifiers.names(in: text) {
            if let modifier = Modifiers(name: name) {
                modifiers.insert(modifier)
            } else {
                guard keyCode == nil, let code = Self.keyCodes[name] else { return nil }
                keyCode = code
            }
        }
        // 修飾キーなし・Shift だけでは通常の文字入力を奪ってしまう（F キーは除く）
        guard let keyCode, !modifiers.subtracting(.shift).isEmpty || Self.functionKeys.contains(keyCode) else { return nil }
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// 画面に出す形（例: ⌥Space）
    public var symbol: String {
        let key = Self.keyCodes.first { $0.value == keyCode }?.key ?? ""
        let symbols = [
            "return": "⏎", "tab": "⇥", "space": "Space", "escape": "⎋", "backspace": "⌫", "left": "←", "right": "→", "down": "↓", "up": "↑",
            "keypad+": "+", "keypad-": "-",
        ]
        return modifiers.symbol + (symbols[key] ?? key.uppercased())
    }

    private static let functionKeys: Set<UInt32> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    private static let keyCodes: [String: UInt32] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
        "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21,
        "6": 22, "5": 23, "9": 25, "7": 26, "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35,
        "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, "return": 36, "tab": 48, "space": 49, "backspace": 51, "escape": 53,
        "-": 27, "=": 24, "[": 33, "]": 30, ";": 41, "'": 39, ",": 43, ".": 47, "/": 44, "`": 50, "\\": 42,
        "keypad+": 69, "keypad-": 78, "left": 123, "right": 124, "down": 125, "up": 126,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111,
    ]
}
