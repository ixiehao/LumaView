import AppKit
import Combine
import SwiftUI

/// SwiftUI updates the app's own CommandMenu labels when `luma.language`
/// changes. AppKit owns File, Edit, the system View menu, Window and Help, so
/// their top-level labels must be updated explicitly as well. This keeps the
/// complete menu bar in the language selected inside LumaView rather than
/// leaving a mixed-language macOS menu.
@MainActor
enum MainMenuLocalization {
    private static var pendingUpdate: DispatchWorkItem?
    private static var menuObservers: [NSObjectProtocol] = []
    private static var currentLocalization = L10n(language: .automatic)
    private static var isApplying = false
    private static let leadingSystemMenus: [(index: Int, key: String)] = [
        (1, "system.menu.file"),
        (2, "system.menu.edit"),
        (3, "system.menu.view")
    ]

    private static let trailingSystemMenus: [(titles: Set<String>, key: String)] = [
        (["Window", "窗口", "ウインドウ"], "system.menu.window"),
        (["Help", "帮助", "ヘルプ"], "system.menu.help")
    ]

    // When macOS itself uses a third language, the AppKit-generated titles do
    // not match either LumaView translation.  Selectors are stable across system
    // languages, so use them as the primary identity and keep titles as a legacy
    // fallback for menu items without actions.
    private static let standardItemActionKeys: [String: String] = [
        "orderFrontStandardAboutPanel:": "system.item.about",
        "showSettingsWindow:": "system.item.settings",
        "showPreferencesWindow:": "system.item.settings",
        "toggleTabOverview:": "system.item.showAllTabs",
        "hide:": "system.item.hideApp",
        "hideOtherApplications:": "system.item.hideOthers",
        "unhideAllApplications:": "system.item.showAll",
        "terminate:": "system.item.quit",
        "performClose:": "system.item.close",
        "saveDocument:": "system.item.save",
        "duplicateDocument:": "system.item.duplicate",
        "rename:": "system.item.rename",
        "moveTo:": "system.item.moveTo",
        "exportAsPDF:": "system.item.exportPDF",
        "printDocument:": "system.item.print",
        "undo:": "system.item.undo",
        "redo:": "system.item.redo",
        "cut:": "system.item.cut",
        "copy:": "system.item.copy",
        "paste:": "system.item.paste",
        "pasteAsPlainText:": "system.item.pasteMatch",
        "delete:": "system.item.delete",
        "selectAll:": "system.item.selectAll",
        "startDictation:": "system.item.dictation",
        "orderFrontCharacterPalette:": "system.item.emoji",
        "toggleToolbarShown:": "system.item.showToolbar",
        "runToolbarCustomizationPalette:": "system.item.customizeToolbar",
        "performMiniaturize:": "system.item.minimize",
        "performZoom:": "system.item.zoom",
        "arrangeInFront:": "system.item.bringAllToFront",
        "showHelp:": "system.item.help"
    ]

    private static let trailingMenuActionKeys: [(actions: Set<String>, key: String)] = [
        (["performMiniaturize:", "performZoom:", "arrangeInFront:"], "system.menu.window"),
        (["showHelp:"], "system.menu.help")
    ]

    // System command groups are constructed by AppKit in the macOS language, not
    // by SwiftUI's app-local localization bundle. Translate the visible standard
    // items too so switching languages never leaves a mixed menu hierarchy.
    private static let standardItems: [(titles: Set<String>, key: String)] = [
        (["Settings…", "Preferences…", "设置…", "偏好设置…", "設定…", "環境設定…"], "system.item.settings"),
        (["Show Tab Bar", "显示标签页栏", "タブバーを表示"], "system.item.showTabBar"),
        (["Hide Tab Bar", "隐藏标签页栏", "タブバーを非表示"], "system.item.hideTabBar"),
        (["Show All Tabs", "显示所有标签页", "すべてのタブを表示"], "system.item.showAllTabs"),
        (["About LumaView", "关于 LumaView", "LumaViewについて"], "system.item.about"),
        (["Services", "服务", "サービス"], "system.item.services"),
        (["Hide LumaView", "隐藏 LumaView", "LumaViewを隠す"], "system.item.hideApp"),
        (["Hide Others", "隐藏其他", "ほかを隠す"], "system.item.hideOthers"),
        (["Show All", "显示全部", "すべてを表示"], "system.item.showAll"),
        (["Quit LumaView", "退出 LumaView", "LumaViewを終了"], "system.item.quit"),
        (["Close", "关闭", "閉じる"], "system.item.close"),
        (["Save", "存储", "保存"], "system.item.save"),
        (["Duplicate", "复制", "複製"], "system.item.duplicate"),
        (["Rename…", "重命名…", "名前を変更…"], "system.item.rename"),
        (["Move To…", "移动到…", "移動…"], "system.item.moveTo"),
        (["Export as PDF…", "导出为 PDF…", "PDFとして書き出す…"], "system.item.exportPDF"),
        (["Print…", "打印…", "プリント…"], "system.item.print"),
        (["Undo", "撤销", "取り消す"], "system.item.undo"),
        (["Redo", "重做", "やり直す"], "system.item.redo"),
        (["Cut", "剪切", "カット"], "system.item.cut"),
        (["Copy", "拷贝", "コピー"], "system.item.copy"),
        (["Paste", "粘贴", "ペースト"], "system.item.paste"),
        (["Paste and Match Style", "粘贴并匹配样式", "ペーストしてスタイルを合わせる"], "system.item.pasteMatch"),
        (["Delete", "删除", "削除"], "system.item.delete"),
        (["Select All", "全选", "すべてを選択"], "system.item.selectAll"),
        (["Start Dictation…", "开始听写…", "音声入力を開始…"], "system.item.dictation"),
        (["Emoji & Symbols", "表情与符号", "絵文字と記号"], "system.item.emoji"),
        (["Enter Full Screen", "进入全屏幕", "フルスクリーンにする"], "system.item.enterFullScreen"),
        (["Exit Full Screen", "退出全屏幕", "フルスクリーンを解除"], "system.item.exitFullScreen"),
        (["Show Toolbar", "显示工具栏", "ツールバーを表示"], "system.item.showToolbar"),
        (["Hide Toolbar", "隐藏工具栏", "ツールバーを隠す"], "system.item.hideToolbar"),
        (["Customize Toolbar…", "自定工具栏…", "ツールバーをカスタマイズ…"], "system.item.customizeToolbar"),
        (["Minimize", "最小化", "しまう"], "system.item.minimize"),
        (["Zoom", "缩放", "拡大/縮小"], "system.item.zoom"),
        (["Bring All to Front", "全部置于最前", "すべてを手前に移動"], "system.item.bringAllToFront"),
        (["LumaView Help", "LumaView 帮助", "LumaViewヘルプ"], "system.item.help")
    ]

    static func applyToMainMenu(_ l: L10n) {
        currentLocalization = l
        if menuObservers.isEmpty {
            // SwiftUI may rebuild native menus after an AppStorage change.
            // React to that rebuild rather than polling or replacing its delegate.
            menuObservers = [NSMenu.didAddItemNotification, NSMenu.didChangeItemNotification].map { name in
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { notification in
                    // Notification carries non-Sendable userInfo. Transfer only
                    // the menu identity and item index into the main actor.
                    guard let menu = notification.object as? NSMenu else { return }
                    let menuID = ObjectIdentifier(menu)
                    let itemIndex = notification.userInfo?["NSMenuItemIndex"] as? Int
                    MainActor.assumeIsolated { menuDidChange(menuID: menuID, itemIndex: itemIndex) }
                }
            }
        }
        scheduleUpdate()
    }

    private static func menuDidChange(menuID: ObjectIdentifier, itemIndex: Int?) {
        guard !isApplying, let mainMenu = NSApp?.mainMenu,
              let menu = findMenu(menuID, in: mainMenu) else { return }
        if menu !== mainMenu,
           let index = itemIndex,
           menu.items.indices.contains(index) {
            let item = menu.items[index]
            let action = item.action.map(NSStringFromSelector)
            let key = action.flatMap { standardItemActionKeys[$0] } ?? standardItemKeysByTitle[item.title]
            // Enabled/checked changes need no translation. A native full-screen
            // item is removed because our SwiftUI command already owns it.
            if action != "toggleFullScreen:", item.submenu == nil,
               key.map({ item.title == currentLocalization.text($0) }) ?? true { return }
        }
        scheduleUpdate()
    }

    private static func findMenu(_ identity: ObjectIdentifier, in menu: NSMenu) -> NSMenu? {
        if ObjectIdentifier(menu) == identity { return menu }
        for item in menu.items {
            if let submenu = item.submenu, let match = findMenu(identity, in: submenu) {
                return match
            }
        }
        return nil
    }

    private static func scheduleUpdate() {
        guard pendingUpdate == nil else { return }
        let update = DispatchWorkItem {
            defer { pendingUpdate = nil }
            guard let menu = NSApp?.mainMenu else { return }
            isApplying = true
            defer { isApplying = false }
            removeNativeFullScreenItems(in: menu)
            apply(currentLocalization, to: menu)
        }
        pendingUpdate = update
        DispatchQueue.main.async(execute: update)
    }

