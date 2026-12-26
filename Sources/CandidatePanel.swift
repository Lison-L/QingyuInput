import AppKit

struct CandidatePanelModel: Equatable {
    var preedit: String = ""
    var candidates: [String] = []
    var page: Int = 0
    var pageCount: Int = 1
    var selected: Int = 0
}

private struct CandidateItemLayout {
    let index: Int
    let rect: NSRect
    let numberRect: NSRect
    let textRect: NSRect
}

private final class CandidateContentView: NSView {
    var model = CandidatePanelModel() { didSet { needsDisplay = true } }
    var onPick: ((Int) -> Void)?
    var onHover: ((Int) -> Void)?

    private let height: CGFloat = 44
    private let horizontalPadding: CGFloat = 12
    private let preeditFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
    private let candidateFont = NSFont.systemFont(ofSize: 16, weight: .medium)
    private let chosenFont = NSFont.systemFont(ofSize: 16, weight: .semibold)
    private let numberFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    private let footerFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    private var trackingArea: NSTrackingArea?
    private var hoveredItem: Int?

    override var isFlipped: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    private func textWidth(_ text: String, font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private func pageLabel() -> String {
        guard model.pageCount > 1 else { return "" }
        return "\(model.page + 1)/\(model.pageCount)"
    }

    private func footerWidth() -> CGFloat {
        let label = pageLabel()
        return label.isEmpty ? 0 : textWidth("‹  ", font: footerFont) + textWidth(label, font: footerFont) + textWidth("  ›", font: footerFont) + 8
    }

    private func layouts(maxWidth: CGFloat) -> [CandidateItemLayout] {
        let preedit = model.preedit.isEmpty ? "…" : model.preedit
        let preeditWidth = min(220, textWidth(preedit, font: preeditFont))
        var x = horizontalPadding + preeditWidth + 13
        let footer = footerWidth()
        let availableMax = maxWidth - horizontalPadding - footer
        var result: [CandidateItemLayout] = []

        for (index, candidate) in model.candidates.enumerated() {
            let number = "\(index + 1)"
            let nWidth = textWidth(number, font: numberFont)
            let natural = textWidth(candidate, font: candidateFont)
            let tWidth = min(300, max(18, natural))
            let itemWidth = 9 + nWidth + 5 + tWidth + 10
            if !result.isEmpty && x + itemWidth > availableMax { break }
            let rect = NSRect(x: x, y: 5, width: itemWidth, height: height - 10)
            let numberRect = NSRect(x: rect.minX + 9, y: rect.minY, width: nWidth, height: rect.height)
            let textRect = NSRect(x: numberRect.maxX + 5, y: rect.minY, width: tWidth, height: rect.height)
            result.append(CandidateItemLayout(index: index, rect: rect, numberRect: numberRect, textRect: textRect))
            x += itemWidth + 2
        }
        return result
    }

    func fittingSize(maxWidth: CGFloat = 940) -> NSSize {
        let preedit = model.preedit.isEmpty ? "…" : model.preedit
        let preeditWidth = min(220, textWidth(preedit, font: preeditFont))
        let items = layouts(maxWidth: maxWidth)
        let candidatesWidth = items.last.map { $0.rect.maxX } ?? (horizontalPadding + preeditWidth + 13)
        let footer = footerWidth()
        let width = ceil(max(118, max(candidatesWidth, horizontalPadding + preeditWidth + 13) + footer + horizontalPadding))
        return NSSize(width: min(maxWidth, width), height: height)
    }

    var visibleCandidateCount: Int {
        layouts(maxWidth: bounds.width).count
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let bounds = self.bounds

        let shape = CGPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 13, cornerHeight: 13, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -2), blur: 10, color: NSColor.black.withAlphaComponent(0.24).cgColor)
        NSColor.windowBackgroundColor.withAlphaComponent(0.985).setFill()
        context.addPath(shape)
        context.fillPath()
        context.restoreGState()

        NSColor.separatorColor.withAlphaComponent(0.7).setStroke()
        context.addPath(shape)
        context.setLineWidth(1)
        context.strokePath()

        let preedit = model.preedit.isEmpty ? "…" : model.preedit
        let preeditWidth = min(220, textWidth(preedit, font: preeditFont))
        let preeditRect = NSRect(x: horizontalPadding, y: 0, width: preeditWidth, height: height)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        (preedit as NSString).draw(in: preeditRect, withAttributes: [
            .font: preeditFont,
            .foregroundColor: NSColor.controlAccentColor,
            .paragraphStyle: paragraph
        ])

