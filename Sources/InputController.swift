import AppKit
import Carbon
import InputMethodKit

@objc(QingyuInputController)
final class QingyuInputController: IMKInputController {
    private let rime = RimeCoordinator.shared
    private let reranker = PersonalReranker.shared
    private let pageSize = 9
    private let emptyRange = NSRange(location: NSNotFound, length: 0)
    private var session: UInt64 = 0

    private var rawInput = ""
    private var preedit = ""
    private var allCandidates: [RankedCandidate] = []
    private var pageCandidates: [RankedCandidate] = []
    private var confirmedPrefix = ""
    private var page = 0
    private var selectedInPage = 0
    private var contextTail = ""
    private var pinyinContext = ""

    private var lastModifiers: NSEvent.ModifierFlags = []
    private var shiftDownAt: TimeInterval?
    private var shiftCanToggle = false

    private var isComposing: Bool { !rawInput.isEmpty }

    override init!(server: IMKServer!, delegate: Any!, client inputClient: Any!) {
        super.init(server: server, delegate: delegate, client: inputClient)
        session = rime.createSession()
        QingyuLog.debug("controller init session=\(session)")
    }

    deinit {
        rime.destroySession(session)
        QingyuLog.debug("controller deinit")
    }

    override func recognizedEvents(_ sender: Any!) -> Int {
        return Int(NSEvent.EventTypeMask(arrayLiteral: .keyDown, .flagsChanged).rawValue)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        QingyuLog.debug("activate server bundle=\((client() as? IMKTextInput)?.bundleIdentifier() ?? "unknown") sender=\(String(describing: sender)) english=\(InputModeStore.isEnglish)")
        if session == 0 || !rime.available { session = rime.createSession() }
        rime.clear(session)
        resetCompositionState()
        contextTail = ""
    }

    override func deactivateServer(_ sender: Any!) {
        QingyuLog.debug("deactivate server bundle=\((client() as? IMKTextInput)?.bundleIdentifier() ?? "unknown") composing=\(isComposing)")
        if isComposing { commitInlineSelection() }
        CandidatePanel.shared.hide()
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        QingyuLog.debug("host requested commitComposition")
        if isComposing { commitInlineSelection() }
    }