    private static func removeNativeFullScreenItems(in menu: NSMenu) {
        for item in menu.items {
            if item.action == #selector(NSWindow.toggleFullScreen(_:)) {
                menu.removeItem(item)
            } else if let submenu = item.submenu {
                removeNativeFullScreenItems(in: submenu)
            }
        }
    }

    // Some native items (for example Services) have no action selector. Match
    // every supported translation so repeated language changes remain reversible.
    private static let standardItemKeysByTitle: [String: String] = {
        var result: [String: String] = [:]
        for item in standardItems {
            for title in item.titles { result[title] = item.key }
            for language in AppLanguage.allCases where language != .automatic {
                result[L10n(language: language).text(item.key)] = item.key
            }
        }
        return result
    }()

    static func apply(_ l: L10n, to menu: NSMenu) {
        // The first four menus are always application, File, Edit and the
        // system View menu. Indexing them prevents the application's separate
        // image View menu from being renamed as the system menu during a
        // language switch.
        for menuInfo in leadingSystemMenus where menu.items.indices.contains(menuInfo.index) {
            setTitle(l.text(menuInfo.key), for: menu.items[menuInfo.index])
        }

        // Window and Help remain at the trailing edge, after LumaView's custom
        // Browse, View, Appearance and Language menus.
        for menuInfo in trailingSystemMenus {
            let actionSet = trailingMenuActionKeys.first(where: { $0.key == menuInfo.key })?.actions ?? []
            if let item = menu.items.reversed().first(where: {
                menuInfo.titles.contains($0.title) || submenu($0.submenu, containsAnyAction: actionSet)
            }) {
                setTitle(l.text(menuInfo.key), for: item)
            }
        }
        localizeStandardItems(in: menu, localization: l)
    }

    private static func setTitle(_ title: String, for item: NSMenuItem) {
        // SwiftUI's standard CommandGroups retain a menu title separately from
        // their parent menu item. Updating both is necessary for the title
        // rendered in the macOS menu bar and for the opened submenu header.
        if item.title != title { item.title = title }
        if let submenu = item.submenu, submenu.title != title { submenu.title = title }
    }

    private static func localizeStandardItems(in menu: NSMenu, localization: L10n) {
        for item in menu.items {
            let titleKey = standardItemKeysByTitle[item.title]
            let actionName = item.action.map(NSStringFromSelector)
            let actionKey: String?
            if actionName == "toggleFullScreen:" {
                // One selector handles both directions. Derive its title from
                // the target window, so relocalizing cannot turn Exit into Enter.
                let window = (item.target as? NSWindow) ?? NSApp?.keyWindow ?? NSApp?.mainWindow
                actionKey = window.map {
                    $0.styleMask.contains(.fullScreen) ? "system.item.exitFullScreen" : "system.item.enterFullScreen"
                } ?? titleKey ?? "system.item.enterFullScreen"
            } else {
                actionKey = actionName.flatMap { standardItemActionKeys[$0] }
            }
            if let key = actionKey ?? titleKey {
                let title = localization.text(key)
                if item.title != title { item.title = title }
            }
            if let submenu = item.submenu {
                localizeStandardItems(in: submenu, localization: localization)
            }
        }
    }

    private static func submenu(_ menu: NSMenu?, containsAnyAction actions: Set<String>) -> Bool {
        guard !actions.isEmpty, let menu else { return false }
        for item in menu.items {
            if let action = item.action, actions.contains(NSStringFromSelector(action)) {
                return true
            }
            if submenu(item.submenu, containsAnyAction: actions) { return true }
        }
        return false
    }
}

/// Normalises file-open events before they reach the window registry.  Keeping
/// this independent of `NSApplicationDelegate` makes the LaunchServices paths
/// testable without fabricating an Apple event in an XCTest process.
enum ExternalDocumentOpenRoute {
    static func acceptedURLs(from urls: [URL], isCancelled: ImageCancellationProbe = { false }) -> [URL] {
        var seen = Set<URL>()
        return urls.compactMap { url in
            guard !isCancelled(), case .file(let canonical) = DocumentOpenTarget.inspect(url, allowsFolders: false),
                  seen.insert(canonical).inserted else { return nil }
            return canonical
        }
    }
}

/// Buffers Finder / LaunchServices document events until AppKit has completed
/// launching, then delivers them to the real window registry.  A late event is
/// delivered immediately, which lets the registry adopt a pending welcome
/// window instead of creating a blank companion window.
@MainActor
final class ExternalDocumentOpenRouter {
    private let deliver: ([URL]) -> Void
    private var pendingURLs: [URL] = []
    private(set) var hasFinishedLaunching = false
    private(set) var hasAcceptedDocument = false

    init(deliver: @escaping ([URL]) -> Void) {
        self.deliver = deliver
    }

    @discardableResult
    func receiveAccepted(_ urls: [URL]) -> Bool {
        guard !urls.isEmpty else { return false }
        hasAcceptedDocument = true
        if hasFinishedLaunching {
            deliver(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
        return true
    }

    /// Returns the launch batch so the delegate can decide whether to schedule
    /// the welcome window.  The batch is also delivered here; callers must not
    /// deliver it a second time.
    @discardableResult
    func finishLaunching() -> [URL] {
        guard !hasFinishedLaunching else { return [] }
        hasFinishedLaunching = true
        var seen = Set<URL>()
        let accepted = pendingURLs.filter { seen.insert($0).inserted }
        pendingURLs.removeAll()
        if !accepted.isEmpty {
            hasAcceptedDocument = true
            deliver(accepted)
        }
        return accepted
    }
}

@MainActor
final class LumaViewAppDelegate: NSObject, NSApplicationDelegate {
    private lazy var documentRouter = ExternalDocumentOpenRouter { urls in
        LumaViewWindowRegistry.shared.openPreparedDocuments(urls)
    }
    private var externalOpenTask: Task<Void, Never>?
    private var welcomeWindowWorkItem: DispatchWorkItem?
    private var preferencesObserver: AnyCancellable?
    private var aboutWindow: LumaAboutWindow?
    private var memoryPressureSource: DispatchSourceMemoryPressure?
    private var keyboardMonitor: Any?

    func application(_ application: NSApplication, open urls: [URL]) {
        enqueueExternalOpen(urls)
    }

    // LaunchServices still uses this classic callback for some Finder and
    // Apple-event paths. Reply explicitly: without it, Finder can keep waiting
    // for an answer even though LumaView has already accepted the document.
    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        enqueueExternalOpen(filenames.map(URL.init(fileURLWithPath:))) { accepted in
            sender.reply(toOpenOrPrint: accepted ? .success : .failure)
        }
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        guard filename.hasPrefix("/") else { return false }
        // This legacy callback has only a synchronous Bool acknowledgement.
        // Acknowledge the request now and check readability/type off the main actor.
        enqueueExternalOpen([URL(fileURLWithPath: filename)])
        return true
    }

    private func enqueueExternalOpen(_ urls: [URL], completion: @escaping (Bool) -> Void = { _ in }) {
        let previous = externalOpenTask
        externalOpenTask = Task { [weak self] in
            await previous?.value
            let accepted = await DocumentFileAccess.probe(or: [URL]()) {
                ExternalDocumentOpenRoute.acceptedURLs(from: urls, isCancelled: $0)
            }
            guard let self else { completion(false); return }
            completion(self.documentRouter.receiveAccepted(accepted))
        }
    }

#if DEBUG
    private var isHostedUnitTest: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil ||
            NSClassFromString("XCTestCase") != nil
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        if isHostedUnitTest { NSApp.setActivationPolicy(.prohibited) }
    }
#endif

    func applicationDidFinishLaunching(_ notification: Notification) {
#if DEBUG
        // The unit-test host never opens a welcome window or activates.
        if isHostedUnitTest { return }
#endif
        startMonitoringMemoryPressure()
        // AppKit owns the document windows. Handle their shortcuts before
        // SwiftUI's scene-dependent menu dispatch, including Quit when no
        // SwiftUI window is key on older versions of macOS.
        installKeyboardMonitor()
        // UI tests exercise the same AppKit document-window route as Finder without
        // driving an NSOpenPanel or depending on a developer's Desktop. This input is
        // intentionally inert unless an XCTest process supplies an existing local file.
        // Some LaunchServices paths deliver their document Apple event one
        // turn after didFinishLaunching.  Defer the welcome decision briefly;
        // if an event arrives later still, the registry converts that empty
        // welcome window into the document window instead of flashing a second
        // blank one.
        if documentRouter.finishLaunching().isEmpty {
            scheduleWelcomeWindow()
        }
        let testURLs = uiTestDocumentURLs()
        if !testURLs.isEmpty { enqueueExternalOpen(testURLs) }
        localizeSystemMenus(selectedLocalization)

        // Defaults notifications arrive on the writer's thread, including writes
        // made by system frameworks. UI preferences always belong to the main queue.
        preferencesObserver = NotificationCenter.default
            .publisher(for: UserDefaults.didChangeNotification, object: UserDefaults.standard)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.userDefaultsDidChange() }
    }

    private func startMonitoringMemoryPressure() {
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.normal, .warning, .critical], queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let event = self?.memoryPressureSource?.data else { return }
                LumaViewWindowRegistry.shared.handleMemoryPressure(event)
            }
        }
        memoryPressureSource = source
        source.activate()
    }

    func applicationWillTerminate(_ notification: Notification) {
        removeKeyboardMonitor()
        if let metrics = ImageRenderMetrics.shared { NSLog("%@", metrics.summary()) }
    }

    func installKeyboardMonitor(quitApplication: @escaping @MainActor () -> Void = { NSApp.terminate(nil) }) {
        guard keyboardMonitor == nil else { return }
        keyboardMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let handled = MainActor.assumeIsolated {
                self?.handleKeyboardShortcut(event, quitApplication: quitApplication) == true
            }
            return handled ? nil : event
        }
    }

    func removeKeyboardMonitor() {
        if let keyboardMonitor { NSEvent.removeMonitor(keyboardMonitor) }
        keyboardMonitor = nil
    }

    @discardableResult
    func handleKeyboardShortcut(_ event: NSEvent, quitApplication: @MainActor () -> Void = { NSApp.terminate(nil) }) -> Bool {
        guard let shortcut = LumaKeyboardShortcut.match(event) else { return false }
        if shortcut == .quit {
            if !event.isARepeat { quitApplication() }
            return true
        }
        return LumaViewWindowRegistry.shared.handleKeyboardShortcut(shortcut, event: event, localization: selectedLocalization)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            welcomeWindowWorkItem?.cancel()
            LumaViewWindowRegistry.shared.openWelcomeWindow()
        }
        return true
    }

    func aboutPanel(l: L10n) -> LumaAboutWindow {
        let window = aboutWindow ?? LumaAboutWindow(localization: l, appearance: selectedAppearance)
        aboutWindow = window
        window.applyPreferences(localization: l, appearance: selectedAppearance)
        return window
    }

    func showAboutPanel(l: L10n) {
        aboutPanel(l: l).makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func localizeSystemMenus(_ l: L10n) {
        MainMenuLocalization.applyToMainMenu(l)
    }

    private var selectedLocalization: L10n {
        let rawValue = UserDefaults.standard.string(forKey: "luma.language") ?? AppLanguage.automatic.rawValue
        return L10n(language: AppLanguage(rawValue: rawValue) ?? .automatic)
    }

    private func userDefaultsDidChange() {
        let localization = selectedLocalization
        localizeSystemMenus(localization)
        aboutWindow?.applyPreferences(localization: localization, appearance: selectedAppearance)
        LumaViewWindowRegistry.shared.applyWindowPreferences(
            localization: localization,
            appearance: selectedAppearance
        )
    }

    private var selectedAppearance: AppAppearance {
        let rawValue = UserDefaults.standard.string(forKey: "luma.appearance") ?? AppAppearance.system.rawValue
        return AppAppearance(rawValue: rawValue) ?? .system
    }

    private func scheduleWelcomeWindow() {
        welcomeWindowWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, !self.documentRouter.hasAcceptedDocument else { return }
            LumaViewWindowRegistry.shared.openWelcomeWindow()
        }
        welcomeWindowWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(180), execute: workItem)
    }

    /// Test-only document input follows the same document-router path as Finder.
    /// It deliberately accepts one URL: focused UI tests should exercise the
    /// production route, not a second multi-window launch mode.
    private func uiTestDocumentURLs() -> [URL] {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["LUMAVIEW_UI_TEST_OPEN_FILE"] else { return [] }
        return [URL(fileURLWithPath: path)]
    }
}

