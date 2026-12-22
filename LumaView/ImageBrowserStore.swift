import AppKit
import Combine
import UniformTypeIdentifiers

/// The only rotations offered by LumaView. Keeping the state discrete avoids
/// floating-point bounds calculations and makes the displayed dimensions
/// deterministic after a complete rotation cycle.
enum QuarterTurn: Int, CaseIterable, Sendable {
    case zero
    case clockwise
    case upsideDown
    case counterClockwise

    var degrees: Double { Double(rawValue * 90) }
    var swapsAxes: Bool { self == .clockwise || self == .counterClockwise }

    func rotated(by degrees: Double) -> QuarterTurn {
        guard degrees.isFinite else { return self }
        // Reduce before converting to Int: a finite Double can still exceed
        // Int's range, or overflow when its quarter turns are multiplied by 90.
        let remainder = degrees.truncatingRemainder(dividingBy: 360)
        let steps = Int((remainder / 90).rounded())
        guard abs(remainder - Double(steps * 90)) < 0.001 else { return self }
        let raw = (rawValue + steps % 4 + 4) % 4
        return QuarterTurn(rawValue: raw) ?? self
    }
}

/// One geometry contract for the image view and the document window. The
/// source dimensions stay in their decoded orientation; only the display
/// bounds swap for a quarter turn. That leaves no second trigonometric or
/// aspect-ratio implementation that can drift from the canvas.
enum ViewerGeometry {
    struct CanvasLayout: Equatable {
        let unrotatedImageSize: CGSize
        let displayedImageSize: CGSize
        let canvasSize: CGSize
    }

    static func isElongated(_ size: CGSize) -> Bool {
        guard let size = validatedSize(size) else { return false }
        return max(size.width, size.height) / min(size.width, size.height) >= 4
    }

    static func displayedSize(for imageSize: CGSize, rotation: QuarterTurn) -> CGSize? {
        guard imageSize.width > 0, imageSize.height > 0,
              imageSize.width.isFinite, imageSize.height.isFinite else { return nil }
        return rotation.swapsAxes
            ? CGSize(width: imageSize.height, height: imageSize.width)
            : imageSize
    }

    /// ImageIO-backed NSImages normally report a point size, but a CGImage
    /// representation is authoritative when that value is zero. Centralising
    /// this fallback prevents a zero-sized SwiftUI frame on decoded images.
    static func decodedSize(for image: NSImage) -> CGSize? {
        if let size = validatedSize(image.size) {
            return size
        }
        let width = image.representations.map(\.pixelsWide).max() ?? 0
        let height = image.representations.map(\.pixelsHigh).max() ?? 0
        return validatedSize(CGSize(width: width, height: height))
    }

    /// Lays out the complete image at fit zoom, then grows only the scrollable
    /// canvas when a person zooms in. At fit zoom the displayed image and
    /// canvas have the same dimensions whenever the owning window uses this
    /// contract's display bounds.
    static func canvasLayout(
        imageSize: CGSize,
        viewportSize: CGSize,
        rotation: QuarterTurn,
        zoom: CGFloat
    ) -> CanvasLayout? {
        guard let displayedSourceSize = displayedSize(for: imageSize, rotation: rotation),
              let viewport = validatedSize(viewportSize) else { return nil }

        let fitScale = min(
            viewport.width / displayedSourceSize.width,
            viewport.height / displayedSourceSize.height
        )
        guard fitScale.isFinite, fitScale > 0 else { return nil }

        let clampedZoom = min(max(zoom, 0.15), 12)
        let unrotatedImageSize = CGSize(
            width: imageSize.width * fitScale * clampedZoom,
            height: imageSize.height * fitScale * clampedZoom
        )
        guard let displayedImageSize = displayedSize(for: unrotatedImageSize, rotation: rotation) else {
            return nil
        }
        return CanvasLayout(
            unrotatedImageSize: unrotatedImageSize,
            displayedImageSize: displayedImageSize,
            canvasSize: CGSize(
                width: max(viewport.width, displayedImageSize.width),
                height: max(viewport.height, displayedImageSize.height)
            )
        )
    }

    private static func validatedSize(_ size: CGSize) -> CGSize? {
        guard size.width > 0, size.height > 0,
              size.width.isFinite, size.height.isFinite else { return nil }
        return size
    }
}

struct ImageFile: Identifiable, Hashable, Sendable {
    let url: URL
    let name: String

    fileprivate init(url: URL, resolvingSymlinks: Bool = true) {
        let standardized = url.standardizedFileURL
        self.url = resolvingSymlinks ? standardized.resolvingSymlinksInPath() : standardized
        name = self.url.lastPathComponent
    }

    var id: URL { url }
    var fileExtension: String { url.pathExtension.uppercased() }

    // The UTType test covers every format the installed macOS can decode. The extension
    // fallback makes files such as WebP and RAW visible when their metadata is incomplete.
    static let commonExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "tif", "tiff", "heic", "heif", "webp",
        "bmp", "ico", "icns", "avif", "jxl", "jp2", "j2k", "pdf", "dng", "raw",
        "cr2", "nef", "arw", "orf", "rw2", "sketch"
    ]

    static func canOpen(_ url: URL) -> Bool {
        // A Sketch document can be a package rather than a regular file. Its rendered
        // page preview is handled by SketchPreviewExtractor in ImagePipeline.
        if url.pathExtension.lowercased() == "sketch" {
            return FileManager.default.fileExists(atPath: url.path)
        }
        let values = try? url.resourceValues(forKeys: [.contentTypeKey, .isRegularFileKey])
        guard values?.isRegularFile == true else { return false }
        if values?.contentType?.conforms(to: .image) == true { return true }
        return commonExtensions.contains(url.pathExtension.lowercased())
    }

}

