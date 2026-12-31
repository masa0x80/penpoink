import AppKit
import SwiftUI

/// 設定の間違いなどを知らせる小さな表示。
final class HUD {
    private var panel: NSPanel?
    private var dismissal: Task<Void, Never>?

    func showError(_ message: String) {
        dismissal?.cancel()
        panel?.orderOut(nil)

        let view = NSHostingView(rootView: HUDView(message: message))
        let size = view.fittingSize
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = view
        if let frame = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 80))
        }
        panel.orderFrontRegardless()
        self.panel = panel

        dismissal = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }
}

private struct HUDView: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .lineLimit(2)
            .foregroundStyle(.red)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .frame(maxWidth: 520)
            .fixedSize()
            .background(.regularMaterial, in: Capsule())
    }
}