/// Determines a comfortable, image-led content size without allowing a large
/// source file to cover menu-bar or Dock space. Ordinary images open in
/// aspect-shaped windows. Long screenshots and panoramas get enough room for
/// the toolbar and for panning after zooming in.
enum ImageWindowSizing {
    /// The AppKit window must use the same discrete state as the canvas.  This
    /// bridge deliberately treats the viewer as a right-angle viewer rather
    /// than reintroducing trigonometry in the window layer.
    static func quarterTurn(for degrees: Double) -> QuarterTurn {
        QuarterTurn.zero.rotated(by: degrees)
    }

    /// Returns the bounding size the canvas needs after a viewport rotation.
    /// Keeping this calculation next to window sizing ensures a 90° rotation
    /// reshapes the document window just like browsing to a differently-shaped
    /// image does.
    static func displayedPixelSize(for imageSize: CGSize, rotatedBy degrees: Double) -> CGSize? {
        displayedPixelSize(for: imageSize, quarterTurn: quarterTurn(for: degrees))
    }

    static func displayedPixelSize(for imageSize: CGSize, quarterTurn: QuarterTurn) -> CGSize? {
        ViewerGeometry.displayedSize(for: imageSize, rotation: quarterTurn)
    }

    /// Window sizing only depends on whether the image is in its original or
    /// quarter-turned orientation.  A 180° turn keeps the same canvas bounds,
    /// so it must not needlessly reset the user's centered window.
    static func orientationKey(for rotation: Double) -> Bool {
        quarterTurn(for: rotation).swapsAxes
    }

    static func orientationKey(for quarterTurn: QuarterTurn) -> Bool {
        quarterTurn.swapsAxes
    }

    static func initialContentSize(for imageSize: CGSize, maximumContentSize: CGSize) -> CGSize? {
        guard imageSize.width > 0,
              imageSize.height > 0,
              maximumContentSize.width > 0,
              maximumContentSize.height > 0 else { return nil }

        let maximumScale = min(
            maximumContentSize.width / imageSize.width,
            maximumContentSize.height / imageSize.height
        )
        guard maximumScale.isFinite, maximumScale > 0 else { return nil }

        // Small web images should not create unusably tiny windows; source-size
        // images and large photos are instead shown at their natural or capped
        // screen-filling size. The 1.6 ceiling avoids visibly soft enlargement.
        let longSide = max(imageSize.width, imageSize.height)
        let readableScale = min(1.6, max(1, 680 / longSide))
        let scale = min(maximumScale, readableScale)
        return CGSize(
            width: max(1, (imageSize.width * scale).rounded()),
            height: max(1, (imageSize.height * scale).rounded())
        )
    }

    /// Enlarges a comfortable image-led size only when both dimensions can stay
    /// inside the visible screen. Elongated images can use the normal window
    /// minimum on the short axis while the canvas fits the image independently.
    static func usableContentSize(
        preferred: CGSize,
        minimum: CGSize,
        maximum: CGSize
    ) -> CGSize? {
        guard preferred.width > 0, preferred.height > 0,
              maximum.width > 0, maximum.height > 0 else { return nil }
        if ViewerGeometry.isElongated(preferred) {
            return CGSize(
                width: min(max(preferred.width, minimum.width), maximum.width),
                height: min(max(preferred.height, minimum.height), maximum.height)
            )
        }
        let scaleForMinimum = max(
            1,
            minimum.width / preferred.width,
            minimum.height / preferred.height
        )
        let scaleForMaximum = min(
            maximum.width / preferred.width,
            maximum.height / preferred.height
        )
        let scale = min(scaleForMinimum, scaleForMaximum)
        guard scale.isFinite, scale > 0 else { return nil }
        return CGSize(width: (preferred.width * scale).rounded(), height: (preferred.height * scale).rounded())
    }

    /// Builds a frame that is centered in the usable screen area and never
    /// extends past it, even if a screen changes while the app is launching.
    static func centeredFrame(for frameSize: CGSize, in visibleFrame: NSRect) -> NSRect {
        let width = min(max(frameSize.width, 1), visibleFrame.width)
        let height = min(max(frameSize.height, 1), visibleFrame.height)
        return NSRect(
            x: (visibleFrame.midX - width / 2).rounded(),
            y: (visibleFrame.midY - height / 2).rounded(),
            width: width,
            height: height
        )
    }

    /// Preserve a person's current window position while changing the content
    /// aspect.  Initial windows are already centered, while subsequent browse
    /// and rotate operations should not jump back to the middle of the screen.
    static func frame(
        with size: CGSize,
        centeredAt center: CGPoint,
        constrainedTo visibleFrame: NSRect
    ) -> NSRect {
        let width = min(max(size.width, 1), visibleFrame.width)
        let height = min(max(size.height, 1), visibleFrame.height)
        let ideal = NSRect(
            x: center.x - width / 2,
            y: center.y - height / 2,
            width: width,
            height: height
        )
        return NSRect(
            x: min(max(ideal.minX, visibleFrame.minX), visibleFrame.maxX - width),
            y: min(max(ideal.minY, visibleFrame.minY), visibleFrame.maxY - height),
            width: width,
            height: height
        )
    }
}

/// All visible viewer controls ultimately resolve to one controller: the key
/// document window.  This is intentionally not an application-wide "active"
/// fallback.  A command without a key LumaView document is disabled instead
/// of mutating an arbitrary background window.
enum ViewerCommand: CaseIterable, Equatable {
    case open
    case openInNewWindow
    case toggleStatus
    case toggleFullScreen
    case previous
    case next
    case previousPage
    case nextPage
    case goToPage
    case zoomOut
    case fit
    case zoomIn
    case rotateLeft
    case rotateRight
    case revealInFinder
    case showInformation
    case moveToTrash
    case print

    var keyboardShortcut: KeyboardShortcut? {
        switch self {
        case .open: KeyboardShortcut("o")
        case .openInNewWindow: KeyboardShortcut("o", modifiers: [.command, .shift])
        case .toggleStatus: KeyboardShortcut("i", modifiers: [.control, .command])
        case .toggleFullScreen: KeyboardShortcut("f", modifiers: [.control, .command])
        case .previous: KeyboardShortcut(.leftArrow, modifiers: [])
        case .next: KeyboardShortcut(.rightArrow, modifiers: [])
        case .previousPage: KeyboardShortcut(.pageUp, modifiers: [])
        case .nextPage: KeyboardShortcut(.pageDown, modifiers: [])
        case .zoomOut: KeyboardShortcut("-")
        case .fit: KeyboardShortcut("0")
        case .zoomIn: KeyboardShortcut("+")
        case .rotateLeft: KeyboardShortcut("[")
        case .rotateRight: KeyboardShortcut("]")
        case .revealInFinder: KeyboardShortcut("r", modifiers: [.command, .shift])
        case .showInformation: KeyboardShortcut("i")
        case .print: KeyboardShortcut("p")
        // Delete is handled by LumaDocumentWindow so a held key cannot trash
        // successive files or interfere with an editing control.
        case .goToPage, .moveToTrash: nil
        }
    }

    var allowsKeyRepeat: Bool {
        switch self {
        case .previous, .next, .previousPage, .nextPage, .zoomIn, .zoomOut, .rotateLeft, .rotateRight: true
        default: false
        }
    }
}

enum LumaKeyboardShortcut: Equatable {
    case quit
    case closeWindow
    case viewer(ViewerCommand)

    var menuShortcut: KeyboardShortcut? {
        switch self {
        case .quit: KeyboardShortcut("q")
        case .closeWindow: KeyboardShortcut("w")
        case .viewer(let command): command.keyboardShortcut
        }
    }

    private static let shortcuts: [Self] = [.quit, .closeWindow] + ViewerCommand.allCases.map(Self.viewer)