    // MARK: - Event entry

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event else { return false }
        QingyuLog.debug("handle bundle=\((sender as? IMKTextInput)?.bundleIdentifier() ?? "unknown") type=\(event.type.rawValue) keyCode=\(event.keyCode) chars=\(event.characters ?? "nil") ignoring=\(event.charactersIgnoringModifiers ?? "nil") mods=\(event.modifierFlags.rawValue) english=\(InputModeStore.isEnglish) session=\(session) rime=\(rime.available)")
        guard rime.available, session != 0 else { return false }

        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        switch event.type {
        case .flagsChanged:
            return handleFlagsChanged(event, modifiers: mods)
        case .keyDown:
            bindCandidatePanel()
            return handleKeyDown(event, modifiers: mods)
        default:
            return false
        }
    }

    private func handleFlagsChanged(_ event: NSEvent, modifiers: NSEvent.ModifierFlags) -> Bool {
        // Caps Lock belongs to macOS / TIS. The input method declares
        // TICapsLockLanguageSwitchCapable so the system can switch between
        // input sources (or act as a normal case key when that option is off).
        // Never turn Caps Lock into a private English mode.
        if modifiers.contains(.capsLock) {
            lastModifiers = modifiers
            shiftDownAt = nil
            shiftCanToggle = false
            return true
        }

        let shiftNow = modifiers.contains(.shift)
        let shiftBefore = lastModifiers.contains(.shift)
        let otherModifiers = modifiers.intersection([.command, .control, .option])

        if shiftNow && !shiftBefore {
            shiftDownAt = event.timestamp
            shiftCanToggle = otherModifiers.isEmpty
        } else if shiftNow && !otherModifiers.isEmpty {
            shiftCanToggle = false
        }

        if !shiftNow && shiftBefore {
            let elapsed = shiftDownAt.map { event.timestamp - $0 } ?? .infinity
            let shouldToggle = shiftCanToggle && otherModifiers.isEmpty && elapsed < 0.42
            shiftDownAt = nil
            shiftCanToggle = false
            if shouldToggle {
                QingyuLog.debug("shift tap toggle from english=\(InputModeStore.isEnglish)")
                setEnglishMode(!InputModeStore.isEnglish)
            }
        }
        lastModifiers = modifiers
        return true
    }

    private func handleKeyDown(_ event: NSEvent, modifiers: NSEvent.ModifierFlags) -> Bool {
        // Shortcuts belong to the foreground application.
        if !modifiers.intersection([.command, .control, .option]).isEmpty {
            shiftCanToggle = false
            return false
        }

        // English mode is deliberately hands-off: macOS handles case exactly as typed.
        if InputModeStore.isEnglish || modifiers.contains(.capsLock) {
            if modifiers.contains(.shift) { shiftCanToggle = false }
            return false
        }

        let ignoring = event.charactersIgnoringModifiers ?? ""
        let lower = ignoring.lowercased()

        // Shift + letter always produces a literal capital, even mid-composition.
        // This makes DNA, iPhone, API, SQL and similar words quick to type.
        if modifiers.contains(.shift) {
            shiftCanToggle = false
            if lower.count == 1, let scalar = lower.unicodeScalars.first, scalar.isASCII, scalar.value >= 97, scalar.value <= 122 {
                if isComposing { commitInlineSelection() }
                insertIntoClient(lower.uppercased())
                return true
            }
            if isComposing { commitInlineSelection() }
            return false
        }

        guard lower.count == 1, let character = lower.first, character.isASCII else {
            if isComposing { commitInlineSelection() }
            return false
        }

        if isComposing {
            // Candidate selection and paging are handled here; all other keys go to Rime.
            if let digit = Int(lower), (1...9).contains(digit) {
                let visible = min(pageCandidates.count, max(1, CandidatePanel.shared.visibleCandidateCount))
                if digit <= visible { selectCandidate(at: digit - 1) }
                return true
            }
            if lower == "0" {
                // 0 is not a candidate slot. Confirm the current inline choice,
                // then emit a literal Arabic zero instead of feeding it to Rime.
                commitInlineSelection()
                insertIntoClient("0")
                return true
            }
            switch event.keyCode {
            case UInt16(kVK_Space):
                let visible = max(1, min(pageCandidates.count, CandidatePanel.shared.visibleCandidateCount))
                selectCandidate(at: min(selectedInPage, visible - 1))
                return true
            case UInt16(kVK_Delete):
                processRimeKey(0xff08)
                return true
            case UInt16(kVK_Escape):
                rime.clear(session)
                resetCompositionState()
                clearMarkedText()
                CandidatePanel.shared.hide()
                return true
            case UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter):
                if confirmedPrefix.isEmpty {
                    let literal = rawInput
                    rime.clear(session)
                    resetCompositionState()
                    insertIntoClient(literal)
                } else {
                    commitInlineSelection()
                }
                return true
            case UInt16(kVK_UpArrow), UInt16(kVK_PageUp):
                turnPage(-1)
                return true
            case UInt16(kVK_DownArrow), UInt16(kVK_PageDown):
                turnPage(1)
                return true
            case UInt16(kVK_Tab):
                moveHighlight(1)
                return true
            case UInt16(kVK_RightArrow):
                moveHighlight(1)
                return true
            case UInt16(kVK_LeftArrow):
                moveHighlight(-1)
                return true
            default:
                break
            }
            if lower == "-" { turnPage(-1); return true }
            if lower == "=" { turnPage(1); return true }
        }

        if lower.count == 1, let scalar = lower.unicodeScalars.first {
            let value = scalar.value
            let isLetter = value >= 97 && value <= 122
            let isPinyinPunctuation = ",./;'[]\\`-".unicodeScalars.contains(scalar)
            // Plain digits are deliberately left to the host application.
            // Rime's optional numeric-ID feature used to swallow 0-9 here.
            if isLetter || isPinyinPunctuation {
                if !isComposing { pinyinContext = captureContextBefore() }
                processRimeKey(Int(value))
                return true
            }
        }
        return false
    }

    // MARK: - Rime pipeline

    private func processRimeKey(_ keysym: Int) {
        _ = rime.processKey(session, keysym: keysym, mask: 0)
        if let committed = rime.takeCommit(session) {
            acceptRimeCommit(committed, learned: nil)
        }
        refreshFromRime()
    }

    private func acceptRimeCommit(_ text: String, learned: (raw: String, context: String, chosen: String)?) {
        if let learned {
            reranker.record(raw: learned.raw, chosen: learned.chosen, context: learned.context)
        }
        insertIntoClient(text)
        contextTail = String((contextTail + text).suffix(48))
    }

    private func refreshFromRime() {
        guard let snapshot = rime.snapshot(session) else {
            resetCompositionState()
            clearMarkedText()
            CandidatePanel.shared.hide()
            return
        }
        let inputChanged = snapshot.rawInput != rawInput
        rawInput = snapshot.rawInput
        preedit = snapshot.preedit
        if inputChanged {
            page = 0
            selectedInPage = 0
        }
        let ranked = reranker.rank(snapshot.candidates, raw: snapshot.rawInput, context: pinyinContext)
        if !ranked.isEmpty {
            allCandidates = ranked
        } else if !snapshot.preview.isEmpty {
            allCandidates = [RankedCandidate(text: snapshot.preview, comment: "", originalIndex: 0, score: 0)]
        } else {
            allCandidates = []
        }
        // After a partial choice Rime keeps the confirmed prefix inside its
        // composition and presents candidates for the remaining syllables.
        if let baseFirst = snapshot.candidates.first, !snapshot.preview.isEmpty,
           snapshot.preview.hasSuffix(baseFirst.text) {
            confirmedPrefix = String(snapshot.preview.dropLast(baseFirst.text.count))
        } else {
            confirmedPrefix = ""
        }
        clampPageState()
        renderCurrentPage()
    }

    private func selectCandidate(at indexInPage: Int) {
        guard indexInPage >= 0, indexInPage < pageCandidates.count else { return }
        let candidate = pageCandidates[indexInPage]
        let oldRaw = rawInput
        QingyuLog.debug("user picked [\(indexInPage + 1)] \(candidate.text) base=\(candidate.originalIndex) for \(oldRaw)")
        let result = rime.select(session, originalIndex: candidate.originalIndex)
        guard result.accepted else {
            // Extremely defensive fallback: never trap the user in a composition.
            let wholeText = confirmedPrefix + candidate.text
            reranker.record(raw: oldRaw, chosen: wholeText, context: pinyinContext)
            rime.clear(session)
            resetCompositionState()
            insertIntoClient(wholeText)
            contextTail = String((contextTail + wholeText).suffix(48))
            CandidatePanel.shared.hide()
            return
        }
        if let committed = result.commit {
            reranker.record(raw: oldRaw, chosen: committed, context: pinyinContext)
            acceptRimeCommit(committed, learned: nil)
        } else {
            // A partial choice was accepted; Rime will commit the accumulated
            // sentence when the remaining syllables are chosen.
            page = 0
            selectedInPage = 0
        }
        refreshFromRime()
    }

    /// Commits what the inline preview currently represents: the highlighted
    /// candidate when candidates exist, otherwise Rime's sentence preview.
    private func commitInlineSelection() {
        guard isComposing else { return }
        let tail = pageCandidates.indices.contains(selectedInPage)
            ? pageCandidates[selectedInPage].text
            : allCandidates.first?.text ?? rawInput
        let text = confirmedPrefix + tail
        let raw = rawInput
        let ctx = pinyinContext
        reranker.record(raw: raw, chosen: text, context: ctx)
        rime.clear(session)
        resetCompositionState()
        insertIntoClient(text)
        contextTail = String((contextTail + text).suffix(48))
        CandidatePanel.shared.hide()
    }

    // MARK: - Rendering

    private var pageCount: Int { max(1, Int(ceil(Double(allCandidates.count) / Double(pageSize)))) }

    private func clampPageState() {
        page = max(0, min(page, pageCount - 1))
        let start = page * pageSize
        pageCandidates = Array(allCandidates.dropFirst(start).prefix(pageSize))
        if selectedInPage >= pageCandidates.count { selectedInPage = 0 }
    }

    private func renderCurrentPage() {
        clampPageState()
        guard let client = client() as? IMKTextInput else { return }
        let tail = pageCandidates.indices.contains(selectedInPage)
            ? pageCandidates[selectedInPage].text
            : pageCandidates.first?.text ?? rawInput
        let display = confirmedPrefix + tail
        setMarkedText(display, client: client)
        bindCandidatePanel()
        guard !pageCandidates.isEmpty else {
            CandidatePanel.shared.hide()
            return
        }
        var lineRect = NSRect.zero
        client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
        if lineRect.width == 0 && lineRect.height == 0 {
            // Some embedded clients do not report a caret rectangle. The panel
            // remains usable near the current text insertion point fallback.
            lineRect = NSRect(x: 120, y: 200, width: 1, height: 18)
        }
        QingyuLog.debug("panel anchor=\(lineRect) selected=\(selectedInPage) page=\(page + 1)/\(pageCount)")
        let model = CandidatePanelModel(preedit: preedit.isEmpty ? rawInput : preedit,
                                        candidates: pageCandidates.map { $0.text },
                                        page: page, pageCount: pageCount, selected: selectedInPage)
        CandidatePanel.shared.show(model: model, anchorRect: lineRect)
    }

    private func bindCandidatePanel() {
        let panel = CandidatePanel.shared
        panel.onPick = { [weak self] index in self?.selectCandidate(at: index) }
        panel.onHover = { [weak self] index in self?.highlightCandidate(at: index) }
    }

    private func highlightCandidate(at index: Int) {
        guard pageCandidates.indices.contains(index), index != selectedInPage else { return }
        selectedInPage = index
        if let client = client() as? IMKTextInput { setMarkedText(confirmedPrefix + pageCandidates[index].text, client: client) }
        let model = CandidatePanelModel(preedit: preedit.isEmpty ? rawInput : preedit,
                                        candidates: pageCandidates.map { $0.text },
                                        page: page, pageCount: pageCount, selected: selectedInPage)
        CandidatePanel.shared.show(model: model, anchorRect: currentLineRect())
    }

    private func moveHighlight(_ delta: Int) {
        guard !pageCandidates.isEmpty else { return }
        let count = max(1, min(pageCandidates.count, CandidatePanel.shared.visibleCandidateCount))
        selectedInPage = (selectedInPage + delta + count) % count
        let model = CandidatePanelModel(preedit: preedit.isEmpty ? rawInput : preedit,
                                        candidates: pageCandidates.map { $0.text },
                                        page: page, pageCount: pageCount, selected: selectedInPage)
        if let client = client() as? IMKTextInput { setMarkedText(confirmedPrefix + pageCandidates[selectedInPage].text, client: client) }
        CandidatePanel.shared.show(model: model, anchorRect: currentLineRect())
    }

    private func turnPage(_ delta: Int) {
        guard pageCount > 1 else { return }
        page = (page + delta + pageCount) % pageCount
        selectedInPage = 0
        renderCurrentPage()
    }

    private func currentLineRect() -> NSRect {
        guard let client = client() as? IMKTextInput else { return NSRect(x: 120, y: 200, width: 1, height: 18) }
        var rect = NSRect.zero
        client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        return rect.width == 0 && rect.height == 0 ? NSRect(x: 120, y: 200, width: 1, height: 18) : rect
    }

    private func setMarkedText(_ text: String, client: IMKTextInput) {
        let attributed = NSAttributedString(string: text)
        client.setMarkedText(attributed, selectionRange: NSRange(location: attributed.length, length: 0), replacementRange: emptyRange)
    }

    private func clearMarkedText() {
        guard let client = client() as? IMKTextInput else { return }
        let empty = NSAttributedString(string: "")
        client.setMarkedText(empty, selectionRange: NSRange(location: 0, length: 0), replacementRange: emptyRange)
    }

    private func insertIntoClient(_ text: String) {
        guard !text.isEmpty, let client = client() as? IMKTextInput else { return }
        client.insertText(text, replacementRange: emptyRange)
    }

    // MARK: - State helpers

    private func resetCompositionState() {
        rawInput = ""
        preedit = ""
        allCandidates = []
        pageCandidates = []
        confirmedPrefix = ""
        page = 0
        selectedInPage = 0
        pinyinContext = ""
    }

    private func captureContextBefore() -> String {
        guard let client = client() as? IMKTextInput else { return contextTail }
        let selected = client.selectedRange()
        guard selected.location != NSNotFound, selected.location > 0 else { return contextTail }
        let length = min(36, selected.location)
        let range = NSRange(location: selected.location - length, length: length)
        if let attributed = client.attributedSubstring(from: range) {
            return String(attributed.string.suffix(36))
        }
        return contextTail
    }

    private func setEnglishMode(_ english: Bool) {
        if isComposing { commitInlineSelection() }
        InputModeStore.isEnglish = english
        CandidatePanel.shared.hide()
        shiftCanToggle = false
        QingyuLog.debug("mode -> \(english ? "English" : "Chinese")")
    }
}

