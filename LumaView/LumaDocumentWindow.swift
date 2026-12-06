import AppKit
import Combine

/// Page keys belong to this document, not to a SwiftUI scene or a global
/// event monitor. Monterey does not reliably register shortcuts on the HUD.
class LumaDocumentWindow: NSWindow {
    weak var browser: ImageBrowserStore?
    var trashNoticeDefaults: UserDefaults = .standard

    override func sendEvent(_ event: NSEvent) {
        if handleTrashShortcut(event) { return }
        if handlePDFNavigation(event) { return }
        super.sendEvent(event)
    }

    @discardableResult
    func handleTrashShortcut(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, event.keyCode == 51,
              isKeyWindow, event.windowNumber == windowNumber,
              attachedSheet == nil, NSApp?.modalWindow == nil,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              !(firstResponder is NSTextView), !(firstResponder is NSControl),
              browser?.canMoveToTrash == true else { return false }
        // Holding Delete must never remove the next image by key repeat.
        if !event.isARepeat {
            let raw = UserDefaults.standard.string(forKey: "luma.language") ?? "automatic"
            moveSelectedFileToTrash(L10n(language: AppLanguage(rawValue: raw) ?? .automatic))
        }
        return true
    }

    func moveSelectedFileToTrash(_ l: L10n) {
        guard attachedSheet == nil, let selection = browser?.trashSelection else { return }
        if trashNoticeDefaults.bool(forKey: "luma.trashNoticeAccepted") {
            trashFile(selection, localization: l)
            return
        }
        let alert = NSAlert()
        alert.messageText = l.text("trash.confirmTitle")
        alert.informativeText = l.text("trash.confirmMessage", selection.url.lastPathComponent)
        alert.addButton(withTitle: l.text("menu.moveToTrash"))
        alert.addButton(withTitle: l.text("button.cancel"))
        presentTrashAlert(alert) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            self?.trashFile(selection, localization: l)
        }
    }

    func presentTrashAlert(_ alert: NSAlert, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        alert.beginSheetModal(for: self, completionHandler: completion)
    }

    private func trashFile(_ selection: TrashSelection, localization l: L10n) {
        // A sheet can outlive its original selection or document window.
        guard browser?.trashSelection == selection else { return }
        Task { [weak self, weak browser] in
            guard let browser else { return }
            do {
                if try await browser.moveSelectedFileToTrash(selection) != nil {
                    self?.trashNoticeDefaults.set(true, forKey: "luma.trashNoticeAccepted")
                }
            } catch {
                guard let self, browser.trashSelection == selection else { return }
                let changed = error is TrashSelectionChanged
                if changed { browser.requestOpen(selection.url) }
                let alert = NSAlert()
                alert.messageText = l.text("trash.failed")
                alert.informativeText = changed ? l.text("trash.selectionChanged") : error.localizedDescription
                alert.addButton(withTitle: l.text("button.ok"))
                self.presentTrashAlert(alert) { _ in }
            }
        }
    }

    func showPDFPagePicker(_ l: L10n) {
        guard attachedSheet == nil, NSApp?.modalWindow == nil,
              let browser, browser.hasMultiplePDFPages else { return }
        let generation = browser.selectionGeneration
        let count = browser.pdfPageCount
        let alert = NSAlert()
        alert.messageText = l.text("pdf.goToPageTitle")
        alert.informativeText = l.text("pdf.enterPage", count)

        let pageField = NSTextField(frame: NSRect(x: 0, y: 0, width: 210, height: 24))
        pageField.placeholderString = String(browser.pdfPageIndex + 1)
        pageField.setAccessibilityLabel(l.text("pdf.pageNumber"))
        pageField.setAccessibilityIdentifier("pdf.goToPage.number")
        alert.accessoryView = pageField

        let go = alert.addButton(withTitle: l.text("pdf.go"))
        go.isEnabled = false
        alert.addButton(withTitle: l.text("button.cancel")).keyEquivalent = "\u{1b}"
        alert.layout()
        alert.window.initialFirstResponder = pageField

        let enteredPageIndex = { () -> Int? in
            let text = pageField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                .precomposedStringWithCompatibilityMapping
            guard let page = Int(text), (1...count).contains(page) else { return nil }
            return page - 1
        }
        let textChanges = NotificationCenter.default.publisher(for: NSControl.textDidChangeNotification, object: pageField)
            .sink { _ in go.isEnabled = enteredPageIndex() != nil }
        alert.beginSheetModal(for: self) { [weak browser] response in
            textChanges.cancel()
            guard response == .alertFirstButtonReturn,
                  let browser, browser.selectionGeneration == generation,
                  let index = enteredPageIndex() else { return }
            browser.selectPDFPage(index)
        }
    }

    @discardableResult
    func handlePDFNavigation(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, isKeyWindow,
              event.windowNumber == windowNumber,
              attachedSheet == nil, NSApp?.modalWindow == nil,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              !(firstResponder is NSTextView), !(firstResponder is NSControl),
              let browser, browser.hasMultiplePDFPages else { return false }

        // Physical arrow/page key codes are independent of the input method.
        // Consume boundary presses as well, so the scroll view cannot pan.
        switch event.keyCode {
        case 126, 116: browser.previousPage() // Up, Page Up (Fn-Up)
        case 125, 121: browser.nextPage()     // Down, Page Down (Fn-Down)
        default: return false
        }
        return true
    }
}