    static func match(_ event: NSEvent) -> Self? {
        guard event.type == .keyDown else { return nil }
        let flags = event.modifierFlags.intersection([.command, .shift, .control, .option])
        if flags.isEmpty {
            // Use physical navigation keys, including the Fn+arrow aliases.
            switch event.keyCode {
            case 123: return .viewer(.previous)
            case 124: return .viewer(.next)
            case 126, 116: return .viewer(.previousPage)
            case 125, 121: return .viewer(.nextPage)
            default: return nil
            }
        }
        var modifiers: EventModifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        let keys = [event.charactersIgnoringModifiers, event.characters].compactMap { $0?.lowercased() }
        // On most keyboards "+" needs Shift. The familiar Command-= alias
        // also lets users zoom without memorising a keyboard layout detail.
        if (flags == .command || flags == [.command, .shift]),
           keys.contains(where: { $0 == "+" || $0 == "=" }) { return .viewer(.zoomIn) }
        // Some keyboard layouts require Option or Shift to type a bracket or
        // plus/minus sign. Recognize the actual character only when those
        // modifiers change it, leaving unrelated modifier chords alone.
        if flags.contains(.command), !flags.contains(.control),
           event.characters != event.charactersIgnoringModifiers {
            switch event.characters {
            case "[": return .viewer(.rotateLeft)
            case "]": return .viewer(.rotateRight)
            case "+": return .viewer(.zoomIn)
            case "-": return .viewer(.zoomOut)
            default: break
            }
        }
        return shortcuts.first { shortcut in
            guard let menuShortcut = shortcut.menuShortcut, menuShortcut.modifiers == modifiers else { return false }
            return keys.contains(String(menuShortcut.key.character).lowercased())
        }
    }
}

/// Owns real AppKit document windows. A SwiftUI WindowGroup is intentionally
/// not used for files: its unbound launch scene was the source of the blank
/// window and visible flash reported when Finder opened an image.
@MainActor
final class BatchOpenNotice: ObservableObject {
    @Published private(set) var count: Int?
    private var hideTask: Task<Void, Never>?

    func show(count: Int) {
        hideTask?.cancel()
        self.count = count
    }

    func clearAfterOpening() {
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 650_000_000) }
            catch { return }
            self?.count = nil
        }
    }
}

@MainActor
final class LumaViewWindowRegistry: ObservableObject {
    static let shared = LumaViewWindowRegistry()

    let updateChecker = UpdateChecker()
    let batchOpenNotice = BatchOpenNotice()
    private var updatePresenter: UpdateNoticePresenter?

    private var updateObserver: AnyCancellable?
    private init() {
        updatePresenter = UpdateNoticePresenter(checker: updateChecker)
        updateObserver = updateChecker.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }
    @Published private(set) var activeBrowser: ImageBrowserStore?

    private var controllers: [ObjectIdentifier: LumaViewWindowController] = [:]
    private var activeBrowserObserver: AnyCancellable?
    private var documentBatchTask: Task<Void, Never>?
    private static let documentBatchSize = 4

    func openWelcomeWindow() {
        // Reuse even a temporarily hidden/minimised welcome controller. Keeping one
        // owner avoids a later Finder event adopting a different empty window and
        // leaving an unexpected blank window behind.
        if let existing = controllers.values.first(where: { $0.canBecomeDocumentWindow }) {
            existing.showAndFocus()
            return
        }
        makeWindow(documentURL: nil).showAndFocus()
    }

    private func openDocumentWindow(for canonicalURL: URL) {
        // A browser window's current selection is its document identity. Its original
        // Finder URL can be stale after previous/next navigation, so never focus a
        // window merely because it was initially opened for this file.
        if let existing = controllers.values.first(where: { $0.browser.selectedURL == canonicalURL }) {
            // Finder can reopen a file edited by another app. Reuse the window,
            // but advance its selection so metadata and pixels are revalidated.
            existing.browser.openPrepared(.file(canonicalURL))
            existing.showAndFocus()
            return
        }
        if let welcome = controllers.values.first(where: { $0.canBecomeDocumentWindow }) {
            welcome.adopt(documentURL: canonicalURL)
            welcome.showAndFocus()
            return
        }
        makeWindow(documentURL: canonicalURL).showAndFocus()
    }

    func openDocumentWindows(for urls: [URL]) {
        enqueueDocumentBatch {
            await DocumentFileAccess.probe(or: [URL]()) {
                ExternalDocumentOpenRoute.acceptedURLs(from: urls, isCancelled: $0)
            }
        }
    }

    func openPreparedDocuments(_ urls: [URL]) {
        enqueueDocumentBatch { urls }
    }

    private func enqueueDocumentBatch(_ prepare: @escaping () async -> [URL]) {
        let previous = documentBatchTask
        documentBatchTask = Task { [weak self] in
            await previous?.value
            let urls = await prepare()
            guard let self, !Task.isCancelled, !urls.isEmpty else { return }
            let existing = Set(self.controllers.values.compactMap { $0.browser.selectedURL })
            let welcomeCount = self.controllers.values.filter(\.canBecomeDocumentWindow).count
            let newWindows = urls.filter { !existing.contains($0) }.count - welcomeCount
            let showsNotice = newWindows > Self.documentBatchSize
            if showsNotice { self.batchOpenNotice.show(count: newWindows) }
            defer { if showsNotice { self.batchOpenNotice.clearAfterOpening() } }
            var index = urls.startIndex
            while index < urls.endIndex {
                guard !Task.isCancelled else { return }
                let available = urls.count == 1 ? 1 : await ImageRenderCoordinator.shared.availableOpeningSlots
                let capacity = index == urls.startIndex ? max(1, available) : available
                let end = min(urls.endIndex, index + min(Self.documentBatchSize, capacity))
                for url in urls[index..<end] {
                    self.openDocumentWindow(for: url)
                }
                index = end
                if index < urls.endIndex {
                    // Let the previous group run its first canvas task before
                    // checking the in-flight byte allowance for the next group.
                    do { try await Task.sleep(nanoseconds: 60_000_000) }
                    catch { return }
                }
            }
        }
    }

    func applyWindowPreferences(localization: L10n, appearance: AppAppearance) {
        controllers.values.forEach {
            $0.applyWindowPreferences(localization: localization, appearance: appearance)
        }
    }

    func handleMemoryPressure(_ event: DispatchSource.MemoryPressureEvent) {
        let cache = ImageMemoryCache.shared
        let wasPrefetchAllowed = cache.allowsPrefetch
        cache.handleMemoryPressure(event)
        guard event.contains(.critical) || wasPrefetchAllowed != cache.allowsPrefetch else { return }
        for controller in controllers.values {
            controller.browser.refreshNavigationPrefetchesForMemoryPressure()
        }
    }

    fileprivate func activate(_ browser: ImageBrowserStore) {
        objectWillChange.send()
        guard activeBrowser !== browser else { return }
        activeBrowserObserver?.cancel()
        activeBrowser = browser
        // SwiftUI CommandMenu reads activeBrowser's properties. Forward its changes
        // through the registry so menu validation and keyboard shortcuts follow the
        // focused window immediately after opening, scanning or printing an image.
        activeBrowserObserver = browser.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.objectWillChange.send()
            }
        }
    }

    private var commandDocumentController: LumaViewWindowController? {
        // Opening the menu bar can briefly clear `keyWindow` on some macOS
        // releases. Fall back to `mainWindow` only during that interval; an
        // unrelated key window (Settings/About) must not edit a background image.
        // SwiftUI may validate Commands before AppKit has assigned NSApp,
        // especially when XCTest launches the application on a fresh runner.
        guard !hasBlockingModalPresentation, let application = NSApp else { return nil }
        guard let candidate = application.keyWindow ?? application.mainWindow else { return nil }
        return controllers.values.first(where: { $0.acceptsCommands(from: candidate) })
    }

    fileprivate var isFullScreen: Bool {
        commandDocumentController?.window?.styleMask.contains(.fullScreen) == true
    }

    private var hasBlockingModalPresentation: Bool {
        guard let application = NSApp else { return false }
        let candidate = application.keyWindow ?? application.mainWindow
        return application.modalWindow != nil || candidate?.sheetParent != nil || candidate?.attachedSheet != nil
    }

    fileprivate func handleKeyboardShortcut(_ shortcut: LumaKeyboardShortcut, event: NSEvent, localization: L10n) -> Bool {
        guard !hasBlockingModalPresentation else { return false }

        if case .viewer(let command) = shortcut, command == .open || command == .openInNewWindow {
            guard canPerform(command) else { return false }
            if !event.isARepeat { perform(command, localization: localization) }
            return true
        }

        // Unlike menu tracking, a keyboard event must have a real key window.
        // Never send document shortcuts to a background main window.
        guard let candidate = NSApp?.keyWindow else { return false }
        let controller = controllers.values.first { $0.acceptsCommands(from: candidate) }
        switch shortcut {
        case .quit:
            return false // Owned by the application delegate, even without a window.
        case .closeWindow:
            let target = controller?.window ?? candidate
            guard target.styleMask.contains(.closable),
                  event.windowNumber == 0 || event.windowNumber == candidate.windowNumber || event.windowNumber == target.windowNumber else { return false }
            if !event.isARepeat { target.performClose(nil) }
            return true
        case .viewer(let command):
            return controller?.handleKeyboardCommand(command, event: event, focusedWindow: candidate, localization: localization) ?? false
        }
    }

    fileprivate func perform(_ command: ViewerCommand, localization: L10n) {
        guard canPerform(command) else { return }
        if case .openInNewWindow = command {
            let directory = commandDocumentController?.browser.folderURL
            openDocumentWindows(for: ImageBrowserStore.chooseImageURLs(localization, multiple: true, directory: directory))
            return
        }
        if case .open = command, commandDocumentController == nil {
            openWelcomeWindow()
        }
        commandDocumentController?.perform(command, localization: localization)
    }

    fileprivate func canPerform(_ command: ViewerCommand) -> Bool {
        switch command {
        case .open, .openInNewWindow: return !hasBlockingModalPresentation
        default: break
        }
        return commandDocumentController?.canPerform(command) ?? false
    }

    fileprivate func remove(_ controller: LumaViewWindowController) {
        let identifier = ObjectIdentifier(controller)
        controllers.removeValue(forKey: identifier)
        if activeBrowser === controller.browser {
            let nextBrowser = controllers.values.first(where: { $0.window?.isKeyWindow == true })?.browser
            activeBrowserObserver?.cancel()
            activeBrowserObserver = nil
            activeBrowser = nil
            if let nextBrowser {
                activate(nextBrowser)
            }
        }
    }

    private func makeWindow(documentURL: URL?) -> LumaViewWindowController {
        let controller = LumaViewWindowController(documentURL: documentURL, updateChecker: updateChecker)
        let identifier = ObjectIdentifier(controller)
        controllers[identifier] = controller
        return controller
    }

}

