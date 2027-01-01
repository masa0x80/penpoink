import AppKit
import PenpoinkCore

/// 書き込みモード。すべての画面を透明なウインドウで覆い、線を表示する。
///
/// 線のウインドウはマウスの操作を受け取らず、下のアプリにそのまま通す。描くためのキーを押している間だけ、別の
/// ウインドウでクリックを受け取る。ポインターとキーは一定の間隔で読み取るので、アクセシビリティなどの権限は必要ない。
final class InkOverlay {
    var config = Config()
    var onChange: () -> Void = {}
    private(set) var isActive = false
    private(set) var windows: [InkWindow] = []
    private var captureWindows: [CaptureWindow] = []
    private var isCapturing = false
    private var hideAttempts = 0
    private var finishRestoring: (() -> Void)?
    private static let clearCursor = NSCursor(
        image: NSImage(size: NSSize(width: 16, height: 16), flipped: false) { @Sendable _ in true }, hotSpot: .zero)
    private var pen = Pen()
    private var timer: Timer?
    private var isPollingFast = false
    private var screenObserver: (any NSObjectProtocol)?

    func toggle() { isActive ? stop() : start() }

    func start() {
        guard !isActive else { return }
        isActive = true
        pen = Pen()
        showWindows()
        startPolling(fast: false)
        // ディスプレイをつないだり外したりしても、書いた線を残す
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.showWindows() }
        }
        onChange()
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        timer?.invalidate()
        timer = nil
        screenObserver.map(NotificationCenter.default.removeObserver)
        screenObserver = nil
        closeWindows()
        onChange()
    }

    /// ポインターとキーを読み取る間隔を決める。描くためのキーに触れていない間は、間隔を空けて負荷を減らす。
    private func startPolling(fast: Bool) {
        timer?.invalidate()
        isPollingFast = fast
        let timer = Timer(timeInterval: fast ? 1.0 / 120 : 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        let modifiers = Modifiers(NSEvent.modifierFlags)
        update(
            location: NSEvent.mouseLocation, modifiers: modifiers,
            isButtonDown: NSEvent.pressedMouseButtons & 1 != 0)
        // 組み合わせの一部を押した時点で速め、揃ったときにすぐ描けるようにする
        let needsFast = pen.isArmed || !modifiers.isDisjoint(with: config.operationModifiers)
        if needsFast != isPollingFast { startPolling(fast: needsFast) }
    }

    /// ほかの修飾キーも押しているとき（⌃⌥⌘ のショートカットなど）は描かない。
    func update(location: CGPoint, modifiers: Modifiers, isButtonDown: Bool) {
        let hasChanged = pen.update(
            location: location, isKeyDown: modifiers == config.operationModifiers, isButtonDown: isButtonDown,
            style: config.line)
        if hasChanged { windows.forEach { $0.ink.show(pen.strokes) } }
        setCapturing(pen.isArmed, at: location)
        for window in windows {
            if pen.isArmed {
                window.arrow.show(at: location, style: config.line, isPressed: isButtonDown)
            } else if !window.arrow.isHidden {
                window.arrow.isHidden = true
            }
        }
    }

    private func setCapturing(_ isOn: Bool, at location: CGPoint = .zero) {
        guard isOn != isCapturing else {
            if isOn { hidePointer(at: location) }
            return
        }
        isCapturing = isOn
        if isOn {
            finishRestoring?()
            for window in captureWindows {
                window.ignoresMouseEvents = false
                window.orderFrontRegardless()
            }
            makeKey(captureWindows, at: location)
            hideAttempts = 0
            NSCursor.hide()
        } else {
            restorePointer()
        }
    }

    /// 本物のポインターを隠す。ウインドウがキー入力の相手になっていない間は指示が無視されるので、繰り返す。
    private func hidePointer(at location: CGPoint) {
        // 隠せていない間も矢印が見えないよう、形も透明にしておく
        Self.clearCursor.set()
        defer { hideAttempts += 1 }
        // 初めの 0.25 秒は毎回、そのあとは 0.1 秒ごと
        guard hideAttempts < 30 || hideAttempts % 12 == 0 else { return }
        if !NSApp.isActive { makeKey(captureWindows, at: location) }
        // 指示の回数は数えられているので、取り消してから出し直す
        NSCursor.unhide()
        NSCursor.hide()
    }

    /// 本物のポインターを表示に戻してから、ウインドウを消す。
    ///
    /// 戻す指示も、キー入力の相手でないと無視されてポインターが消えたままになる。そこで約 0.1 秒のあいだ繰り返す。
    private func restorePointer() {
        let windows = captureWindows
        windows.forEach { $0.ignoresMouseEvents = true }
        NSCursor.unhide()
        NSCursor.arrow.set()
        var remaining = 12
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if !NSApp.isActive { self.makeKey(windows, at: NSEvent.mouseLocation) }
                NSCursor.hide()
                NSCursor.unhide()
                NSCursor.arrow.set()
                remaining -= 1
                if remaining == 0 { self.finishRestoring?() }
            }
        }
        finishRestoring = { [weak self] in
            timer.invalidate()
            // 消すと、キー入力の相手が元のアプリに戻る
            windows.forEach { $0.orderOut(nil) }
            self?.finishRestoring = nil
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    private func makeKey(_ windows: [CaptureWindow], at location: CGPoint) {
        (windows.first { $0.frame.contains(location) } ?? windows.first)?.makeKey()
    }

    /// 次に描く線から太さを変える。設定ファイルには書かず、アプリを終了するまで維持する。
    func changeWidth(by delta: Double) {
        // 描いている線の太さは変わらないので、矢印の大きさとずれないよう、描き終えるまで受け付けない
        guard !pen.isDrawing else { return }
        config.line.changeWidth(by: delta)
    }

    /// 直近に描いた線を消す。
    func undo() {
        guard isActive, pen.undo() else { return }
        windows.forEach { $0.ink.show(pen.strokes) }
    }

    private func showWindows() {
        closeWindows()
        windows = NSScreen.screens.map { InkWindow(frame: $0.frame) }
        captureWindows = NSScreen.screens.map { CaptureWindow(frame: $0.frame) }
        for window in windows {
            window.ink.show(pen.strokes)
            window.orderFrontRegardless()
        }
    }

    private func closeWindows() {
        setCapturing(false)
        captureWindows = []
        windows.forEach { $0.orderOut(nil) }
        windows = []
    }
}