enum DocumentFileAccess {
    private static let trashQueue = DispatchQueue(label: "com.lumaview.trash", qos: .userInitiated)
    private static let probes: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.lumaview.file-probe"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = 2
        return queue
    }()

    static func probe<T: Sendable>(or fallback: T,
                                  _ work: @escaping @Sendable (ImageCancellationProbe) -> T) async -> T {
        let validity = FileOperationValidity()
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                probes.addOperation {
                    guard validity.isValid else { return continuation.resume(returning: fallback) }
                    continuation.resume(returning: work { !validity.isValid })
                }
            }
        }, onCancel: {
            validity.invalidate()
        })
    }

    enum TrashResult: Sendable {
        case cancelled
        case moved(URL?)
    }

    static func trash(_ selection: TrashSelection, isValid: @escaping ImageCancellationProbe) async throws -> TrashResult {
        try await withCheckedThrowingContinuation { continuation in
            trashQueue.async {
                do {
                    guard isValid() else { return continuation.resume(returning: .cancelled) }
                    let fingerprint = try ImageMemoryCache.observedFingerprint(for: selection.url)
                    guard fingerprint == selection.fingerprint else { throw TrashSelectionChanged() }
                    guard isValid() else { return continuation.resume(returning: .cancelled) }
                    // macOS provides a path-based Trash operation. Keep the identity
                    // check immediately adjacent and never fall back to deleting.
                    var location: NSURL?
                    try FileManager.default.trashItem(at: selection.url, resultingItemURL: &location)
                    continuation.resume(returning: .moved(location as URL?))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

struct TrashSelection: Equatable, Sendable {
    let url: URL
    let generation: Int
    let fingerprint: String
}

struct TrashSelectionChanged: Error {}

private final class FileOperationValidity: @unchecked Sendable {
    private let lock = NSLock()
    private var valid = true

    var isValid: Bool {
        lock.lock()
        defer { lock.unlock() }
        return valid
    }

    func invalidate() {
        lock.lock()
        valid = false
        lock.unlock()
    }
}

enum DocumentOpenTarget: Sendable {
    case file(URL)
    case folder(URL)

    static func inspect(_ url: URL, allowsFolders: Bool) -> DocumentOpenTarget? {
        guard url.isFileURL else { return nil }
        let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
        if allowsFolders, canonical.pathExtension.lowercased() != "sketch",
           (try? canonical.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            return .folder(canonical)
        }
        return ImageFile.canOpen(canonical) ? .file(canonical) : nil
    }
}

/// Shares an in-flight index between document windows that point at the same
/// folder and limits unrelated folder scans to two. Each window receives a
/// cancellable lease: when its last consumer leaves, an old scan is stopped
/// instead of continuing to occupy an I/O lane in the background.
actor FolderIndexCoordinator {
    static let shared = FolderIndexCoordinator()

    private struct InFlight {
        let id: UUID
        let task: Task<Result<[ImageFile], Error>, Never>
        var subscribers: Set<UUID>
        var mayStoreSnapshot = true
    }

    private struct Snapshot: Sendable {
        let files: [ImageFile]
        let revision: String
        let expiresAt: TimeInterval
    }

    private var inFlight: [URL: InFlight] = [:]
    private var snapshots: [URL: Snapshot] = [:]
    private var availableSlots = 2

    func files(in folder: URL) async -> Result<[ImageFile], Error> {
        // The open-file probe already resolved the directory path.
        let canonicalURL = folder.standardizedFileURL
        let subscriber = UUID()
        return await withTaskCancellationHandler(
            operation: {
                await self.join(canonicalURL, subscriber: subscriber)
            },
            onCancel: {
                Task { await self.leave(canonicalURL, subscriber: subscriber) }
            }
        )
    }

    func invalidate(_ folder: URL) {
        snapshots.removeValue(forKey: folder)
        inFlight[folder]?.mayStoreSnapshot = false
    }

    private func join(_ canonicalURL: URL, subscriber: UUID) async -> Result<[ImageFile], Error> {
        guard !Task.isCancelled else { return .failure(CancellationError()) }
        let task: Task<Result<[ImageFile], Error>, Never>
        if var existing = inFlight[canonicalURL], !existing.task.isCancelled {
            existing.subscribers.insert(subscriber)
            inFlight[canonicalURL] = existing
            task = existing.task
        } else {
            // `withTaskCancellationHandler` releases a lease from a tiny
            // follow-up task. A new window can arrive in that interval, after
            // the old task has been cancelled but before its entry is removed.
            // Never attach it to the cancelled task: it needs a fresh index.
            let id = UUID()
            task = makeScanTask(for: canonicalURL, id: id, previous: snapshots[canonicalURL])
            inFlight[canonicalURL] = InFlight(id: id, task: task, subscribers: [subscriber])
        }

        let result = await task.value
        leave(canonicalURL, subscriber: subscriber)
        return result
    }

    private func leave(_ canonicalURL: URL, subscriber: UUID) {
        guard var active = inFlight[canonicalURL] else { return }
        guard active.subscribers.remove(subscriber) != nil else { return }
        guard active.subscribers.isEmpty else {
            inFlight[canonicalURL] = active
            return
        }
        // Cancellation propagates to the enumerator through Task.isCancelled.
        active.task.cancel()
        inFlight.removeValue(forKey: canonicalURL)
    }

    private func makeScanTask(for canonicalURL: URL, id: UUID,
                              previous: Snapshot?) -> Task<Result<[ImageFile], Error>, Never> {
        let coordinator = self
        return Task.detached(priority: .utility) {
            guard await coordinator.acquireSlot() else {
                return .failure(CancellationError())
            }
            let result: Result<[ImageFile], Error>
            let revision = try? ImageMemoryCache.observedFingerprint(for: canonicalURL)
            if Task.isCancelled {
                result = .failure(CancellationError())
            } else if let previous, previous.expiresAt > ProcessInfo.processInfo.systemUptime,
                      previous.revision == revision {
                result = .success(previous.files)
            } else {
                result = ImageBrowserStore.scanFolder(canonicalURL, isCancelled: { Task.isCancelled })
                if !Task.isCancelled, let revision, case .success(let files) = result, files.count <= 2_048,
                   (try? ImageMemoryCache.observedFingerprint(for: canonicalURL)) == revision {
                    await coordinator.remember(files, for: canonicalURL, id: id, revision: revision)
                }
            }
            await coordinator.releaseSlot()
            return result
        }
    }

    private func remember(_ files: [ImageFile], for url: URL, id: UUID, revision: String) {
        guard let scan = inFlight[url], scan.id == id, scan.mayStoreSnapshot else { return }
        let now = ProcessInfo.processInfo.systemUptime
        snapshots = snapshots.filter { $0.value.expiresAt > now }
        snapshots[url] = Snapshot(files: files, revision: revision, expiresAt: now + 5)
        if snapshots.count > 8, let oldest = snapshots.min(by: { $0.value.expiresAt < $1.value.expiresAt }) {
            snapshots.removeValue(forKey: oldest.key)
        }
    }

    /// A polling semaphore is deliberate here: unlike a continuation queue it
    /// immediately observes cancellation while waiting behind two old scans.
    private func acquireSlot() async -> Bool {
        while availableSlots == 0 {
            guard !Task.isCancelled else { return false }
            try? await Task.sleep(nanoseconds: 15_000_000)
        }
        guard !Task.isCancelled else { return false }
        availableSlots -= 1
        return true
    }

    private func releaseSlot() {
        availableSlots = min(availableSlots + 1, 2)
    }
}

/// Header dimensions are shared by every window, but are only read from a
/// background task. Storing them by the versioned image cache key makes arrow
/// navigation avoid repeating filesystem metadata work for an unchanged file.
// Every mutable cache field is accessed under `lock`; metadata is value-only.
final class ImageMetadataCache: @unchecked Sendable {
    static let shared = ImageMetadataCache()

    private struct Entry {
        let metadata: ImageDocumentMetadata
        var lastAccess: UInt64
    }

    private let lock = NSLock()
    private let countLimit = 1_024
    private var entries: [String: Entry] = [:]
    private var accessCounter: UInt64 = 0

    var entryCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.count
    }

    func clear() {
        lock.lock()
        entries.removeAll(keepingCapacity: false)
        accessCounter = 0
        lock.unlock()
    }

    func pixelSize(for url: URL, isCancelled: @escaping @Sendable () -> Bool = { false }) -> CGSize? {
        metadata(for: url, isCancelled: isCancelled)?.pixelSize
    }

    func metadata(for url: URL, pageIndex: Int = 0, isCancelled: @escaping @Sendable () -> Bool = { false }) -> ImageDocumentMetadata? {
        let stringKey = "\(ImageMemoryCache.cacheKey(for: url))#page:\(pageIndex)"
        lock.lock()
        if var cached = entries[stringKey] {
            accessCounter &+= 1
            cached.lastAccess = accessCounter
            entries[stringKey] = cached
            lock.unlock()
            return cached.metadata
        }
        lock.unlock()

        guard !isCancelled(), let metadata = ImageDecoder.documentMetadata(for: url, pageIndex: pageIndex, isCancelled: isCancelled), !isCancelled() else {
            return nil
        }

        lock.lock()
        accessCounter &+= 1
        entries[stringKey] = Entry(metadata: metadata, lastAccess: accessCounter)
        while entries.count > countLimit,
              let oldest = entries.min(by: { $0.value.lastAccess < $1.value.lastAccess }) {
            entries.removeValue(forKey: oldest.key)
        }
        lock.unlock()
        return metadata
    }
}

/// Keep app-owned feedback semantic until it is displayed. A language change
/// must not require repeating I/O or clearing an existing warning.
enum ImageBrowserStatus: String, CaseIterable, Sendable {
    case unsupportedFormat = "error.unsupportedFormat"
    case emptyFolder = "error.emptyFolder"
    case noPrintSelection = "error.noPrintSelection"
    case preparingPrint = "status.preparingPrint"
    case printPreparationFailed = "error.printPreparation"
    case previewUnavailable = "canvas.noPreview"
}

/// Window-local reading positions, not rendered pages. Only nonzero positions
/// need storage; the least recently visited document is evicted at the limit.
struct PDFReadingHistory {
    static let capacity = 128
    private var positions: [URL: Int] = [:]
    private var recentURLs: [URL] = []

    mutating func pageIndex(for url: URL) -> Int {
        guard let index = positions[url] else { return 0 }
        touch(url)
        return index
    }

    mutating func remember(pageIndex: Int, for url: URL) {
        guard pageIndex > 0 else {
            positions.removeValue(forKey: url)
            recentURLs.removeAll { $0 == url }
            return
        }
        positions[url] = pageIndex
        touch(url)
        if recentURLs.count > Self.capacity {
            positions.removeValue(forKey: recentURLs.removeFirst())
        }
    }

    private mutating func touch(_ url: URL) {
        recentURLs.removeAll { $0 == url }
        recentURLs.append(url)
    }
}

/// Shared across windows; monotonic time avoids clock changes bypassing the guard.
@MainActor
final class TrashCooldown {
    static let shared = TrashCooldown()
    static let interval: TimeInterval = 0.8
    private let now: () -> TimeInterval
    private var lastRemoval: TimeInterval?
    private var isMoving = false

    init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) { self.now = now }
    func begin() -> Bool {
        guard !isMoving, lastRemoval.map({ now() - $0 >= Self.interval }) ?? true else { return false }
        isMoving = true
        return true
    }

    func finish(moved: Bool) {
        if moved { lastRemoval = now() }
        isMoving = false
    }
}

@MainActor
final class ImageBrowserStore: ObservableObject {
    @Published private(set) var folderURL: URL?
    @Published private(set) var files: [ImageFile] = []
    @Published private(set) var selectedIndex: Int?
    @Published private(set) var originalPixelSize: CGSize?
    /// Identifies a completed size read, including files without usable dimensions.
    @Published private(set) var sizeReadGeneration: Int?
    /// Reopening an edited file is a new selection even when its URL is unchanged.
    @Published private(set) var selectionGeneration = 0
    private(set) var isSequentialSelection = false
    @Published private(set) var pdfPageIndex = 0
    @Published private(set) var pdfPageCount = 0
    @Published var zoom: CGFloat = 1
    @Published var keepsStatusVisible = false
    @Published private(set) var quarterTurn: QuarterTurn = .zero
    /// A post-mutation invalidation token for the canvas. `Published` sends
    /// `objectWillChange` before it stores a new value; that is suitable for
    /// simple controls, but a right-angle transform must never render against
    /// the previous orientation while AppKit has already resized its window.
    /// This revision is incremented only after `quarterTurn` is assigned and
    /// followed by an explicit post-assignment change notification.
    @Published private(set) var canvasPresentationRevision: UInt64 = 0
    @Published var status: ImageBrowserStatus?
    @Published private(set) var folderScanErrorMessage: String?
    @Published private(set) var imageLoadFailed = false
    @Published private(set) var previewFailure: ImagePreviewFailure?
    @Published private(set) var isScanning = false
    @Published private(set) var isPreparingPrint = false
    /// A minimised or occluded AppKit window should not pin a full-resolution
    /// SwiftUI canvas. Its selected file and navigation state stay available.
    @Published private(set) var isCanvasRenderingSuspended = false
    private var scanGeneration = 0
    // The current file is rendered before its containing directory has been
    // indexed. Keep directions in order so a key pressed at a folder boundary
    // cannot cancel the next valid step in the opposite direction.
    private static let pendingNavigationRunLimit = 512
    private var pendingNavigationRuns: [Int] = []
    private var folderScanTask: Task<Void, Never>?
    private var folderRefreshTask: Task<Void, Never>?
    private var nextFolderRefresh: TimeInterval = 0
    private var documentOpenTask: Task<Void, Never>?
    private(set) var documentOpenRevision: UInt64 = 0
    private var pixelSizeTask: Task<Void, Never>?
    private var metadataOperation: Operation?
    private var navigationPrefetchTask: Task<Void, Never>?
    private var navigationPrefetchOperations: [Operation] = []
    private var displayPrefetchTask: Task<Void, Never>?
    private var renderBucket: Int?
    private enum NavigationIntent {
        case file(Int)
        case page(Int)
    }
    private var navigationIntent: NavigationIntent?
    private var printPreparationOperation: Operation?
    private var pdfReadingHistory = PDFReadingHistory()
    private static let fileTrashed = Notification.Name("com.lumaview.fileTrashed")
    private var trashObserver: AnyCancellable?
    private var removedDuringScan: Set<URL> = []
    private let trashCooldown: TrashCooldown
    private var displayedTrashSelection: TrashSelection?
    private var trashOperationValidity: FileOperationValidity?

    init(trashCooldown: TrashCooldown? = nil) {
        self.trashCooldown = trashCooldown ?? .shared
        // All stores and trash operations run on the main actor. Notify other
        // windows too, so none keeps browsing a file that this app just removed.
        trashObserver = NotificationCenter.default.publisher(for: Self.fileTrashed).sink { [weak self] note in
            guard let url = note.object as? URL else { return }
            self?.removeTrashedFile(url)
        }
    }

    deinit {
        trashOperationValidity?.invalidate()
        documentOpenTask?.cancel()
        folderScanTask?.cancel()
        folderRefreshTask?.cancel()
        pixelSizeTask?.cancel()
        metadataOperation?.cancel()
        navigationPrefetchTask?.cancel()
        displayPrefetchTask?.cancel()
        navigationPrefetchOperations.forEach { $0.cancel() }
        printPreparationOperation?.cancel()
    }

    var selectedFile: ImageFile? {
        guard let selectedIndex, files.indices.contains(selectedIndex) else { return nil }
        return files[selectedIndex]
    }

    var selectedURL: URL? { selectedFile?.url }
    var canMoveToTrash: Bool { trashSelection != nil }
    var trashSelection: TrashSelection? {
        guard !isScanning, let displayedTrashSelection,
              displayedTrashSelection.generation == selectionGeneration,
              displayedTrashSelection.url == selectedURL else { return nil }
        return displayedTrashSelection
    }

    func reportDisplayedFingerprint(_ fingerprint: String?) {
        guard let fingerprint, let url = selectedURL else {
            displayedTrashSelection = nil
            return
        }
        displayedTrashSelection = TrashSelection(url: url, generation: selectionGeneration, fingerprint: fingerprint)
    }
    var isPDF: Bool { selectedURL?.pathExtension.lowercased() == "pdf" }
    var hasMultiplePDFPages: Bool { isPDF && pdfPageCount > 1 }
    var hasPreviousPage: Bool { isPDF && pdfPageIndex > 0 }
    var hasNextPage: Bool { isPDF && pdfPageIndex + 1 < pdfPageCount }
    var hasPrevious: Bool { (selectedIndex ?? 0) > 0 }
    var hasNext: Bool {
        guard let selectedIndex else { return false }
        return selectedIndex < files.index(before: files.endIndex)
    }

    var positionText: String {
        guard let selectedIndex else { return "—" }
        return "\(selectedIndex + 1) / \(files.count)"
    }

    var windowTitle: String { selectedFile?.name ?? "LumaView" }

    // Rendering, folder discovery and printing finish independently. A successful
    // decode must not erase an unreadable-folder warning or print progress.
    func displayStatusMessage(_ l: L10n) -> String? {
        if let status {
            return l.text(status.rawValue)
        }
        if let previewFailure { return l.text(previewFailure.rawValue) }
        if imageLoadFailed { return l.text("canvas.noPreview") }
        // File-system diagnostics are supplied by macOS in its system language.
        return folderScanErrorMessage
    }

    func statusAccessibilityLabel(_ l: L10n) -> String {
        let position = hasMultiplePDFPages ? l.text("pdf.pagePosition", pdfPageIndex + 1, pdfPageCount) : folderPosition(l)
        let parts = [selectedFile?.name, selectedFile == nil ? nil : position, displayStatusMessage(l)]
            .compactMap { $0 }
        return parts.isEmpty ? "LumaView" : parts.joined(separator: ", ")
    }

    func folderPosition(_ l: L10n) -> String {
        isScanning ? l.text("status.indexingFolder") : positionText
    }

    func reportImageLoadResult(isAvailable: Bool, failure: ImagePreviewFailure? = nil) {
        previewFailure = isAvailable ? nil : (failure ?? .cannotDecode)
        imageLoadFailed = !isAvailable
    }

    func chooseImage(_ l: L10n) {
        if let url = Self.chooseImageURLs(l, multiple: false, directory: folderURL).first { requestOpen(url) }
    }

    func requestOpen(_ url: URL) {
        invalidateDocumentOpen()
        let revision = documentOpenRevision
        let generation = selectionGeneration
        documentOpenTask = Task { [weak self] in
            let target = await DocumentFileAccess.probe(or: nil as DocumentOpenTarget?) { _ in
                DocumentOpenTarget.inspect(url, allowsFolders: true)
            }
            guard !Task.isCancelled, let self, self.documentOpenRevision == revision else { return }
            self.documentOpenTask = nil
            guard self.selectionGeneration == generation else { return }
            self.openPrepared(target)
        }
    }

    func openPrepared(_ target: DocumentOpenTarget?) {
        invalidateDocumentOpen()
        switch target {
        case .file(let canonicalURL):
            openCanonicalFolder(canonicalURL.deletingLastPathComponent(), selecting: canonicalURL)
        case .folder(let canonicalURL):
            openCanonicalFolder(canonicalURL, selecting: nil)
        case nil:
            status = .unsupportedFormat
        }
    }

    private func invalidateDocumentOpen() {
        trashOperationValidity?.invalidate()
        documentOpenTask?.cancel()
        documentOpenTask = nil
        documentOpenRevision &+= 1
    }

    static func chooseImageURLs(_ l: L10n, multiple: Bool, directory: URL? = nil) -> [URL] {
        let panel = NSOpenPanel()
        panel.title = l.text(multiple ? "menu.openNewWindowsTitle" : "dialog.openImage.title")
        panel.allowsMultipleSelection = multiple
        var supportedTypes: [UTType] = [
            .image,
            .pdf,
            UTType(importedAs: "com.lumaview.sketch-document")
        ]
        for extensionName in ["webp", "avif", "jxl", "sketch"] {
            if let type = UTType(filenameExtension: extensionName) {
                supportedTypes.append(type)
            }
        }
        panel.allowedContentTypes = supportedTypes
        // Setting the content types can update these flags on macOS 27 and later.
        panel.canChooseFiles = true
        panel.canChooseDirectories = !multiple
        panel.allowsOtherFileTypes = false
        if let directory { panel.directoryURL = directory }
        panel.prompt = l.text("dialog.openImage.action")
        return panel.runModal() == .OK ? panel.urls : []
    }

    func open(file url: URL) {
        openPrepared(DocumentOpenTarget.inspect(url, allowsFolders: false))
    }

    /// Synchronous entry point for the core tests and command-line harness.
    func open(url: URL) {
        openPrepared(DocumentOpenTarget.inspect(url, allowsFolders: true))
    }

    func open(
        folder url: URL,
        selecting preferredURL: URL?
    ) {
        let canonicalURL = url.standardizedFileURL.resolvingSymlinksInPath()
        invalidateDocumentOpen()
        openCanonicalFolder(canonicalURL, selecting: preferredURL)
    }

    private func openCanonicalFolder(_ canonicalURL: URL, selecting preferredURL: URL?) {
        navigationIntent = nil
        renderBucket = nil
        folderURL = canonicalURL
        isScanning = true
        removedDuringScan.removeAll(keepingCapacity: false)
        status = nil
        folderScanErrorMessage = nil
        imageLoadFailed = false
        previewFailure = nil
        folderScanTask?.cancel()
        folderRefreshTask?.cancel()
        folderRefreshTask = nil
        cancelNavigationPrefetches()
        scanGeneration += 1
        pendingNavigationRuns.removeAll()
        let generation = scanGeneration

        // A file opened from Finder is visible immediately. Building the folder
        // index is a separate, cancellable task that later enables previous/next
        // navigation instead of holding the first render hostage to a huge folder.
        if let preferredURL {
            let selected = ImageFile(url: preferredURL, resolvingSymlinks: false)
            files = [selected]
            selectedIndex = nil
            select(index: 0)
        } else {
            pixelSizeTask?.cancel()
            metadataOperation?.cancel()
            printPreparationOperation?.cancel()
            printPreparationOperation = nil
            isPreparingPrint = false
            files = []
            selectedIndex = nil
            originalPixelSize = nil
            pdfPageIndex = 0
            pdfPageCount = 0
            selectionGeneration += 1
            resetViewport()
        }

        folderScanTask = Task { [weak self] in
            let result = await FolderIndexCoordinator.shared.files(in: canonicalURL)
            guard !Task.isCancelled,
                  let self,
                  generation == self.scanGeneration else { return }
            self.finishFolderScan(
                result,
                preferredURL: preferredURL
            )
        }
    }

    nonisolated static func scanFolder(_ url: URL) -> Result<[ImageFile], Error> {
        scanFolder(url, isCancelled: { false })
    }

    /// Enumerate only immediate children and observe cancellation between items.
    /// `contentsOfDirectory` first materialises every child, which delayed the
    /// first photo and kept stale scans running after another file was chosen.
    nonisolated static func scanFolder(
        _ url: URL,
        isCancelled: @escaping @Sendable () -> Bool
    ) -> Result<[ImageFile], Error> {
        guard !isCancelled() else { return .failure(CancellationError()) }
        let canonicalURL = url.standardizedFileURL.resolvingSymlinksInPath()
        do {
            guard try canonicalURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                return .failure(POSIXError(.ENOTDIR))
            }
        } catch {
            return .failure(error)
        }
        guard !isCancelled() else { return .failure(CancellationError()) }
        var enumerationError: Error?
        guard let enumerator = FileManager.default.enumerator(
            at: canonicalURL,
            includingPropertiesForKeys: [.isRegularFileKey, .contentTypeKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants, .skipsSubdirectoryDescendants],
            errorHandler: { _, error in
                enumerationError = error
                return false
            }
        ) else {
            return .failure(enumerationError ?? CocoaError(.fileReadUnknown))
        }

        var files: [ImageFile] = []
        while !isCancelled() {
            // A synchronous filesystem call may still wait for macOS (for
            // example a privacy prompt); cancellation is observed on return.
            guard let candidate = enumerator.nextObject() as? URL else { break }
            if isCancelled() { return .failure(CancellationError()) }
            if ImageFile.canOpen(candidate) {
                // The enumerator already uses a resolved parent path. Only a
                // possible link at the final component needs another resolution.
                let isNonLink = (try? candidate.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == false
                files.append(ImageFile(url: candidate, resolvingSymlinks: !isNonLink))
            }
        }
        if isCancelled() { return .failure(CancellationError()) }
        if let enumerationError { return .failure(enumerationError) }
        guard sortFilesNaturally(&files, isCancelled: isCancelled) else {
            return .failure(CancellationError())
        }
        return .success(files)
    }

    /// Folder navigation needs a complete, naturally ordered index, but the
    /// standard library sort cannot observe cancellation after it has started.
    /// This merge sort holds one temporary array and checks cancellation between
    /// runs, so an obsolete huge-directory scan yields promptly.
    nonisolated private static func sortFilesNaturally(
        _ files: inout [ImageFile],
        isCancelled: @escaping @Sendable () -> Bool
    ) -> Bool {
        guard files.count > 1 else { return !isCancelled() }
        var scratch = files
        var runLength = 1
        var sourceIsFiles = true
        while runLength < files.count {
            guard !isCancelled() else { return false }
            let completed: Bool
            if sourceIsFiles {
                completed = mergeNaturalRuns(from: files, into: &scratch, runLength: runLength, isCancelled: isCancelled)
            } else {
                completed = mergeNaturalRuns(from: scratch, into: &files, runLength: runLength, isCancelled: isCancelled)
            }
            guard completed else { return false }
            sourceIsFiles.toggle()
            runLength = min(runLength * 2, files.count)
        }
        if !sourceIsFiles { files = scratch }
        return !isCancelled()
    }

    nonisolated private static func mergeNaturalRuns(
        from source: [ImageFile],
        into destination: inout [ImageFile],
        runLength: Int,
        isCancelled: @escaping @Sendable () -> Bool
    ) -> Bool {
        var start = 0
        var comparisons = 0
        while start < source.count {
            if isCancelled() { return false }
            let middle = min(start + runLength, source.count)
            let end = min(middle + runLength, source.count)
            var left = start
            var right = middle
            var output = start
            while left < middle && right < end {
                comparisons += 1
                if comparisons & 0xFF == 0, isCancelled() { return false }
                if source[left].name.localizedStandardCompare(source[right].name) != .orderedDescending {
                    destination[output] = source[left]
                    left += 1
                } else {
                    destination[output] = source[right]
                    right += 1
                }
                output += 1
            }
            while left < middle {
                destination[output] = source[left]
                left += 1
                output += 1
            }
            while right < end {
                destination[output] = source[right]
                right += 1
                output += 1
            }
            start = end
        }
        return !isCancelled()
    }

    func select(index: Int, sequential: Bool = false) {
        guard files.indices.contains(index) else { return }
        selectedIndex = index
        pdfPageIndex = isPDF ? pdfReadingHistory.pageIndex(for: files[index].url) : 0
        pdfPageCount = 0
        loadSelectedPage(sequential: sequential)
        prefetchNavigationNeighbours(around: index)
    }

    func previousPage() { if hasPreviousPage { selectPDFPage(pdfPageIndex - 1) } }
    func nextPage() { if hasNextPage { selectPDFPage(pdfPageIndex + 1) } }

    func selectPDFPage(_ index: Int) {
        guard isPDF, (0..<pdfPageCount).contains(index), index != pdfPageIndex else { return }
        navigationIntent = .page(index > pdfPageIndex ? 1 : -1)
        pdfPageIndex = index
        // Record synchronously: switching files before metadata finishes must
        // still restore the most recently requested page.
        if let url = selectedURL {
            pdfReadingHistory.remember(pageIndex: index, for: url)
        }
        loadSelectedPage(preserveViewport: true, sequential: true)
        scheduleDisplayPrefetch()
    }

    private func loadSelectedPage(preserveViewport: Bool = false, sequential: Bool) {
        guard let url = selectedURL else { return }
        trashOperationValidity?.invalidate()
        // A print decode belongs to the selected document. Switching images must not
        // later present a print panel for the image the user has already left.
        printPreparationOperation?.cancel()
        printPreparationOperation = nil
        isPreparingPrint = false
        originalPixelSize = nil
        if !preserveViewport { resetViewport() }
        status = nil
        imageLoadFailed = false
        previewFailure = nil
        isSequentialSelection = sequential
        selectionGeneration += 1
        let generation = selectionGeneration
        let pageIndex = pdfPageIndex

        // Replace, rather than merely ignore, stale header reads. This keeps a
        // held arrow key from enqueuing thousands of user-initiated ImageIO or
        // Sketch metadata operations across multiple windows.
        pixelSizeTask?.cancel()
        metadataOperation?.cancel()
        pixelSizeTask = Task { [weak self] in
            guard !Task.isCancelled, let self else { return }
            let operation = BlockOperation()
            operation.qualityOfService = .userInitiated
            let cancellation = ImageOperationCancellation(operation)
            operation.addExecutionBlock { [weak self, weak operation] in
                guard let operation, operation.isCancelled == false else { return }
                let metadata = ImageMetadataCache.shared.metadata(for: url, pageIndex: pageIndex, isCancelled: {
                    cancellation.isCancelled
                })
                guard operation.isCancelled == false else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self,
                          self.metadataOperation === operation,
                          generation == self.selectionGeneration,
                          self.selectedURL == url else { return }
                    self.metadataOperation = nil
                    self.pdfPageCount = self.isPDF ? (metadata?.pageCount ?? self.pdfPageCount) : 0
                    // A document may have lost pages since it was last read.
                    // Restart the normal selection pipeline so rendering, size,
                    // inspector and print all receive the corrected generation.
                    if self.isPDF, let metadata, metadata.pageCount > 0,
                       self.pdfPageIndex >= metadata.pageCount {
                        self.selectPDFPage(metadata.pageCount - 1)
                        return
                    }
                    self.originalPixelSize = metadata?.pixelSize
                    self.sizeReadGeneration = generation
                }
            }
            self.metadataOperation = operation
            ImageDecodeQueue.metadata.addOperation(operation)
        }
    }

    func previous() { navigate(by: -1) }

    func next() { navigate(by: 1) }

    func zoomIn() { zoom = min(zoom * 1.25, 12) }
    func zoomOut() { zoom = max(zoom / 1.25, 0.15) }
    func fitImage() { zoom = 1 }

    func rotate(by degrees: Double) {
        let nextTurn = quarterTurn.rotated(by: degrees)
        guard nextTurn != quarterTurn else { return }
        quarterTurn = nextTurn
        invalidateCanvasPresentation()
    }

    func resetViewport() {
        let didResetRotation = quarterTurn != .zero
        zoom = 1
        quarterTurn = .zero
        if didResetRotation {
            invalidateCanvasPresentation()
        }
    }

    private func invalidateCanvasPresentation() {
        canvasPresentationRevision &+= 1
        // This notification occurs after both orientation and revision are in
        // storage. It gives SwiftUI a stable snapshot to render, rather than
        // asking a view update started by `Published.willSet` to observe
        // transient old state.
        objectWillChange.send()
    }

    func updateCanvasVisibility(isMiniaturized: Bool, isFullScreen: Bool,
                                isTransitioning: Bool, isOccluded: Bool) {
        // Screen sharing and Spaces can report a full-screen window as occluded
        // even while its pixels are being presented. Keep its current frame;
        // ordinary covered windows and all minimized windows still release it.
        if !isMiniaturized && (isFullScreen || isTransitioning || !isOccluded) {
            resumeCanvasRendering()
        } else {
            suspendCanvasRendering()
        }
    }

    func suspendCanvasRendering() {
        guard !isCanvasRenderingSuspended else { return }
        isCanvasRenderingSuspended = true
        cancelNavigationPrefetches()
    }

    func resumeCanvasRendering() {
        guard isCanvasRenderingSuspended else { return }
        isCanvasRenderingSuspended = false
        if let selectedIndex {
            prefetchNavigationNeighbours(around: selectedIndex)
        }
    }

    /// Closing a window must cancel work immediately, even if an AppKit sheet
    /// or a pending callback still retains its content and therefore this store.
    func cancelPendingWork() {
        invalidateDocumentOpen()
        folderScanTask?.cancel()
        folderScanTask = nil
        folderRefreshTask?.cancel()
        folderRefreshTask = nil
        scanGeneration += 1
        pendingNavigationRuns.removeAll()
        isScanning = false
        pixelSizeTask?.cancel()
        pixelSizeTask = nil
        metadataOperation?.cancel()
        metadataOperation = nil
        cancelNavigationPrefetches()
        printPreparationOperation?.cancel()
        printPreparationOperation = nil
        isPreparingPrint = false
        if status == .preparingPrint { status = nil }
    }

    func revealInFinder() {
        guard let selectedURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([selectedURL])
    }

    @discardableResult
    func moveSelectedFileToTrash(_ selection: TrashSelection) async throws -> URL? {
        guard trashSelection == selection, trashCooldown.begin() else { return nil }
        let validity = FileOperationValidity()
        trashOperationValidity = validity
        var moved = false
        defer {
            trashOperationValidity = nil
            trashCooldown.finish(moved: moved)
        }
        let result = try await DocumentFileAccess.trash(selection, isValid: { validity.isValid })
        guard case .moved(let location) = result else { return nil }
        moved = true
        await FolderIndexCoordinator.shared.invalidate(selection.url.deletingLastPathComponent())
        NotificationCenter.default.post(name: Self.fileTrashed, object: selection.url)
        return location
    }

    private func removeTrashedFile(_ url: URL) {
        if url.deletingLastPathComponent() == folderURL {
            if isScanning { removedDuringScan.insert(url) }
            folderRefreshTask?.cancel()
            folderRefreshTask = nil
            nextFolderRefresh = 0
        }
        guard let index = files.firstIndex(where: { $0.url == url }) else { return }
        let activeURL = selectedURL
        files.removeAll { $0.url == url }
        if activeURL != url {
            selectedIndex = files.firstIndex(where: { $0.url == activeURL })
            if let selectedIndex { prefetchNavigationNeighbours(around: selectedIndex) }
        } else if !files.isEmpty {
            select(index: min(index, files.count - 1))
        } else {
            pixelSizeTask?.cancel()
            metadataOperation?.cancel()
            printPreparationOperation?.cancel()
            printPreparationOperation = nil
            isPreparingPrint = false
            cancelNavigationPrefetches()
            selectedIndex = nil
            originalPixelSize = nil
            pdfPageIndex = 0
            pdfPageCount = 0
            resetViewport()
            status = nil
            previewFailure = nil
            imageLoadFailed = false
            selectionGeneration += 1
        }
    }

    /// There is no sidebar and no persistent thumbnail strip. Instead, retain only the
    /// two likely next destinations as small, memory-bounded bridge frames. It keeps
    /// previous/next navigation perceptibly immediate while the full display-sized decode
    /// remains on its own high-priority queue.
    private func prefetchNavigationNeighbours(around index: Int) {
        cancelNavigationPrefetches()
        guard !isCanvasRenderingSuspended, ImageMemoryCache.shared.allowsPrefetch,
              files.indices.contains(index) else { return }
        scheduleDisplayPrefetch()
        let selectedURL = files[index].url
        let neighbourURLs = [index + 1, index - 1]
            .compactMap { files.indices.contains($0) ? files[$0].url : nil }
            .filter { ImageMemoryCache.shared.hotNavigationPreview(for: $0) == nil }

        // Arrow keys can generate many selections in a single event burst. Waiting a
        // moment for that burst to settle means we enqueue at most one pair of useful
        // prefetches instead of filling an OperationQueue with cancelled stale work.
        navigationPrefetchTask = Task { [weak self, neighbourURLs, selectedURL] in
            try? await Task.sleep(nanoseconds: 90_000_000)
            guard !Task.isCancelled,
                  let self,
                  self.selectedURL == selectedURL,
                  ImageMemoryCache.shared.allowsPrefetch else { return }

            self.navigationPrefetchOperations.removeAll(where: \.isFinished)
            for url in neighbourURLs {
                guard !Task.isCancelled else { return }
                let operation = BlockOperation()
                operation.qualityOfService = .utility
                let cancellation = ImageOperationCancellation(operation)
                operation.addExecutionBlock { [weak operation] in
                    guard operation?.isCancelled == false else { return }
                    autoreleasepool {
                        guard operation?.isCancelled == false else { return }
                        _ = ImageDecoder.navigationPreview(for: url, isCancelled: {
                            cancellation.isCancelled
                        })
                    }
                }
                self.navigationPrefetchOperations.append(operation)
                ImageDecodeQueue.navigationPrefetches.addOperation(operation)
            }
        }
    }

    private func cancelNavigationPrefetches() {
        navigationPrefetchTask?.cancel()
        navigationPrefetchTask = nil
        navigationPrefetchOperations.forEach { $0.cancel() }
        navigationPrefetchOperations.removeAll()
        displayPrefetchTask?.cancel()
        displayPrefetchTask = nil
    }

    func updateRenderBucket(_ pixels: Int, generation: Int) {
        guard generation == selectionGeneration, renderBucket != pixels else { return }
        renderBucket = pixels
        scheduleDisplayPrefetch()
    }

    private func scheduleDisplayPrefetch() {
        displayPrefetchTask?.cancel()
        displayPrefetchTask = nil
        guard !isCanvasRenderingSuspended, ImageMemoryCache.shared.allowsPrefetch,
              let navigationIntent, let index = selectedIndex, let renderBucket else { return }
        let url: URL
        let page: Int
        switch navigationIntent {
        case .file(let offset):
            let next = index + offset
            guard files.indices.contains(next) else { return }
            url = files[next].url
            page = url.pathExtension.lowercased() == "pdf" ? pdfReadingHistory.pageIndex(for: url) : 0
        case .page(let offset):
            let next = pdfPageIndex + offset
            guard (0..<pdfPageCount).contains(next), let selectedURL else { return }
            url = selectedURL
            page = next
        }
        let generation = selectionGeneration
        let request = ImageRenderRequest(url: url, maxPixelSize: renderBucket,
                                         selectionGeneration: generation, pageIndex: page)
        displayPrefetchTask = Task(priority: .utility) { [weak self] in
            do { try await Task.sleep(nanoseconds: 90_000_000) }
            catch { return }
            guard self?.selectionGeneration == generation, ImageMemoryCache.shared.allowsPrefetch else { return }
            _ = await ImageRenderCoordinator.shared.render(request, selection: nil)
        }
    }

    func refreshNavigationPrefetchesForMemoryPressure() {
        if ImageMemoryCache.shared.allowsPrefetch, let selectedIndex {
            prefetchNavigationNeighbours(around: selectedIndex)
        } else {
            cancelNavigationPrefetches()
        }
    }

    private func finishFolderScan(
        _ result: Result<[ImageFile], Error>,
        preferredURL: URL?
    ) {
        isScanning = false
        folderScanTask = nil
        nextFolderRefresh = ProcessInfo.processInfo.systemUptime + 5
        switch result {
        case .success(var discovered):
            discovered.removeAll { removedDuringScan.contains($0.url) }
            removedDuringScan.removeAll(keepingCapacity: false)
            // Directory browsing skips hidden files. An explicitly opened file
            // still belongs to this window even when enumeration omits it.
            retainSelectedFile(in: &discovered)
            if let activeURL = selectedURL ?? preferredURL,
               let index = discovered.firstIndex(where: { $0.url == activeURL }) {
                files = discovered
                selectedIndex = index
                status = nil
                applyPendingNavigation(from: index)
                if selectedIndex == index { prefetchNavigationNeighbours(around: index) }
            } else if discovered.isEmpty {
                files = []
                selectedIndex = nil
                pendingNavigationRuns.removeAll()
                originalPixelSize = nil
                resetViewport()
                status = .emptyFolder
            } else {
                files = discovered
                select(index: 0)
                applyPendingNavigation(from: 0)
                status = nil
            }
        case .failure(let error) where error is CancellationError:
            break
        case .failure(let error):
            // Keep an already-rendering direct file usable even if its folder
            // becomes unavailable while the background navigation scan runs.
            pendingNavigationRuns.removeAll()
            folderScanErrorMessage = error.localizedDescription
            if selectedURL == nil {
                files = []
                selectedIndex = nil
                originalPixelSize = nil
            }
        }
    }

    func refreshFolderIndexIfNeeded() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= nextFolderRefresh, !isScanning, folderRefreshTask == nil, let folderURL else { return }
        nextFolderRefresh = now + 5
        let generation = scanGeneration
        folderRefreshTask = Task { [weak self] in
            let result = await FolderIndexCoordinator.shared.files(in: folderURL)
            guard !Task.isCancelled, let self, self.scanGeneration == generation else { return }
            self.folderRefreshTask = nil
            guard case .success(var discovered) = result else { return }
            self.retainSelectedFile(in: &discovered)
            guard discovered != self.files else { return }
            let selected = self.selectedURL
            self.files = discovered
            if let selected, let index = discovered.firstIndex(where: { $0.url == selected }) {
                self.selectedIndex = index
                self.prefetchNavigationNeighbours(around: index)
            } else if !discovered.isEmpty {
                self.select(index: 0)
                if self.status == .emptyFolder { self.status = nil }
            }
        }
    }

    private func retainSelectedFile(in files: inout [ImageFile]) {
        // Keep the explicitly opened file (including hidden files) and current
        // canvas while the adjacent-file index is being refreshed.
        guard let selectedFile, !files.contains(where: { $0.url == selectedFile.url }) else { return }
        let index = files.firstIndex {
            selectedFile.name.localizedStandardCompare($0.name) == .orderedAscending
        } ?? files.endIndex
        files.insert(selectedFile, at: index)
    }

    private func navigate(by offset: Int) {
        refreshFolderIndexIfNeeded()
        if let selectedIndex, files.indices.contains(selectedIndex + offset) {
            navigationIntent = .file(offset)
            select(index: selectedIndex + offset, sequential: true)
        } else if isScanning {
            navigationIntent = .file(offset)
            // `files` temporarily contains just the current file while the
            // parent folder is indexed. The destination is not knowable yet,
            // but the intent is valid and must not be lost.
            if let last = pendingNavigationRuns.last, (last < 0) == (offset < 0) {
                pendingNavigationRuns[pendingNavigationRuns.count - 1] += offset
                return
            }
            if pendingNavigationRuns.count == Self.pendingNavigationRunLimit {
                pendingNavigationRuns.removeFirst()
            }
            pendingNavigationRuns.append(offset)
        }
    }

    private func applyPendingNavigation(from selectedIndex: Int) {
        guard !pendingNavigationRuns.isEmpty else { return }
        let lastIndex = files.index(before: files.endIndex)
        let destination = pendingNavigationRuns.reduce(selectedIndex) { index, offset in
            min(max(index + offset, files.startIndex), lastIndex)
        }
        pendingNavigationRuns.removeAll()
        guard destination != selectedIndex else { return }
        select(index: destination, sequential: true)
    }

    /// Prepares a print-quality, but bounded, representation off the main actor.
    /// A fixed source decode could turn one 100 MP RAW or TIFF into a multi-hundred-
    /// megabyte spike; 300 DPI at the largest common paper size fits below this limit.
    func printSelectedImage(from hostWindow: NSWindow? = nil) {
        guard let url = selectedURL else {
            status = .noPrintSelection
            return
        }
        guard !isPreparingPrint else { return }

        isPreparingPrint = true
        status = .preparingPrint
        let pageIndex = pdfPageIndex
        let rotation = quarterTurn
        let generation = selectionGeneration
        let paperSize = NSPrintInfo.shared.paperSize
        let printDemand = max(paperSize.width, paperSize.height) / 72 * 300
        let printPixelLimit = printDemand.isFinite ? Int(min(5_120, max(2_048, printDemand))) : 2_048

        let preparation = BlockOperation()
        preparation.qualityOfService = .userInitiated
        let cancellation = ImageOperationCancellation(preparation)
        preparation.addExecutionBlock { [weak self, weak preparation] in
            guard let preparation, preparation.isCancelled == false else { return }
            let bitmap: CGImage? = autoreleasepool {
                guard preparation.isCancelled == false else { return nil }
                return ImageDecoder.printBitmap(
                    for: url,
                    maxPixelSize: printPixelLimit,
                    pageIndex: pageIndex,
                    rotation: rotation,
                    isCancelled: { cancellation.isCancelled }
                )
            }
            guard preparation.isCancelled == false else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.printPreparationOperation === preparation else { return }
                self.printPreparationOperation = nil
                self.isPreparingPrint = false
                guard preparation.isCancelled == false, self.selectedURL == url,
                      self.selectionGeneration == generation else { return }
                guard let bitmap else {
                    self.status = .printPreparationFailed
                    return
                }

                // Cross the worker boundary with immutable pixels; create the
                // AppKit image only on the main actor that owns the print UI.
                let image = NSImage(cgImage: bitmap, size: .zero)
                let operation = PrintableImageView.operation(image: image, printInfo: .shared)
                operation.showsPrintPanel = true
                operation.showsProgressPanel = true
                self.status = nil
                if let hostWindow {
                    operation.runModal(for: hostWindow, delegate: nil, didRun: nil, contextInfo: nil)
                } else {
                    operation.run()
                }
            }
        }
        printPreparationOperation = preparation
        ImageDecodeQueue.prints.addOperation(preparation)
    }
}

