import AppKit
import Carbon.HIToolbox
import PenpoinkCore

/// 他のアプリが最前面でも効くショートカット。Carbon の API は特別な権限を必要としない。
final class HotkeyCenter {
    private static let signature: OSType = 0x5045_4E50 // "PENP"
    private var references: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var lastID: UInt32 = 0
    private var repeatingIDs: Set<UInt32> = []
    private var repeatTimer: Timer?

    /// 最後に使ったキーボードが JIS 配列か
    static var isJISKeyboard: Bool { Int(KBGetLayoutType(Int16(LMGetKbdType()))) == Int(kKeyboardJIS) }

    init() {
        let specs = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), hotkeyCallback, specs.count, specs,
                            Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    func unregister(_ id: UInt32) {
        if let reference = references.removeValue(forKey: id) { UnregisterEventHotKey(reference) }
        handlers[id] = nil
        if repeatingIDs.remove(id) != nil { stopRepeating() }
    }

    /// 解除に使う番号を返す。他のアプリと衝突しているなど、登録できなければ nil を返す。
    /// repeats なら、押し続けている間、システムのキーリピートの速さで繰り返す。
    func register(_ hotkey: Hotkey, repeats: Bool = false, handler: @escaping () -> Void) -> UInt32? {
        lastID += 1
        let id = lastID
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotkey.keyCode, hotkey.modifiers.rawValue, EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return nil }
        references[id] = reference
        handlers[id] = handler
        if repeats { repeatingIDs.insert(id) }
        return id
    }

    func press(_ id: UInt32) {
        stopRepeating()
        handlers[id]?()
        guard repeatingIDs.contains(id) else { return }
        let timer = Timer(
            fire: Date(timeIntervalSinceNow: NSEvent.keyRepeatDelay), interval: NSEvent.keyRepeatInterval, repeats: true
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.handlers[id]?() }
        }
        RunLoop.main.add(timer, forMode: .common)
        repeatTimer = timer
    }

    func stopRepeating() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }
}

private nonisolated func hotkeyCallback(
    _: EventHandlerCallRef?, event: EventRef?, context: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let context else { return OSStatus(eventNotHandledErr) }
    var hotkeyID = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
        MemoryLayout<EventHotKeyID>.size, nil, &hotkeyID)
    guard status == noErr else { return status }
    let id = hotkeyID.id
    let isPressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
    let address = UInt(bitPattern: context)
    // Carbon のイベントはメインスレッドで届く
    MainActor.assumeIsolated {
        guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
        let center = Unmanaged<HotkeyCenter>.fromOpaque(pointer).takeUnretainedValue()
        if isPressed { center.press(id) } else { center.stopRepeating() }
    }
    return noErr
}
