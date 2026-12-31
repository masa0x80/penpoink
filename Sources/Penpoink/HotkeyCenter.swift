import Carbon.HIToolbox
import PenpoinkCore

/// 他のアプリが最前面でも効くショートカット。Carbon の API は特別な権限を必要としない。
final class HotkeyCenter {
    private static let signature: OSType = 0x5045_4E50 // "PENP"
    private var references: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var lastID: UInt32 = 0

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), hotkeyCallback, 1, &spec,
                            Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    func unregister(_ id: UInt32) {
        if let reference = references.removeValue(forKey: id) { UnregisterEventHotKey(reference) }
        handlers[id] = nil
    }

    /// 解除に使う番号を返す。他のアプリと衝突しているなど、登録できなければ nil を返す。
    func register(_ hotkey: Hotkey, handler: @escaping () -> Void) -> UInt32? {
        lastID += 1
        let id = lastID
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotkey.keyCode, hotkey.modifiers.rawValue, EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return nil }
        references[id] = reference
        handlers[id] = handler
        return id
    }

    fileprivate func fire(_ id: UInt32) { handlers[id]?() }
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
    let address = UInt(bitPattern: context)
    // Carbon のイベントはメインスレッドで届く
    MainActor.assumeIsolated {
        guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
        Unmanaged<HotkeyCenter>.fromOpaque(pointer).takeUnretainedValue().fire(id)
    }
    return noErr
}