/// A single paper-sized page. AppKit must not shrink this view a second time;
/// the image is fitted once to the printer's actual imageable area.
final class PrintableImageView: NSView {
    static func operation(image: NSImage, printInfo: NSPrintInfo) -> NSPrintOperation {
        let info = (printInfo.copy() as? NSPrintInfo)
            ?? NSPrintInfo(dictionary: printInfo.dictionary() as? [NSPrintInfo.AttributeKey: Any] ?? [:])
        info.horizontalPagination = .clip
        info.verticalPagination = .clip
        info.scalingFactor = 1
        info.leftMargin = 0
        info.rightMargin = 0
        info.topMargin = 0
        info.bottomMargin = 0
        let view = PrintableImageView(image: image, pageSize: info.paperSize)
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.printPanel.options.formUnion([.showsPaperSize, .showsOrientation])
        return operation
    }

    private let image: NSImage

    init(image: NSImage, pageSize: NSSize) {
        self.image = image
        super.init(frame: NSRect(origin: .zero, size: pageSize))
    }

    required init?(coder: NSCoder) { nil }

    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        range.pointee = NSRange(location: 1, length: 1)
        updatePaperSize()
        return true
    }

    override func rectForPage(_ page: Int) -> NSRect {
        guard page == 1 else { return .zero }
        updatePaperSize()
        return bounds
    }

    override func locationOfPrintRect(_ rect: NSRect) -> NSPoint { .zero }

    private func updatePaperSize() {
        // NSPrintOperation owns a copy that changes with the native print panel.
        if let info = NSPrintOperation.current?.printInfo {
            setFrameSize(info.paperSize)
        }
    }

    static func imageRect(imageSize: NSSize, paperBounds: NSRect, imageableBounds: NSRect) -> NSRect {
        let clipped = imageableBounds.intersection(paperBounds)
        // A printer can report bleed outside the paper, or no area for PDF output.
        let area = clipped.isEmpty ? paperBounds : clipped
        guard imageSize.width > 0, imageSize.height > 0,
              imageSize.width.isFinite, imageSize.height.isFinite,
              area.width > 0, area.height > 0 else { return .zero }
        let scale = min(area.width / imageSize.width, area.height / imageSize.height)
        let size = NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // Both NSView and imageablePageBounds use bottom-left page coordinates.
        let destination = Self.imageRect(imageSize: image.size, paperBounds: bounds,
            imageableBounds: NSPrintOperation.current?.printInfo.imageablePageBounds ?? bounds)
        guard !destination.isEmpty else { return }
        image.draw(in: destination, from: .zero, operation: .sourceOver, fraction: 1,
                   respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
    }
}