private enum LumaViewToolbarIdentifier {
    static let previous = NSToolbarItem.Identifier("com.lumaview.toolbar.previous")
    static let next = NSToolbarItem.Identifier("com.lumaview.toolbar.next")
    static let zoomOut = NSToolbarItem.Identifier("com.lumaview.toolbar.zoom-out")
    static let fit = NSToolbarItem.Identifier("com.lumaview.toolbar.fit")
    static let zoomIn = NSToolbarItem.Identifier("com.lumaview.toolbar.zoom-in")
    static let rotateLeft = NSToolbarItem.Identifier("com.lumaview.toolbar.rotate-left")
    static let rotateRight = NSToolbarItem.Identifier("com.lumaview.toolbar.rotate-right")
    static let information = NSToolbarItem.Identifier("com.lumaview.toolbar.information")

    static let defaultItems: [NSToolbarItem.Identifier] = [
        .flexibleSpace,
        previous,
        next,
        .space,
        zoomOut,
        fit,
        zoomIn,
        .space,
        rotateLeft,
        rotateRight,
        .space,
        information
    ]
}

struct ImageInformationPopoverPlacement {
    let rect: NSRect
    let preferredEdge: NSRectEdge

    /// The information item is the rightmost toolbar control. Anchor just
    /// inside the unobscured content area beneath it, never in the titlebar.
    init?(contentRect: NSRect, visibleRect: NSRect, isFlipped: Bool) {
        let usable = contentRect.intersection(visibleRect).insetBy(dx: 2, dy: 2)
        guard usable.width >= 1, usable.height >= 1 else { return nil }
        rect = NSRect(
            x: max(usable.minX, usable.maxX - 26),
            y: isFlipped ? usable.minY : usable.maxY - 1,
            width: 1, height: 1
        )
        preferredEdge = Self.downwardEdge(isFlipped: isFlipped)
    }

    static func downwardEdge(isFlipped: Bool) -> NSRectEdge {
        isFlipped ? .maxY : .minY
    }

    /// Reserve room for AppKit's arrow and frame so the preferred downward
    /// placement fits. If there is too little room for a usable inspector,
    /// leave placement to AppKit's ordinary screen-edge handling.
    static func maximumContentHeight(below anchorY: CGFloat, in visibleScreen: NSRect) -> CGFloat? {
        let height = min(anchorY, visibleScreen.maxY) - visibleScreen.minY - 32
        return height >= 100 ? height : nil
    }
}

@MainActor
final class LumaViewWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSMenuItemValidation {
    let browser = ImageBrowserStore()
    private(set) var documentURL: URL?

    private var browserChangeObserver: AnyCancellable?
    private var informationGenerationObserver: AnyCancellable?
    private var quarterTurnObserver: AnyCancellable?
    private var informationPopover: NSPopover?
    private var informationPopoverUsesContentAnchor = false
    private(set) var informationOperation: Operation?
    /// The selection whose image-led window size was last applied.
    private var sizedDocumentURL: URL?
    private var sizedDocumentOrientation: Bool?
    private var sizedDocumentPixelSize: CGSize?
    private var presentedSelectionGeneration: Int?
    private var isFullScreenTransitionInProgress = false
    private let authoredMinimumContentSize = NSSize(width: 560, height: 380)

