import AppKit
import MilixCore

final class BadgeOverlayView: NSView {
    let label = NSTextField(labelWithString: "")
    private var placement: [NSLayoutConstraint] = []
    private var position: Quadrant?

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor),
            label.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor)
        ])
        isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func display(_ badge: BadgeRendererModel) {
        label.stringValue = badge.text
        isHidden = badge.text.isEmpty
        label.textColor = badge.color.map { NSColor(srgbRed: $0.r, green: $0.g, blue: $0.b, alpha: $0.a) } ?? .secondaryLabelColor
        label.font = badge.fontFamily.flatMap { NSFont(name: $0, size: badge.fontSize) }
            ?? .monospacedSystemFont(ofSize: badge.fontSize, weight: .regular)
        guard position != badge.position else { return }
        position = badge.position
        let west = badge.position == .northwest || badge.position == .southwest
        let north = badge.position == .northwest || badge.position == .northeast
        NSLayoutConstraint.deactivate(placement)
        placement = [
            west ? label.leadingAnchor.constraint(equalTo: leadingAnchor) : label.trailingAnchor.constraint(equalTo: trailingAnchor),
            north ? label.topAnchor.constraint(equalTo: topAnchor) : label.bottomAnchor.constraint(equalTo: bottomAnchor)
        ]
        NSLayoutConstraint.activate(placement)
    }
}