        let dividerX = horizontalPadding + preeditWidth + 6.5
        NSColor.separatorColor.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: NSRect(x: dividerX, y: 12, width: 1, height: height - 24), xRadius: 0.5, yRadius: 0.5).fill()

        let items = layouts(maxWidth: bounds.width)
        let paragraphTail = NSMutableParagraphStyle()
        paragraphTail.lineBreakMode = .byTruncatingTail
        for item in items {
            let candidate = model.candidates[item.index]
            let selected = item.index == model.selected
            if selected {
                let fill = NSColor.controlAccentColor.withAlphaComponent(0.17)
                fill.setFill()
                NSBezierPath(roundedRect: item.rect, xRadius: 8, yRadius: 8).fill()
            }
            let numberColor: NSColor = selected ? NSColor.controlAccentColor : NSColor.tertiaryLabelColor
            let numberSize = (("\(item.index + 1)" as NSString).size(withAttributes: [.font: numberFont]))
            let nRect = NSRect(x: item.numberRect.minX, y: item.numberRect.minY + (item.numberRect.height - numberSize.height) / 2, width: item.numberRect.width, height: numberSize.height)
            ("\(item.index + 1)" as NSString).draw(in: nRect, withAttributes: [.font: numberFont, .foregroundColor: numberColor])

            let wordSize = (candidate as NSString).size(withAttributes: [.font: selected ? chosenFont : candidateFont])
            let wordRect = NSRect(x: item.textRect.minX, y: item.textRect.minY + (item.textRect.height - wordSize.height) / 2, width: item.textRect.width, height: wordSize.height)
            (candidate as NSString).draw(in: wordRect, withAttributes: [
                .font: selected ? chosenFont : candidateFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraphTail
            ])
        }

        let footer = pageLabel()
        if !footer.isEmpty {
            let label = "‹  \(footer)  ›"
            let size = (label as NSString).size(withAttributes: [.font: footerFont])
            let rect = NSRect(x: bounds.width - horizontalPadding - size.width, y: (height - size.height) / 2 - 0.5, width: size.width, height: size.height)
            (label as NSString).draw(in: rect, withAttributes: [.font: footerFont, .foregroundColor: NSColor.secondaryLabelColor])
        }
    }

    private func item(at point: NSPoint) -> Int? {
        layouts(maxWidth: bounds.width).first { $0.rect.contains(point) }?.index
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let hit = item(at: point)
        guard hit != hoveredItem else { return }
        hoveredItem = hit
        if let hit, hit != model.selected { onHover?(hit) }
    }

    override func mouseExited(with event: NSEvent) {
        hoveredItem = nil
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let hit = item(at: point) { onPick?(hit) }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class CandidatePanel: NSPanel {
    static let shared = CandidatePanel()

    private let candidateView = CandidateContentView(frame: NSRect(x: 0, y: 0, width: 300, height: 44))
    private(set) var visibleCandidateCount: Int = 0

    private init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 300, height: 44),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        isMovableByWindowBackground = false
        contentView = candidateView
        candidateView.autoresizingMask = [.width, .height]
        candidateView.onPick = { [weak self] index in self?.onPick?(index) }
        candidateView.onHover = { [weak self] index in self?.onHover?(index) }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    var onPick: ((Int) -> Void)?
    var onHover: ((Int) -> Void)?

    func show(model: CandidatePanelModel, anchorRect: NSRect) {
        guard !model.candidates.isEmpty else { hide(); return }
        candidateView.model = model
        let maxWidth: CGFloat = min(940, max(360, (NSScreen.main?.visibleFrame.width ?? 1200) - 24))
        let size = candidateView.fittingSize(maxWidth: maxWidth)
        candidateView.frame = NSRect(origin: .zero, size: size)
        setFrame(NSRect(origin: frame.origin, size: size), display: true)
        visibleCandidateCount = candidateView.visibleCandidateCount
        place(anchoredAt: anchorRect, size: size)
        orderFrontRegardless()
    }

    func hide() {
        visibleCandidateCount = 0
        orderOut(nil)
        onPick = nil
        onHover = nil
    }

    private func place(anchoredAt anchor: NSRect, size: NSSize) {
        let screens = NSScreen.screens
        let probe = NSPoint(x: max(anchor.minX, 1), y: max(anchor.minY, 1))
        let screen = screens.first(where: { NSMouseInRect(probe, $0.frame, false) }) ?? NSScreen.main ?? screens.first
        guard let visible = screen?.visibleFrame else {
            setFrameTopLeftPoint(NSPoint(x: max(8, anchor.minX), y: max(size.height + 8, anchor.minY - 6)))
            return
        }
        let padding: CGFloat = 8
        var left = anchor.minX
        left = min(left, visible.maxX - size.width - padding)
        left = max(left, visible.minX + padding)

        var top = anchor.minY - 6
        if top - size.height < visible.minY + padding {
            top = anchor.maxY + size.height + 8
        }
        top = min(top, visible.maxY - padding)
        top = max(top, visible.minY + size.height + padding)
        setFrameTopLeftPoint(NSPoint(x: left, y: top))
    }
}