    init(documentURL: URL?, updateChecker: UpdateChecker) {
        self.documentURL = documentURL

        let contentSize = NSSize(width: 700, height: 480)
        let window = LumaDocumentWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            // The image canvas must begin below the unified toolbar. With
            // fullSizeContentView, AppKit counts the titlebar in contentRect
            // while SwiftUI excludes it from its drawable area, producing
            // equal white rails beside square and portrait images.
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.browser = browser
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.minSize = window.frameRect(
            forContentRect: NSRect(origin: .zero, size: authoredMinimumContentSize)
        ).size
        super.init(window: window)
        window.contentViewController = NSHostingController(
            rootView: ContentView(
                browser: browser,
                updateChecker: updateChecker,
                windowAccessibilityIdentifier: documentURL?.lastPathComponent,
                showPDFPagePicker: { [weak window] l in window?.showPDFPagePicker(l) },
                fitPresentedSelection: { [weak self] request in self?.fitPresentedSelection(request) }
            )
        )

        window.delegate = self
        window.toolbar = makeToolbar()
        addBrandTitlebarAccessory(to: window)
        applyWindowPreferences(
            localization: Self.currentLocalization,
            appearance: Self.currentAppearance
        )
        // Assigning a custom toolbar can make AppKit query SwiftUI's temporary
        // fitting size (which is near zero before the canvas is laid out). Reset
        // the authored welcome size after toolbar assembly so a cold launch can
        // never collapse into a narrow vertical window.
        window.setContentSize(contentSize)
        window.center()

        browserChangeObserver = browser.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.refreshTitle()
                self.window?.toolbar?.validateVisibleItems()
            }
        }
        // The generation advances on actual file/page selections, including
        // same-path reopens. Folder scans can reindex the current file without
        // changing its selection; observing files and index separately would
        // briefly report a different URL and dismiss valid information.
        informationGenerationObserver = browser.$selectionGeneration.dropFirst()
            .sink { [weak self] _ in self?.dismissInformationPopover() }
        quarterTurnObserver = browser.$quarterTurn
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] quarterTurn in
                guard let self,
                      self.presentedSelectionGeneration == self.browser.selectionGeneration,
                      let pixelSize = self.browser.originalPixelSize,
                      let selectedURL = self.browser.selectedURL else { return }
                self.applyDocumentSize(for: pixelSize, documentURL: selectedURL, quarterTurn: quarterTurn)
            }

        if let documentURL {
            browser.openPrepared(.file(documentURL))
        }
        refreshTitle()
        // XCTest supplies this flag so UI coverage stays offline, deterministic and
        // independent of GitHub availability. Normal launches retain the update check.
        if ProcessInfo.processInfo.environment["LUMAVIEW_DISABLE_UPDATE_CHECK"] != "1" {
            Task { await updateChecker.checkForUpdate() }
        }
    }

    required init?(coder: NSCoder) { nil }

    func showAndFocus() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        browser.resumeCanvasRendering()
        NSApplication.shared.activate(ignoringOtherApps: true)
        LumaViewWindowRegistry.shared.activate(browser)
    }

    var canBecomeDocumentWindow: Bool {
        documentURL == nil && browser.selectedURL == nil && !browser.isScanning
    }

    func adopt(documentURL: URL) {
        guard canBecomeDocumentWindow else { return }
        self.documentURL = documentURL
        sizedDocumentURL = nil
        browser.openPrepared(.file(documentURL))
    }

    func applyWindowPreferences(localization: L10n, appearance: AppAppearance) {
        window?.appearance = appearance.nsAppearance
        refreshToolbarLocalization(localization)
        if let controller = informationPopover?.contentViewController as? NSHostingController<ImageInformationInspector>,
           controller.rootView.l.language != localization.language {
            resizeInformationPopover(localization: localization)
        }
    }

    func acceptsCommands(from candidate: NSWindow) -> Bool {
        guard window?.attachedSheet == nil else { return false }
        return window === candidate || (
            informationPopover?.isShown == true &&
            informationPopover?.contentViewController?.view.window === candidate
        )
    }

    @discardableResult
    func handleKeyboardCommand(_ command: ViewerCommand, event: NSEvent, focusedWindow: NSWindow, localization: L10n) -> Bool {
        guard acceptsCommands(from: focusedWindow), NSApp?.modalWindow == nil,
              event.windowNumber == 0 || event.windowNumber == focusedWindow.windowNumber || event.windowNumber == window?.windowNumber else { return false }
        // Bare navigation keys must remain available to native text fields and
        // controls, even if they are inside the document's popover or sheet.
        if event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           focusedWindow.firstResponder is NSTextView || focusedWindow.firstResponder is NSControl { return false }

        if command == .previousPage || command == .nextPage {
            guard browser.hasMultiplePDFPages else { return false }
            // Consume boundary page presses to prevent accidental canvas pans.
            if canPerform(command) { perform(command, localization: localization) }
            return true
        }
        guard canPerform(command) else { return false }
        if !event.isARepeat || command.allowsKeyRepeat { perform(command, localization: localization) }
        return true
    }

    /// The toolbar, its overflow menu, and the main menu all end here. Keeping
    /// the routing on the owning window prevents a background document from
    /// receiving actions when several viewers are open.
    fileprivate func canPerform(_ command: ViewerCommand) -> Bool {
        switch command {
        case .open, .openInNewWindow:
            return window != nil
        case .toggleFullScreen:
            return window != nil && !isFullScreenTransitionInProgress
        case .previous:
            return browser.hasPrevious || browser.isScanning
        case .next:
            return browser.hasNext || browser.isScanning
        case .previousPage:
            return browser.hasPreviousPage
        case .nextPage:
            return browser.hasNextPage
        case .goToPage:
            return browser.hasMultiplePDFPages
        case .zoomOut, .fit, .zoomIn, .rotateLeft, .rotateRight,
             .revealInFinder, .showInformation, .toggleStatus:
            return browser.selectedURL != nil
        case .print:
            return browser.selectedURL != nil && !browser.isPreparingPrint
        case .moveToTrash:
            return browser.canMoveToTrash
        }
    }

    fileprivate func perform(_ command: ViewerCommand, localization: L10n) {
        guard canPerform(command) else { return }
        switch command {
        case .open:
            browser.chooseImage(localization)
        case .openInNewWindow:
            LumaViewWindowRegistry.shared.openDocumentWindows(for: ImageBrowserStore.chooseImageURLs(
                localization, multiple: true, directory: browser.folderURL
            ))
        case .toggleStatus:
            browser.keepsStatusVisible.toggle()
        case .toggleFullScreen:
            window?.toggleFullScreen(nil)
        case .previous:
            browser.previous()
        case .next:
            browser.next()
        case .previousPage:
            browser.previousPage()
        case .nextPage:
            browser.nextPage()
        case .goToPage:
            DispatchQueue.main.async { [weak documentWindow = window as? LumaDocumentWindow] in
                documentWindow?.showPDFPagePicker(localization)
            }
        case .zoomOut:
            browser.zoomOut()
        case .fit:
            browser.fitImage()
        case .zoomIn:
            browser.zoomIn()
        case .rotateLeft:
            browser.rotate(by: -90)
        case .rotateRight:
            browser.rotate(by: 90)
        case .revealInFinder:
            browser.revealInFinder()
        case .showInformation:
            showInformationPopover(from: nil, behavior: .semitransient)
        case .print:
            browser.printSelectedImage(from: window)
        case .moveToTrash:
            (window as? LumaDocumentWindow)?.moveSelectedFileToTrash(localization)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        browser.resumeCanvasRendering()
        browser.refreshFolderIndexIfNeeded()
        LumaViewWindowRegistry.shared.activate(browser)
        MainMenuLocalization.applyToMainMenu(Self.currentLocalization)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        browser.suspendCanvasRendering()
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        browser.resumeCanvasRendering()
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        updateCanvasVisibility()
    }

    func windowDidChangeScreen(_ notification: Notification) {
        if informationPopover?.isShown == true {
            resizeInformationPopover(localization: Self.currentLocalization)
            updateInformationPopoverPlacement()
        }
    }

    func windowDidMove(_ notification: Notification) {
        updateInformationPopoverPlacement()
    }

    func windowDidResize(_ notification: Notification) {
        updateInformationPopoverPlacement()
    }

    private func updateCanvasVisibility() {
        guard let window else { return }
        browser.updateCanvasVisibility(
            isMiniaturized: window.isMiniaturized,
            isFullScreen: window.styleMask.contains(.fullScreen),
            isTransitioning: isFullScreenTransitionInProgress,
            isOccluded: !window.occlusionState.contains(.visible)
        )
    }

    func windowWillEnterFullScreen(_ notification: Notification) {
        isFullScreenTransitionInProgress = true
        LumaViewWindowRegistry.shared.objectWillChange.send()
        updateCanvasVisibility()
    }

    func windowWillExitFullScreen(_ notification: Notification) {
        isFullScreenTransitionInProgress = true
        LumaViewWindowRegistry.shared.objectWillChange.send()
        updateCanvasVisibility()
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        finishFullScreenTransition()
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        finishFullScreenTransition()
        // AppKit can still restore its saved frame while delivering this
        // notification. Refit on the next main-queue turn, using the current
        // image and rotation in case the selection changed during the exit.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, window.isVisible,
                  !self.isFullScreenTransitionInProgress, !window.styleMask.contains(.fullScreen),
                  self.presentedSelectionGeneration == self.browser.selectionGeneration,
                  let pixelSize = self.browser.originalPixelSize,
                  let selectedURL = self.browser.selectedURL else { return }
            self.sizedDocumentURL = nil
            self.applyDocumentSize(for: pixelSize, documentURL: selectedURL, quarterTurn: self.browser.quarterTurn)
        }
    }

    func windowDidFailToEnterFullScreen(_ window: NSWindow) {
        finishFullScreenTransition()
    }

    func windowDidFailToExitFullScreen(_ window: NSWindow) {
        finishFullScreenTransition()
    }

    private func finishFullScreenTransition() {
        isFullScreenTransitionInProgress = false
        LumaViewWindowRegistry.shared.objectWillChange.send()
        MainMenuLocalization.applyToMainMenu(Self.currentLocalization)
        updateCanvasVisibility()
    }

    func windowWillClose(_ notification: Notification) {
        dismissInformationPopover()
        browser.suspendCanvasRendering()
        browser.cancelPendingWork()
        LumaViewWindowRegistry.shared.remove(self)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        LumaViewToolbarIdentifier.defaultItems
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        LumaViewToolbarIdentifier.defaultItems
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch itemIdentifier {
        case LumaViewToolbarIdentifier.previous:
            return toolbarItem(itemIdentifier, kind: .previous, labelKey: "toolbar.previous", action: #selector(previousToolbarAction))
        case LumaViewToolbarIdentifier.next:
            return toolbarItem(itemIdentifier, kind: .next, labelKey: "toolbar.next", action: #selector(nextToolbarAction))
        case LumaViewToolbarIdentifier.zoomOut:
            return toolbarItem(itemIdentifier, kind: .zoomOut, labelKey: "toolbar.zoomOut", action: #selector(zoomOutToolbarAction))
        case LumaViewToolbarIdentifier.fit:
            return toolbarItem(itemIdentifier, kind: .fit, labelKey: "toolbar.fit", action: #selector(fitToolbarAction))
        case LumaViewToolbarIdentifier.zoomIn:
            return toolbarItem(itemIdentifier, kind: .zoomIn, labelKey: "toolbar.zoomIn", action: #selector(zoomInToolbarAction))
        case LumaViewToolbarIdentifier.rotateLeft:
            return toolbarItem(itemIdentifier, kind: .rotateLeft, labelKey: "toolbar.rotateLeft", action: #selector(rotateLeftToolbarAction))
        case LumaViewToolbarIdentifier.rotateRight:
            return toolbarItem(itemIdentifier, kind: .rotateRight, labelKey: "toolbar.rotateRight", action: #selector(rotateRightToolbarAction))
        case LumaViewToolbarIdentifier.information:
            return toolbarItem(itemIdentifier, kind: .information, labelKey: "toolbar.info", action: #selector(informationToolbarAction))
        default:
            return nil
        }
    }

    private func refreshTitle() {
        window?.title = browser.windowTitle
        // The visual title is deliberately hidden in favour of the branded
        // titlebar accessory. Preserve the current document identity for
        // VoiceOver, Finder-style window switching, and UI automation instead
        // of exposing an anonymous AppKit window.
        window?.setAccessibilityLabel(browser.windowTitle)
        window?.representedURL = browser.selectedURL
    }

    private func makeToolbar() -> NSToolbar {
        // A new identifier intentionally discards the stale SwiftUI-toolbar
        // configuration from pre-1.2.1 builds; that saved layout could contain
        // only an overflow item after the AppKit migration.
        let toolbar = NSToolbar(identifier: "com.lumaview.appkit-toolbar.v4")
        toolbar.delegate = self
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        toolbar.displayMode = .iconOnly
        return toolbar
    }

    /// Keep identity out of the toolbar item stream.  On macOS 26+, toolbar
    /// items are rendered as glass controls; a titlebar accessory remains plain
    /// titlebar content and therefore has no button-shaped backing.
    private func addBrandTitlebarAccessory(to window: NSWindow) {
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .left
        accessory.automaticallyAdjustsSize = false
        accessory.view = LumaBrandTitlebarView()
        window.addTitlebarAccessoryViewController(accessory)
    }

    private func toolbarItem(
        _ identifier: NSToolbarItem.Identifier,
        kind: LumaIconKind,
        labelKey: String,
        action: Selector
    ) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: identifier)
        let l = Self.currentLocalization
        item.label = l.text(labelKey)
        item.paletteLabel = l.text(labelKey)
        item.toolTip = l.text(labelKey)
        let image = NSImage(named: kind.tablerAssetName)
        image?.isTemplate = true
        item.image = image
        item.target = self
        item.action = action
        // A quarter turn can narrow the window. Keep both rotation controls
        // ahead of other items so the next turn remains available.
        if identifier == LumaViewToolbarIdentifier.rotateLeft || identifier == LumaViewToolbarIdentifier.rotateRight {
            item.visibilityPriority = .high
        }
        let overflowItem = NSMenuItem(title: item.label, action: action, keyEquivalent: "")
        overflowItem.target = self
        overflowItem.image = image
        overflowItem.representedObject = identifier.rawValue
        item.menuFormRepresentation = overflowItem
        return item
    }

    private func refreshToolbarLocalization(_ l: L10n) {
        let labelKeys: [NSToolbarItem.Identifier: String] = [
            LumaViewToolbarIdentifier.previous: "toolbar.previous",
            LumaViewToolbarIdentifier.next: "toolbar.next",
            LumaViewToolbarIdentifier.zoomOut: "toolbar.zoomOut",
            LumaViewToolbarIdentifier.fit: "toolbar.fit",
            LumaViewToolbarIdentifier.zoomIn: "toolbar.zoomIn",
            LumaViewToolbarIdentifier.rotateLeft: "toolbar.rotateLeft",
            LumaViewToolbarIdentifier.rotateRight: "toolbar.rotateRight",
            LumaViewToolbarIdentifier.information: "toolbar.info"
        ]
        for item in window?.toolbar?.items ?? [] {
            guard let key = labelKeys[item.itemIdentifier] else { continue }
            let label = l.text(key)
            item.label = label
            item.paletteLabel = label
            item.toolTip = label
            if let button = item.view as? NSButton {
                button.toolTip = label
                button.setAccessibilityLabel(label)
            }
            item.menuFormRepresentation?.title = label
        }
        window?.toolbar?.validateVisibleItems()
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        isToolbarActionAvailable(item.itemIdentifier)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let identifier = menuItem.representedObject as? String else { return false }
        return isToolbarActionAvailable(NSToolbarItem.Identifier(identifier))
    }

    private func isToolbarActionAvailable(_ identifier: NSToolbarItem.Identifier) -> Bool {
        switch identifier {
        case LumaViewToolbarIdentifier.previous:
            return browser.hasPrevious || browser.isScanning
        case LumaViewToolbarIdentifier.next:
            return browser.hasNext || browser.isScanning
        case LumaViewToolbarIdentifier.zoomOut,
             LumaViewToolbarIdentifier.fit,
             LumaViewToolbarIdentifier.zoomIn,
             LumaViewToolbarIdentifier.rotateLeft,
             LumaViewToolbarIdentifier.rotateRight,
             LumaViewToolbarIdentifier.information:
            return browser.selectedURL != nil
        default:
            return false
        }
    }

    @objc private func previousToolbarAction(_ sender: Any?) { perform(.previous, localization: Self.currentLocalization) }
    @objc private func nextToolbarAction(_ sender: Any?) { perform(.next, localization: Self.currentLocalization) }
    @objc private func zoomOutToolbarAction(_ sender: Any?) { perform(.zoomOut, localization: Self.currentLocalization) }
    @objc private func fitToolbarAction(_ sender: Any?) { perform(.fit, localization: Self.currentLocalization) }
    @objc private func zoomInToolbarAction(_ sender: Any?) { perform(.zoomIn, localization: Self.currentLocalization) }
    @objc private func rotateLeftToolbarAction(_ sender: Any?) { perform(.rotateLeft, localization: Self.currentLocalization) }
    @objc private func rotateRightToolbarAction(_ sender: Any?) { perform(.rotateRight, localization: Self.currentLocalization) }
    @objc private func informationToolbarAction(_ sender: Any?) {
        showInformationPopover(from: sender as? NSView)
    }

    private func showInformationPopover(from anchor: NSView?, behavior: NSPopover.Behavior = .transient) {
        guard let selectedURL = browser.selectedURL else { return }
        dismissInformationPopover()
        let pageIndex = browser.pdfPageIndex
        let selectionGeneration = browser.selectionGeneration
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak self, weak anchor, weak operation] in
            guard let operation, !operation.isCancelled else { return }
            let cancellation = ImageOperationCancellation(operation)
            let information = autoreleasepool {
                ImageInformationReader.read(from: selectedURL, pageIndex: pageIndex, isCancelled: { cancellation.isCancelled })
            }
            guard !operation.isCancelled else { return }
            // Menu actions may complete while AppKit is still tracking the
            // overflow menu. Present only after that tracking loop has ended.
            RunLoop.main.perform(inModes: [.default]) { [weak self, weak anchor] in
                DispatchQueue.main.async { [weak self, weak anchor] in
                    guard let self, self.informationOperation === operation,
                          !operation.isCancelled,
                          self.browser.selectedURL == selectedURL,
                          self.browser.selectionGeneration == selectionGeneration,
                          self.window?.isVisible == true else { return }
                    self.informationOperation = nil
                    self.presentInformationPopover(information, anchor: anchor, behavior: behavior)
                }
            }
            // Scheduling a block does not wake an otherwise idle run loop.
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        informationOperation = operation
        // Share the bounded header-reading queue rather than creating an
        // unbounded detached reader for every click across every window.
        ImageDecodeQueue.metadata.addOperation(operation)
    }

    private func dismissInformationPopover() {
        informationOperation?.cancel()
        informationOperation = nil
        informationPopover?.close()
        informationPopover = nil
        informationPopoverUsesContentAnchor = false
    }

    private func presentInformationPopover(
        _ information: ImageInformation, anchor: NSView?, behavior: NSPopover.Behavior
    ) {
        guard let window else { return }
        let popover = NSPopover()
        popover.behavior = behavior
        popover.animates = true
        let inspector = ImageInformationInspector(
            information: information, l: Self.currentLocalization, visibleScreenSize: informationScreenSize,
            maximumContentHeight: informationHeightBelowToolbar
        )
        let controller = NSHostingController(rootView: inspector)
        popover.contentViewController = controller
        popover.contentSize = inspector.contentSize
        informationPopover = popover
        var useToolbarAnchor = true
        #if DEBUG
        useToolbarAnchor = ProcessInfo.processInfo.environment["LUMAVIEW_TEST_LEGACY_POPOVER"] != "1"
        #endif
        if let anchor, anchor.window === window,
           !anchor.isHiddenOrHasHiddenAncestor, !anchor.visibleRect.isEmpty {
            popover.show(relativeTo: anchor.visibleRect, of: anchor,
                         preferredEdge: ImageInformationPopoverPlacement.downwardEdge(isFlipped: anchor.isFlipped))
        } else if #available(macOS 14.0, *), useToolbarAnchor,
                  let toolbar = window.toolbar, toolbar.isVisible,
                  let item = toolbar.items.first(where: { $0.itemIdentifier == LumaViewToolbarIdentifier.information }),
                  let visibleItems = toolbar.visibleItems, !visibleItems.contains(where: { $0 === item }) {
            // Only the overflow affordance needs AppKit's automatic anchor.
            popover.show(relativeTo: item)
        } else if let anchor = informationContentAnchor(in: window) {
            // Standard toolbar items do not expose their native button view.
            // The unobscured upper-right content edge lies below the i button
            // on every supported system, including Monterey and Ventura.
            informationPopoverUsesContentAnchor = true
            popover.show(relativeTo: anchor.placement.rect, of: anchor.view,
                         preferredEdge: anchor.placement.preferredEdge)
        }
    }

    private func informationContentAnchor(in window: NSWindow) -> (view: NSView, placement: ImageInformationPopoverPlacement)? {
        guard let content = window.contentView else { return nil }
        // The native frame view gives a reliable visible anchor even when a
        // hosting view's edge is clipped by the titlebar.
        let view = content.superview ?? content
        let contentRect = view.convert(window.contentLayoutRect, from: nil)
        guard let placement = ImageInformationPopoverPlacement(
            contentRect: contentRect, visibleRect: view.visibleRect, isFlipped: view.isFlipped
        ) else { return nil }
        return (view, placement)
    }

    private var informationScreenSize: CGSize {
        (window?.screen ?? NSScreen.main)?.visibleFrame.size ?? CGSize(width: 800, height: 600)
    }

    private var informationHeightBelowToolbar: CGFloat? {
        guard let window, let screen = window.screen ?? NSScreen.main else { return nil }
        return ImageInformationPopoverPlacement.maximumContentHeight(
            below: window.convertToScreen(window.contentLayoutRect).maxY, in: screen.visibleFrame
        )
    }

    private func updateInformationPopoverPlacement() {
        guard let popover = informationPopover, popover.isShown, let window else { return }
        if informationPopoverUsesContentAnchor, let anchor = informationContentAnchor(in: window),
           popover.positioningRect != anchor.placement.rect {
            popover.positioningRect = anchor.placement.rect
        }
        if let height = informationHeightBelowToolbar, popover.contentSize.height > height {
            resizeInformationPopover(localization: Self.currentLocalization)
        }
    }

    private func resizeInformationPopover(localization: L10n) {
        guard let popover = informationPopover,
              let controller = popover.contentViewController as? NSHostingController<ImageInformationInspector> else { return }
        let inspector = ImageInformationInspector(
            information: controller.rootView.information, l: localization, visibleScreenSize: informationScreenSize,
            maximumContentHeight: informationHeightBelowToolbar
        )
        controller.rootView = inspector
        popover.contentSize = inspector.contentSize
    }
    private func fitPresentedSelection(_ request: ImageRenderRequest) {
        guard request.selectionGeneration == browser.selectionGeneration,
              request.selectionGeneration != presentedSelectionGeneration,
              request.url == browser.selectedURL, let url = request.url else { return }
        presentedSelectionGeneration = request.selectionGeneration
        guard let size = browser.originalPixelSize else { return }
        // Let AppKit repaint with the new SwiftUI frame instead of explicitly
        // displaying the resized window while it still has the outgoing pixels.
        applyDocumentSize(for: size, documentURL: url, quarterTurn: browser.quarterTurn, display: false)
    }

    private func applyDocumentSize(
        for imagePixelSize: CGSize,
        documentURL: URL,
        quarterTurn: QuarterTurn,
        display: Bool = true
    ) {
        // Use the rotated image to choose the initial frame. The canvas fits
        // the image again when the user resizes the window on either axis.
        let orientation = ImageWindowSizing.orientationKey(for: quarterTurn)
        guard sizedDocumentURL != documentURL || sizedDocumentOrientation != orientation
                || sizedDocumentPixelSize != imagePixelSize,
              let window,
              !window.styleMask.contains(.fullScreen),
              let screen = window.screen ?? NSScreen.main,
              let displayedPixelSize = ImageWindowSizing.displayedPixelSize(
                  for: imagePixelSize,
                  quarterTurn: quarterTurn
              ) else { return }

        // Leave a modest safe margin around the frame, then convert that frame
        // to the exact content area available to SwiftUI's canvas. The toolbar
        // is AppKit chrome and must not be mixed into image geometry.
        let maximumFrame = screen.visibleFrame.insetBy(dx: 48, dy: 48)
        let maximumContentSize = window.contentRect(forFrameRect: maximumFrame).size
        guard let preferredContentSize = ImageWindowSizing.initialContentSize(
            for: displayedPixelSize,
            maximumContentSize: maximumContentSize
        ), let contentSize = ImageWindowSizing.usableContentSize(
            preferred: preferredContentSize,
            minimum: authoredMinimumContentSize,
            maximum: maximumContentSize
        ) else { return }

        // Regular portraits can open narrower than the welcome window.
        // Respect that initial size while allowing independent edge dragging.
        let minimumContentSize = CGSize(
            width: min(authoredMinimumContentSize.width, contentSize.width),
            height: min(authoredMinimumContentSize.height, contentSize.height)
        )
        let minimumFrameSize = window.frameRect(
            forContentRect: NSRect(origin: .zero, size: minimumContentSize)
        ).size

        let frameSize = window.frameRect(
            forContentRect: NSRect(origin: .zero, size: contentSize)
        ).size
        let center = CGPoint(x: window.frame.midX, y: window.frame.midY)
        let frame = ImageWindowSizing.frame(
            with: frameSize,
            centeredAt: center,
            constrainedTo: screen.visibleFrame
        )
        sizedDocumentURL = documentURL
        sizedDocumentOrientation = orientation
        sizedDocumentPixelSize = imagePixelSize

        // Relax the old minimum before shrinking. Apply a stricter minimum
        // after fitting so it cannot resize the outgoing window on its own.
        let previousMinimum = window.minSize
        window.minSize = CGSize(width: min(previousMinimum.width, minimumFrameSize.width),
                                height: min(previousMinimum.height, minimumFrameSize.height))
        if frame != window.frame { window.setFrame(frame, display: display, animate: false) }
        window.minSize = minimumFrameSize
    }

    private static var currentLocalization: L10n {
        let rawValue = UserDefaults.standard.string(forKey: "luma.language") ?? AppLanguage.automatic.rawValue
        return L10n(language: AppLanguage(rawValue: rawValue) ?? .automatic)
    }

    private static var currentAppearance: AppAppearance {
        let rawValue = UserDefaults.standard.string(forKey: "luma.appearance") ?? AppAppearance.system.rawValue
        return AppAppearance(rawValue: rawValue) ?? .system
    }
}

/// A passive, transparent titlebar brand.  It deliberately has no button or
/// material backing so the application mark and name remain free of a rounded
/// rectangle control treatment.
@MainActor
private final class LumaBrandTitlebarView: NSView {
    private static let size = NSSize(width: 116, height: 30)

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        let mark = NSImageView()
        mark.image = NSImage(named: "LumaLogo")
        mark.imageScaling = .scaleProportionallyUpOrDown
        mark.imageAlignment = .alignCenter
        mark.isEditable = false
        mark.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mark)

        let title = NSTextField(labelWithString: "LumaView")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = .labelColor
        title.isBezeled = false
        title.isBordered = false
        title.drawsBackground = false
        title.lineBreakMode = .byClipping
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)

        // A left titlebar accessory is stretched to the current titlebar height
        // by AppKit. Center subviews in that allocated height rather than using
        // fixed y coordinates, which would visually drop the wordmark on modern
        // taller unified toolbars.
        NSLayoutConstraint.activate([
            mark.leadingAnchor.constraint(equalTo: leadingAnchor),
            mark.centerYAnchor.constraint(equalTo: centerYAnchor),
            mark.widthAnchor.constraint(equalToConstant: 18),
            mark.heightAnchor.constraint(equalToConstant: 18),
            title.leadingAnchor.constraint(equalTo: mark.trailingAnchor, constant: 7),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            title.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])

        setAccessibilityElement(true)
        setAccessibilityLabel("LumaView")
    }

    required init?(coder: NSCoder) { nil }

    override var isOpaque: Bool { false }

    override var intrinsicContentSize: NSSize { Self.size }

    override func draw(_ dirtyRect: NSRect) {
        // Intentionally avoid super: no titlebar control background is painted.
    }
}

@main
struct LumaViewApp: App {
    @NSApplicationDelegateAdaptor(LumaViewAppDelegate.self) private var appDelegate
    @ObservedObject private var windowRegistry = LumaViewWindowRegistry.shared
    @AppStorage("luma.language") private var languageRaw = AppLanguage.automatic.rawValue
    @AppStorage("luma.appearance") private var appearanceRaw = AppAppearance.system.rawValue

    private var language: AppLanguage { AppLanguage(rawValue: languageRaw) ?? .automatic }
    private var l: L10n { L10n(language: language) }
    private var updateChecker: UpdateChecker { windowRegistry.updateChecker }

    var body: some Scene {
        Settings {
            LumaSettingsView(updateChecker: updateChecker)
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(l.text("about.menu")) {
                    appDelegate.showAboutPanel(l: l)
                }
            }

            CommandGroup(replacing: .appTermination) {
                Button(l.text("system.item.quit")) { NSApp.terminate(nil) }
                    .keyboardShortcut(LumaKeyboardShortcut.quit.menuShortcut!)
            }

            CommandGroup(replacing: .newItem) {
                Button(l.text("menu.openImage")) { windowRegistry.perform(.open, localization: l) }
                    .keyboardShortcut(ViewerCommand.open.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.open))
                Button(l.text("menu.openNewWindows")) { windowRegistry.perform(.openInNewWindow, localization: l) }
                    .keyboardShortcut(ViewerCommand.openInNewWindow.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.openInNewWindow))
            }

            // Settings is our only SwiftUI scene; the viewer windows belong to
            // AppKit. Keep this command in SwiftUI so menu rebuilds retain it.
            CommandGroup(after: .toolbar) {
                Toggle(l.text("menu.keepStatusVisible"), isOn: Binding(
                    get: { windowRegistry.activeBrowser?.keepsStatusVisible ?? false },
                    set: { _ in windowRegistry.perform(.toggleStatus, localization: l) }
                ))
                .keyboardShortcut(ViewerCommand.toggleStatus.keyboardShortcut!)
                .disabled(!windowRegistry.canPerform(.toggleStatus))
                Button(l.text(windowRegistry.isFullScreen ? "system.item.exitFullScreen" : "system.item.enterFullScreen")) {
                    windowRegistry.perform(.toggleFullScreen, localization: l)
                }
                .keyboardShortcut(ViewerCommand.toggleFullScreen.keyboardShortcut!)
                .disabled(!windowRegistry.canPerform(.toggleFullScreen))
            }

            CommandMenu(l.text("menu.browse")) {
                Button(l.text("command.previous")) { windowRegistry.perform(.previous, localization: l) }
                    .keyboardShortcut(ViewerCommand.previous.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.previous))
                Button(l.text("command.next")) { windowRegistry.perform(.next, localization: l) }
                    .keyboardShortcut(ViewerCommand.next.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.next))
                if windowRegistry.activeBrowser?.hasMultiplePDFPages == true {
                    Divider()
                    Button(l.text("pdf.previousPage")) { windowRegistry.perform(.previousPage, localization: l) }
                        .keyboardShortcut(ViewerCommand.previousPage.keyboardShortcut!)
                        .disabled(!windowRegistry.canPerform(.previousPage))
                    Button(l.text("pdf.nextPage")) { windowRegistry.perform(.nextPage, localization: l) }
                        .keyboardShortcut(ViewerCommand.nextPage.keyboardShortcut!)
                        .disabled(!windowRegistry.canPerform(.nextPage))
                    Button(l.text("pdf.goToPage")) { windowRegistry.perform(.goToPage, localization: l) }
                        .disabled(!windowRegistry.canPerform(.goToPage))
                }
                Divider()
                Button(l.text("menu.reveal")) { windowRegistry.perform(.revealInFinder, localization: l) }
                    .keyboardShortcut(ViewerCommand.revealInFinder.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.revealInFinder))
                Button(l.text("menu.moveToTrash")) { windowRegistry.perform(.moveToTrash, localization: l) }
                    .disabled(!windowRegistry.canPerform(.moveToTrash))
            }

            // Keep image controls separate from AppKit's standard "View" menu.
            // This avoids a duplicate, differently-localized View entry in the menu bar.
            CommandMenu(l.text("menu.image")) {
                Button(l.text("command.zoomIn")) { windowRegistry.perform(.zoomIn, localization: l) }
                    .keyboardShortcut(ViewerCommand.zoomIn.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.zoomIn))
                Button(l.text("command.zoomOut")) { windowRegistry.perform(.zoomOut, localization: l) }
                    .keyboardShortcut(ViewerCommand.zoomOut.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.zoomOut))
                Button(l.text("command.fit")) { windowRegistry.perform(.fit, localization: l) }
                    .keyboardShortcut(ViewerCommand.fit.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.fit))
                Divider()
                Button(l.text("command.rotateLeft")) { windowRegistry.perform(.rotateLeft, localization: l) }
                    .keyboardShortcut(ViewerCommand.rotateLeft.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.rotateLeft))
                Button(l.text("command.rotateRight")) { windowRegistry.perform(.rotateRight, localization: l) }
                    .keyboardShortcut(ViewerCommand.rotateRight.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.rotateRight))
                Divider()
                Button(l.text("command.showInformation")) { windowRegistry.perform(.showInformation, localization: l) }
                    .keyboardShortcut(ViewerCommand.showInformation.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.showInformation))
            }

            CommandGroup(replacing: .printItem) {
                Button(l.text(windowRegistry.activeBrowser?.isPDF == true ? "pdf.printPage" : "menu.printImage")) { windowRegistry.perform(.print, localization: l) }
                    .keyboardShortcut(ViewerCommand.print.keyboardShortcut!)
                    .disabled(!windowRegistry.canPerform(.print))
            }

            CommandMenu(l.text("app.appearance")) {
                ForEach(AppAppearance.allCases) { option in
                    Button {
                        appearanceRaw = option.rawValue
                    } label: {
                        Text((appearanceRaw == option.rawValue ? "✓  " : "    ") + l.appearanceName(option))
                    }
                }
            }

            CommandMenu(l.text("app.language")) {
                Picker(l.text("app.language"), selection: $languageRaw) {
                    ForEach(AppLanguage.menuOrder) { option in
                        Text(l.languageName(option)).tag(option.rawValue)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            // Preserve macOS Help and its command search; these are extra app links.
            CommandGroup(after: .help) {
                Button(l.text("update.menu.check")) {
                    Task { await updateChecker.checkForUpdate(force: true, announceResult: true) }
                }
                .disabled(updateChecker.isChecking)
                if let update = updateChecker.availableUpdate {
                    Button(l.text("update.menu.available", update.version)) {
                        updateChecker.openDownloadPage()
                    }
                }
                Divider()
                Button(l.text("about.project")) {
                    NSWorkspace.shared.open(LumaViewProjectLinks.repository)
                }
                Button(l.text("about.feedback")) {
                    NSWorkspace.shared.open(LumaViewProjectLinks.issues)
                }
            }
        }
    }
}