/// 画面全体を覆う透明なウインドウ
class OverlayWindow: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // 画面共有に写る（既定値だが、このアプリの要なので明示する）
        sharingType = .readOnly
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        setFrame(frame, display: false)
    }

    override var canBecomeMain: Bool { false }
    /// メニューバーに重なる位置でも、ずらさずに置く。
    override func constrainFrameRect(_ frameRect: NSRect, to _: NSScreen?) -> NSRect { frameRect }
}

final class InkWindow: OverlayWindow {
    let ink: InkView
    let arrow: ArrowView

    override init(frame: NSRect) {
        let bounds = NSRect(origin: .zero, size: frame.size)
        ink = InkView(frame: bounds, origin: frame.origin)
        arrow = ArrowView(frame: bounds, origin: frame.origin)
        super.init(frame: frame)
        ignoresMouseEvents = true
        let content = NSView(frame: bounds)
        content.addSubview(ink)
        content.addSubview(arrow)
        contentView = content
    }

    override var canBecomeKey: Bool { false }
}

/// 線を 1 本ずつレイヤーにして表示する。
final class InkView: NSView {
    private let strokesLayer = CALayer()
    private var layers: [CAShapeLayer] = []
    /// 最後の線の形
    private var lastPath = StrokePath()

    /// origin は、このビューの左下の、全画面で共通の座標
    init(frame: NSRect, origin: CGPoint) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        strokesLayer.anchorPoint = .zero
        strokesLayer.position = CGPoint(x: -origin.x, y: -origin.y)
        layer?.addSublayer(strokesLayer)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError() }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        layers.forEach { $0.contentsScale = scale }
    }

    private var scale: CGFloat { window?.backingScaleFactor ?? 2 }

    /// 前に渡したものから変わるのは最後の 1 本だけなので、そこだけを描き直す。
    func show(_ strokes: [Stroke]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        while layers.count > strokes.count {
            layers.removeLast().removeFromSuperlayer()
            lastPath = StrokePath()
        }
        for (index, stroke) in strokes.enumerated().dropFirst(max(0, layers.count - 1)) {
            if index == layers.count {
                let layer = CAShapeLayer()
                layer.fillColor = nil
                layer.lineCap = .round
                layer.lineJoin = .round
                layer.contentsScale = scale
                layer.strokeColor = stroke.style.color.cgColor
                layer.lineWidth = stroke.style.width
                strokesLayer.addSublayer(layer)
                layers.append(layer)
                lastPath = StrokePath()
            }
            guard lastPath.pointCount != stroke.points.count else { continue }
            layers[index].path = lastPath.extend(to: stroke.points)
        }
    }
}

extension Modifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.command) { insert(.command) }
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.control) { insert(.control) }
    }
}
