import SwiftUI
import AppKit

/// Bridges NSVisualEffectView into SwiftUI for proper Apple HIG dark vibrancy.
/// SwiftUI's `.background(.regularMaterial)` works in many cases but
/// NSVisualEffectView gives the polished look used by Apple's own apps and
/// supports specific material/blendingMode pairs that SwiftUI Material doesn't expose.
public struct VisualEffectBackground: NSViewRepresentable {
    public var material: NSVisualEffectView.Material
    public var blendingMode: NSVisualEffectView.BlendingMode
    public var isEmphasized: Bool

    public init(material: NSVisualEffectView.Material = .hudWindow,
                blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
                isEmphasized: Bool = false) {
        self.material = material
        self.blendingMode = blendingMode
        self.isEmphasized = isEmphasized
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.isEmphasized = isEmphasized
        v.state = .active
        return v
    }
    public func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blendingMode
        view.isEmphasized = isEmphasized
    }
}
