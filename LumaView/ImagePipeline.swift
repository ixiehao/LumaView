import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers

typealias ImageCancellationProbe = @Sendable () -> Bool

/// Operation is Objective-C thread-safe for `isCancelled`, but it is not annotated
/// Sendable. This small immutable bridge keeps cancellation probes safe across the
/// ImageIO, Process and OperationQueue worker boundaries.
final class ImageOperationCancellation: @unchecked Sendable {
    private weak var operation: Operation?

    init(_ operation: Operation) {
        self.operation = operation
    }

    var isCancelled: Bool { operation?.isCancelled ?? true }
}

/// Sketch documents are zip archives (or, in a few workflows, directory packages) that
/// contain a compact preview of the last edited page. Reading that preview avoids
/// parsing Sketch's private editing model and keeps preview work bounded to a bitmap.
enum SketchPreviewExtractor {
    // NSCache synchronizes lookup/insertion internally. Configuration is set
    // once before publication; cached NSData values are immutable snapshots.
    private final class PreviewCache: NSCache<NSString, NSData>, @unchecked Sendable {}
    private static let previewPaths = [
        "previews/preview.png",
        "previews/preview.jpg",
        "previews/preview.jpeg"
    ]
    private static let maximumPreviewBytes = 64 * 1024 * 1024
    private static let extractionTimeout: DispatchTimeInterval = .seconds(4)
    private static let previewCache: PreviewCache = {
        let cache = PreviewCache()
        cache.totalCostLimit = 48 * 1024 * 1024
        cache.countLimit = 2
        return cache
    }()
    // Archive extraction invokes /usr/bin/unzip. Serialising cache misses keeps several
    // windows from starting duplicate (or memory-heavy) unzip processes for the same
    // document; the short critical section is only entered for uncached Sketch files.
    private static let extractionLock = NSLock()

    static func previewData(
        from url: URL,
        isCancelled: @escaping ImageCancellationProbe = { false }
    ) -> Data? {
        guard url.pathExtension.lowercased() == "sketch", !isCancelled() else { return nil }
        let cacheKey = ImageMemoryCache.cacheKey(for: url)
        if let cached = previewCache.object(forKey: cacheKey) {
            return Data(referencing: cached)
        }

        // `lock()` is not cancellable. Polling `try()` here lets a stale render
        // leave behind a slow Sketch extraction instead of waiting up to 4 s.
        while !extractionLock.try() {
            guard !isCancelled() else { return nil }
            Thread.sleep(forTimeInterval: 0.01)
        }
        defer { extractionLock.unlock() }
        guard !isCancelled() else { return nil }
        // Another window may have completed the preview while this caller was waiting.
        if let cached = previewCache.object(forKey: cacheKey) {
            return Data(referencing: cached)
        }

        let deadline = DispatchTime.now() + extractionTimeout
        var isDirectory = ObjCBool(false)
        let isPackage = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            && isDirectory.boolValue
        if isPackage {
            for path in previewPaths {
                guard !isCancelled() else { return nil }
                if let data = boundedData(at: url.appendingPathComponent(path), deadline: deadline, isCancelled: isCancelled) {
                    storePreview(data, for: cacheKey)
                    return data
                }
            }
            return nil
        }

        for path in previewPaths {
            guard !isCancelled() else { return nil }
            if let data = archiveEntry(path, in: url, deadline: deadline, isCancelled: isCancelled) {
                storePreview(data, for: cacheKey)
                return data
            }
        }
        return nil
    }

    private static func boundedData(at url: URL, deadline: DispatchTime, isCancelled: ImageCancellationProbe) -> Data? {
        guard !isCancelled(), DispatchTime.now() < deadline else { return nil }
        // Validate the opened file, not a pathname that may be a symlink or
        // change between the size check and the read. O_NONBLOCK also prevents
        // an invalid package preview backed by a FIFO from hanging open().
        // A single remote filesystem read can still wait for the OS; the
        // monotonic deadline is checked before opening and between reads.
        let descriptor = open(url.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        var attributes = stat()
        guard fstat(descriptor, &attributes) == 0,
              attributes.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              attributes.st_size > 0,
              attributes.st_size <= Int64(maximumPreviewBytes) else { return nil }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 32 * 1024)
        while !isCancelled(), DispatchTime.now() < deadline {
            let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress!, $0.count) }
            if count == 0 { break }
            if count < 0 {
                if errno == EINTR { continue }
                return nil
            }
            guard count <= maximumPreviewBytes - data.count else { return nil }
            data.append(contentsOf: buffer.prefix(count))
        }
        guard !isCancelled(), DispatchTime.now() < deadline, !data.isEmpty,
              CGImageSourceCreateWithData(data as CFData, nil) != nil else { return nil }
        return data
    }

    /// `unzip` is part of macOS and is invoked without a shell. Output is drained
    /// through a bounded pipe: extraction is terminated as soon as the preview
    /// exceeds the limit, so a malicious archive cannot fill the temp volume.
    private static func archiveEntry(
        _ entry: String,
        in archive: URL,
        deadline: DispatchTime,
        isCancelled: @escaping ImageCancellationProbe
    ) -> Data? {
        let values = try? archive.resourceValues(forKeys: [.isRegularFileKey])
        guard values?.isRegularFile == true else { return nil }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", archive.path, entry]
        guard let data = boundedOutput(
            from: process,
            byteLimit: maximumPreviewBytes,
            deadline: deadline,
            isCancelled: isCancelled
        ), !data.isEmpty,
              CGImageSourceCreateWithData(data as CFData, nil) != nil else { return nil }
        return data
    }

    /// Drain on this worker so cancellation never closes a descriptor owned by
    /// another reader. Nonblocking reads make the output limit and shared
    /// deadline apply even when a subprocess emits nothing or ignores SIGTERM.
    static func boundedOutput(
        from process: Process,
        byteLimit: Int,
        deadline: DispatchTime,
        isCancelled: ImageCancellationProbe = { false }
    ) -> Data? {
        guard byteLimit > 0, !isCancelled(), DispatchTime.now() < deadline else { return nil }
        let output = Pipe()
        let termination = DispatchSemaphore(value: 0)
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in termination.signal() }
        defer {
            if process.isRunning {
                process.terminate()
                if termination.wait(timeout: .now() + .milliseconds(250)) != .success, process.isRunning {
                    kill(process.processIdentifier, SIGKILL)
                    _ = termination.wait(timeout: .now() + .seconds(1))
                }
            }
            try? output.fileHandleForReading.close()
            try? output.fileHandleForWriting.close()
        }
        let descriptor = output.fileHandleForReading.fileDescriptor
        let flags = fcntl(descriptor, F_GETFL)
        guard flags >= 0, fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) >= 0 else { return nil }
        do {
            try process.run()
        } catch {
            return nil
        }
        // Process may already close the parent's pipe writer on launch.
        try? output.fileHandleForWriting.close()

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 32 * 1024)
        while !isCancelled(), DispatchTime.now() < deadline {
            let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress!, $0.count) }
            if count > 0 {
                guard count <= byteLimit - data.count else { return nil }
                data.append(contentsOf: buffer.prefix(count))
            } else if count == 0 {
                if termination.wait(timeout: .now() + .milliseconds(40)) == .success {
                    guard !isCancelled(), process.terminationStatus == 0 else { return nil }
                    return data
                }
            } else if errno == EAGAIN {
                var descriptorState = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
                _ = poll(&descriptorState, 1, 40)
            } else if errno != EINTR {
                return nil
            }
        }
        return nil
    }

    private static func storePreview(_ data: Data, for key: NSString) {
        previewCache.setObject(data as NSData, forKey: key, cost: data.count)
    }
}

/// An explicitly bounded, thread-safe LRU image cache. Unlike `NSCache`, this
/// has deterministic eviction: a new document window never flushes another
/// window's recent frames, and the least recently used frames leave first.
private final class ImageLRUCache {
    private struct Entry {
        let image: NSImage
        let cost: Int
        var lastAccess: UInt64
    }

    private let costLimit: Int
    private let countLimit: Int
    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    private var totalCost = 0
    private var accessCounter: UInt64 = 0

    init(costLimit: Int, countLimit: Int) {
        self.costLimit = costLimit
        self.countLimit = countLimit
    }

    func image(for key: NSString) -> NSImage? {
        lock.lock()
        defer { lock.unlock() }
        let stringKey = key as String
        guard var entry = entries[stringKey] else { return nil }
        accessCounter &+= 1
        entry.lastAccess = accessCounter
        entries[stringKey] = entry
        return entry.image
    }

    func insert(_ image: NSImage, for key: NSString, cost: Int) {
        lock.lock()
        defer { lock.unlock() }
        let stringKey = key as String
        if let oldEntry = entries.removeValue(forKey: stringKey) {
            totalCost -= oldEntry.cost
        }
        // A frame larger than the entire budget cannot be cached. Reject it
        // before eviction so it cannot flush every useful smaller frame.
        let cost = max(cost, 1)
        guard cost <= costLimit else { return }
        accessCounter &+= 1
        entries[stringKey] = Entry(image: image, cost: cost, lastAccess: accessCounter)
        totalCost += cost
        trimIfNeeded()
    }

    func removeAll() {
        lock.lock()
        entries.removeAll(keepingCapacity: false)
        totalCost = 0
        lock.unlock()
    }

    private func trimIfNeeded() {
        while totalCost > costLimit || entries.count > countLimit {
            guard let oldest = entries.min(by: { $0.value.lastAccess < $1.value.lastAccess }) else { return }
            totalCost -= oldest.value.cost
            entries.removeValue(forKey: oldest.key)
        }
    }
}

/// In-memory only. Two global LRU budgets are shared across all document
/// windows; no image data is persisted to disk.
// All mutable indexes are lock-protected; the nested LRUs synchronize their
// dictionaries. Published bitmap-backed images are read-only after insertion.
final class ImageMemoryCache: @unchecked Sendable {
    static let shared = ImageMemoryCache()

    private let pressureLock = NSLock()
    private var renderGeneration: UInt64 = 0
    private var previewGeneration: UInt64 = 0
    private var prefetchPaused = false

    private let navigationPreviews = ImageLRUCache(costLimit: 24 * 1024 * 1024, countLimit: 4)
    private let renderedImages = ImageLRUCache(costLimit: 120 * 1024 * 1024, countLimit: 10)
    // Navigation is initiated on the main actor. Keep a tiny path → validated
    // fingerprint index so its optimistic bridge-frame lookup never has to ask
    // a network/removable volume for resource attributes. Full cache lookups
    // still validate the fingerprint off the UI path before decoding.
    private let navigationKeyLock = NSLock()
    private var navigationKeysByPath: [String: NSString] = [:]
    private var navigationKeyAccess: [String: UInt64] = [:]
    private var navigationKeyCounter: UInt64 = 0
    private let navigationKeyCountLimit = 16

    private init() {}

    var allowsPrefetch: Bool {
        pressureLock.lock()
        defer { pressureLock.unlock() }
        return !prefetchPaused
    }

    var renderWriteGeneration: UInt64 {
        pressureLock.lock()
        defer { pressureLock.unlock() }
        return renderGeneration
    }

    var previewWriteGeneration: UInt64 {
        pressureLock.lock()
        defer { pressureLock.unlock() }
        return previewGeneration
    }

    func handleMemoryPressure(_ event: DispatchSource.MemoryPressureEvent) {
        pressureLock.lock()
        defer { pressureLock.unlock() }
        if event.contains(.critical) {
            prefetchPaused = true
            previewGeneration &+= 1
            removeNavigationPreviews()
        } else if event.contains(.normal) && !event.contains(.warning) {
            prefetchPaused = false
        }
        if event.contains(.critical) || event.contains(.warning) {
            renderGeneration &+= 1
            renderedImages.removeAll()
        }
    }

    func navigationPreview(for url: URL, cacheKey: NSString? = nil) -> NSImage? {
        let key = cacheKey ?? Self.cacheKey(for: url)
        pressureLock.lock()
        defer { pressureLock.unlock() }
        guard !prefetchPaused else { return nil }
        let image = navigationPreviews.image(for: key)
        if image != nil { updateNavigationKey(key, for: url) }
        return image
    }

    /// A main-thread-safe optimistic lookup for the currently known revision.
    /// The subsequent display-sized decode performs the authoritative filesystem
    /// fingerprint validation, so an externally replaced file cannot remain as
    /// the final frame.
    func hotNavigationPreview(for url: URL) -> NSImage? {
        let path = Self.pathKey(for: url)
        navigationKeyLock.lock()
        let key = navigationKeysByPath[path]
        if key != nil {
            navigationKeyCounter &+= 1
            navigationKeyAccess[path] = navigationKeyCounter
        }
        navigationKeyLock.unlock()
        guard let key else { return nil }

        let image = navigationPreviews.image(for: key)
        guard image == nil else { return image }
        navigationKeyLock.lock()
        if navigationKeysByPath[path] == key {
            navigationKeysByPath.removeValue(forKey: path)
            navigationKeyAccess.removeValue(forKey: path)
        }
        navigationKeyLock.unlock()
        return nil
    }

    func storeNavigationPreview(_ image: NSImage, for url: URL, pixelSize: Int,
                                cacheKey: NSString? = nil, generation: UInt64? = nil,
                                isCancelled: ImageCancellationProbe = { false }) {
        let key = cacheKey ?? Self.cacheKey(for: url)
        let cost = Self.byteCost(for: image, fallbackPixelSize: pixelSize)
        pressureLock.lock()
        defer { pressureLock.unlock() }
        guard !isCancelled(), !prefetchPaused, generation == nil || generation == previewGeneration else { return }
        navigationPreviews.insert(
            image,
            for: key,
            cost: cost
        )
        updateNavigationKey(key, for: url)
    }

    func renderedImage(for key: NSString) -> NSImage? { renderedImages.image(for: key) }

    func storeRenderedImage(_ image: NSImage, for key: NSString, pixelSize: Int, generation: UInt64,
                            isCancelled: ImageCancellationProbe = { false }) {
        let cost = Self.byteCost(for: image, fallbackPixelSize: pixelSize)
        pressureLock.lock()
        defer { pressureLock.unlock() }
        guard !isCancelled(), generation == renderGeneration, !prefetchPaused else { return }
        renderedImages.insert(image, for: key, cost: cost)
    }

    func clearRenderedImages() {
        pressureLock.lock()
        defer { pressureLock.unlock() }
        renderGeneration &+= 1
        renderedImages.removeAll()
    }

    func clearNavigationPreviews() {
        pressureLock.lock()
        defer { pressureLock.unlock() }
        previewGeneration &+= 1
        removeNavigationPreviews()
    }

    private func removeNavigationPreviews() {
        navigationPreviews.removeAll()
        navigationKeyLock.lock()
        navigationKeysByPath.removeAll(keepingCapacity: false)
        navigationKeyAccess.removeAll(keepingCapacity: false)
        navigationKeyLock.unlock()
    }

    func clearAll() {
        clearNavigationPreviews()
        clearRenderedImages()
    }

    var navigationIndexCount: Int {
        navigationKeyLock.lock()
        defer { navigationKeyLock.unlock() }
        return navigationKeysByPath.count
    }

    /// The same pathname can be replaced by an editor or a cloud sync client.
    /// Including the filesystem identity, modification time and size prevents stale pixels
    /// being reused while retaining a lightweight, memory-only cache.
    static func cacheKey(for url: URL) -> NSString {
        (try? observedFingerprint(for: url) as NSString) ?? url.path as NSString
    }

    static func observedFingerprint(for url: URL) throws -> String {
        let attributes = try fileStatus(at: url)
        var key = fileFingerprint(for: url, status: attributes)
        if url.pathExtension.lowercased() == "sketch", attributes.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) {
            // Updating a file inside an existing package does not necessarily
            // change the package directory's modification date.
            for name in ["preview.png", "preview.jpg", "preview.jpeg"] {
                let preview = url.appendingPathComponent("previews/\(name)").resolvingSymlinksInPath()
                let fingerprint = (try? fileStatus(at: preview)).map { fileFingerprint(for: preview, status: $0) }
                key += "|\(fingerprint ?? preview.path)"
            }
        }
        return key
    }

    private static func fileStatus(at url: URL) throws -> stat {
        var status = stat()
        let result = url.withUnsafeFileSystemRepresentation { path in
            path.map { lstat($0, &status) } ?? -1
        }
        guard result == 0 else {
            let code = errno
            if code == ENOENT { throw CocoaError(.fileReadNoSuchFile) }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        return status
    }

    private static func fileFingerprint(for url: URL, status: stat) -> String {
        let modified = status.st_mtimespec
        let changed = status.st_ctimespec
        return "\(url.path)|\(status.st_dev)|\(status.st_ino)|\(status.st_mode)|\(status.st_size)|"
            + "\(modified.tv_sec).\(modified.tv_nsec)|\(changed.tv_sec).\(changed.tv_nsec)"
    }

    private static func pathKey(for url: URL) -> String {
        // Browsing already supplies canonical URLs. This lookup runs on the
        // UI thread, so it must not touch symlinks on slow/removable volumes.
        url.standardizedFileURL.path
    }

    private func updateNavigationKey(_ key: NSString, for url: URL) {
        let path = Self.pathKey(for: url)
        navigationKeyLock.lock()
        defer { navigationKeyLock.unlock() }
        navigationKeysByPath[path] = key
        navigationKeyCounter &+= 1
        navigationKeyAccess[path] = navigationKeyCounter
        while navigationKeysByPath.count > navigationKeyCountLimit,
              let oldest = navigationKeyAccess.min(by: { $0.value < $1.value })?.key {
            navigationKeysByPath.removeValue(forKey: oldest)
            navigationKeyAccess.removeValue(forKey: oldest)
        }
    }

    private static func byteCost(for image: NSImage, fallbackPixelSize: Int) -> Int {
        let bitmap = image.representations.lazy.compactMap { ($0 as? NSBitmapImageRep)?.cgImage }.first
            ?? image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        if let bitmap {
            // High-bit-depth ImageIO output can use more than four bytes per
            // pixel. Charge its actual row stride instead of capping the cost
            // at the requested dimensions and quietly exceeding the LRU budget.
            let (cost, overflow) = bitmap.bytesPerRow.multipliedReportingOverflow(by: bitmap.height)
            return overflow ? Int.max : max(cost, 1)
        }
        let size = max(1, min(fallbackPixelSize, 5_120))
        return size * size * 4
    }
}

/// Visible frames use two high-priority lanes: one slow source therefore cannot
/// block every other document, while the global concurrency ceiling remains small.
/// Adjacent-image prefetching stays on one utility lane and never competes with
/// a visible render.
enum ImageDecodeQueue {
    /// Header reads are cheap individually but can become an I/O storm when an
    /// arrow key is held. Keep them bounded separately from visible decoding.
    static let metadata: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.lumaview.image-metadata"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = 2
        return queue
    }()

    static let navigationPrefetches: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.lumaview.navigation-prefetch"
        queue.qualityOfService = .utility
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    static let renders: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.lumaview.image-decode"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = 2
        return queue
    }()

    /// Print preparation decodes can be substantially larger than an on-screen render.
    /// Keep them in one bounded lane so several windows cannot cause a memory spike.
    static let prints: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.lumaview.print-preparation"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = 1
        return queue
    }()
}

struct ImageRenderRequest: Hashable, Sendable {
    static let standardPixelLimit = 5_120
    private static let detailedRasterPixelArea = 32 * 1_024 * 1_024
    private static let detailedRasterLongEdge = 32_768

    let url: URL?
    let maxPixelSize: Int
    let selectionGeneration: Int
    let pageIndex: Int

    init(url: URL?, maxPixelSize: Int, selectionGeneration: Int = 0, pageIndex: Int = 0,
         sourcePixelSize: CGSize? = nil) {
        self.url = url
        self.selectionGeneration = selectionGeneration
        self.pageIndex = pageIndex
        // Bucket sizes prevent tiny resize/zoom changes from decoding a fresh image.
        let limit = Self.pixelLimit(for: url, sourcePixelSize: sourcePixelSize)
        let size = max(1_024, min(maxPixelSize, limit))
        self.maxPixelSize = min(limit, ((size + 511) / 512) * 512)
    }

    static func pixelLimit(for url: URL?, sourcePixelSize: CGSize?) -> Int {
        guard let url, ["png", "jpg", "jpeg", "jpe", "jfif"].contains(url.pathExtension.lowercased()),
              let size = sourcePixelSize, ViewerGeometry.isElongated(size) else { return standardPixelLimit }
        let longest = max(size.width, size.height)
        let shortest = min(size.width, size.height)
        let areaLimitedEdge = (CGFloat(detailedRasterPixelArea) * (longest / shortest)).squareRoot()
        return max(standardPixelLimit, Int(min(longest, areaLimitedEdge, CGFloat(detailedRasterLongEdge))))
    }

    var estimatedBytes: Int {
        // Extended requests have a separate area cap. Reserve that allowance
        // until decode finishes, even if the actual file uses less memory.
        if maxPixelSize > Self.standardPixelLimit { return Self.detailedRasterPixelArea * 8 }
        return maxPixelSize * maxPixelSize * 8
    }
}

struct PreparedImageRender: Sendable {
    let request: ImageRenderRequest
    let fingerprint: String?

    var cacheKey: String? {
        fingerprint.map { "\($0)#\(request.maxPixelSize)#page:\(request.pageIndex)" }
    }

    var estimatedBytes: Int {
        // Square, potentially high-bit-depth pixels. This is an admission
        // estimate for in-flight work; the LRU separately counts actual bytes.
        request.estimatedBytes
    }

    init(_ request: ImageRenderRequest) {
        self.request = request
        fingerprint = request.url.flatMap { try? ImageMemoryCache.observedFingerprint(for: $0) }
    }
}

enum ImageRenderDelivery: Sendable {
    case rendered(RenderedImageFrame)
    case failed(ImagePreviewFailure, sourceFingerprint: String? = nil)
    case cancelled
}

actor ImageRenderCoordinator {
    static let shared = ImageRenderCoordinator()

    private struct Consumer: Sendable {
        let completion: CheckedContinuation<ImageRenderDelivery, Never>
        let selection: ImageRenderMetrics.Selection?
        let requestedAt: TimeInterval
    }

    private struct Job {
        let id: UUID
        let prepared: PreparedImageRender
        var consumers: [UUID: Consumer]
        var isVisible: Bool { consumers.values.contains { $0.selection != nil } }
    }

    private struct Running {
        let operation: BlockOperation
        let bytes: Int
    }

    private let byteLimit: Int
    private let queue: OperationQueue
    typealias Decode = @Sendable (PreparedImageRender, @escaping ImageCancellationProbe, () -> Void) -> ImageRenderDelivery
    private let decode: Decode
    private var jobs: [String: Job] = [:]
    private var pending: [String] = []
    private var running: [UUID: Running] = [:]

    init(byteLimit: Int = ImageRenderCoordinator.defaultByteLimit, queue: OperationQueue = ImageDecodeQueue.renders,
         decode: @escaping Decode = {
             ImageDecoder.deliver($0, isCancelled: $1, willDecode: $2)
         }) {
        self.byteLimit = byteLimit
        self.queue = queue
        self.decode = decode
    }

    static let defaultByteLimit = Int(min(256, max(64, ProcessInfo.processInfo.physicalMemory / (32 * 1_024 * 1_024))))
        * 1_024 * 1_024

    func render(_ request: ImageRenderRequest, selection: ImageRenderMetrics.Selection?) async -> ImageRenderDelivery {
        let requestedAt = ProcessInfo.processInfo.systemUptime
        guard !Task.isCancelled, request.url != nil else { return .cancelled }
        let prepared = await DocumentFileAccess.probe(or: nil as PreparedImageRender?) { _ in
            PreparedImageRender(request)
        }
        guard let prepared else { return .cancelled }
        return await submit(prepared, selection: selection, requestedAt: requestedAt)
    }

    func submit(_ prepared: PreparedImageRender, selection: ImageRenderMetrics.Selection?,
                requestedAt: TimeInterval = ProcessInfo.processInfo.systemUptime) async -> ImageRenderDelivery {
        guard !Task.isCancelled, selection != nil || ImageMemoryCache.shared.allowsPrefetch else { return .cancelled }
        if let fingerprint = prepared.fingerprint, let key = prepared.cacheKey,
           let image = ImageMemoryCache.shared.renderedImage(for: key as NSString) {
            return .rendered(RenderedImageFrame(image: image, sourceFingerprint: fingerprint))
        }
        let id = UUID()
        let key = prepared.cacheKey ?? id.uuidString
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else { return continuation.resume(returning: .cancelled) }
                let consumer = Consumer(completion: continuation, selection: selection, requestedAt: requestedAt)
                if jobs[key] != nil {
                    jobs[key]?.consumers[id] = consumer
                } else {
                    jobs[key] = Job(id: UUID(), prepared: prepared, consumers: [id: consumer])
                    pending.append(key)
                }
                startReadyJobs()
            }
        }, onCancel: {
            Task { await self.cancel(key: key, consumerID: id) }
        })
    }

    func consumerCount(for prepared: PreparedImageRender) -> Int {
        prepared.cacheKey.flatMap { jobs[$0]?.consumers.count } ?? 0
    }

    var availableOpeningSlots: Int {
        guard ImageMemoryCache.shared.allowsPrefetch else { return 0 }
        // A 2K high-bit-depth allocation approximates the normal first canvas.
        let estimatedFirstFrame = 2_048 * 2_048 * 8
        return max(0, (byteLimit - occupiedBytes) / estimatedFirstFrame)
    }

    private var occupiedBytes: Int { running.values.reduce(0) { $0 + $1.bytes } }

    private func startReadyJobs() {
        while running.count < queue.maxConcurrentOperationCount {
            let visible = pending.firstIndex { jobs[$0]?.isVisible == true }
            // Leave room for a visible job when one speculative decode is running.
            guard let index = visible ?? (running.isEmpty && !pending.isEmpty ? pending.startIndex : nil)
            else { return }
            let key = pending[index]
            guard let job = jobs[key] else { pending.remove(at: index); continue }
            let bytes = job.prepared.estimatedBytes
            // One oversized request can use an idle queue, including on small Macs.
            guard running.isEmpty || bytes <= byteLimit - occupiedBytes else { return }
            pending.remove(at: index)
            start(job, key: key, bytes: bytes)
        }
    }

    private func start(_ job: Job, key: String, bytes: Int) {
        let operation = BlockOperation()
        operation.qualityOfService = job.isVisible ? .userInitiated : .utility
        let cancellation = ImageOperationCancellation(operation)
        let metrics = ImageRenderMetrics.shared
        let consumer = job.consumers.values.filter { $0.selection != nil }.min { $0.requestedAt < $1.requestedAt }
        let prepared = job.prepared
        let id = job.id
        let decode = self.decode
        let queuedAt = consumer?.requestedAt ?? ProcessInfo.processInfo.systemUptime
        operation.addExecutionBlock {
            let startedAt = ProcessInfo.processInfo.systemUptime
            var didDecode = false
            let outcome = autoreleasepool {
                decode(prepared, { cancellation.isCancelled }, { didDecode = true })
            }
            if let selection = consumer?.selection {
                metrics?.record(selection, queued: startedAt - queuedAt,
                                occupied: ProcessInfo.processInfo.systemUptime - startedAt,
                                decoded: didDecode, cancelled: cancellation.isCancelled)
            }
            Task { await self.finish(key: key, jobID: id, outcome: outcome) }
        }
        operation.completionBlock = { [weak operation] in
            if operation?.isCancelled == true {
                // A cancelled BlockOperation may never run its execution block.
                Task { await self.finish(key: key, jobID: id, outcome: .cancelled) }
            }
        }
        running[id] = Running(operation: operation, bytes: bytes)
        queue.addOperation(operation)
    }

    private func cancel(key: String, consumerID: UUID) {
        guard var job = jobs[key], let consumer = job.consumers.removeValue(forKey: consumerID) else { return }
        consumer.completion.resume(returning: .cancelled)
        if job.consumers.isEmpty {
            jobs.removeValue(forKey: key)
            pending.removeAll { $0 == key }
            running[job.id]?.operation.cancel()
        } else {
            jobs[key] = job
        }
        startReadyJobs()
    }

    private func finish(key: String, jobID: UUID, outcome: ImageRenderDelivery) {
        guard running.removeValue(forKey: jobID) != nil else { return }
        if let job = jobs[key], job.id == jobID {
            jobs.removeValue(forKey: key)
            for consumer in job.consumers.values {
                consumer.completion.resume(returning: outcome)
            }
        }
        startReadyJobs()
    }
}

/// Opt-in diagnostics. The samples carry no file paths or image contents.
final class ImageRenderMetrics: @unchecked Sendable {
    static let shared = ProcessInfo.processInfo.environment["LUMAVIEW_RENDER_METRICS"] == "1"
        ? ImageRenderMetrics() : nil

    struct Selection: Hashable, Sendable {
        let window: UUID
        let generation: Int
    }

    private struct Sample {
        let selection: Selection
        let queued: TimeInterval
        let occupied: TimeInterval
        let decoded: Bool
        let cancelled: Bool
    }

    private let lock = NSLock()
    private var samples: [Sample] = []
    private var pdfOpenTimes: [TimeInterval] = []
    private var pdfDrawTimes: [TimeInterval] = []
    private var omitted = 0

    func record(_ selection: Selection, queued: TimeInterval, occupied: TimeInterval, decoded: Bool, cancelled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard samples.count < 16_384 else { omitted += 1; return }
        samples.append(Sample(selection: selection, queued: queued, occupied: occupied, decoded: decoded, cancelled: cancelled))
    }

    func summary() -> String {
        lock.lock()
        let recorded = samples
        let omitted = omitted
        let pdfOpenTimes = pdfOpenTimes
        let pdfDrawTimes = pdfDrawTimes
        lock.unlock()
        guard !recorded.isEmpty else { return "Render metrics: no operation started" }
        let selections = Dictionary(grouping: recorded, by: \.selection)
        let decodes = selections.values.map { $0.filter(\.decoded).count }
        let latestByWindow = Dictionary(grouping: recorded, by: { $0.selection.window }).mapValues {
            $0.map(\.selection.generation).max() ?? 0
        }
        let latestQueue = recorded.filter { $0.selection.generation == latestByWindow[$0.selection.window] }.map(\.queued)
        let cancelled = recorded.filter(\.cancelled).map(\.occupied)
        let pdfTiming = pdfOpenTimes.isEmpty ? "" :
            "; PDF open p95 \(Self.milliseconds(pdfOpenTimes)), page draw p95 \(Self.milliseconds(pdfDrawTimes))"
        return "Render metrics: \(recorded.count) started jobs, \(selections.count) measured selections"
            + ", \(decodes.filter { $0 > 1 }.count) with multiple decodes, max \(decodes.max() ?? 0) decodes/selection"
            + ", latest queue p95 \(Self.milliseconds(latestQueue)), cancelled slot p95 \(Self.milliseconds(cancelled))"
            + ", \(cancelled.count) cancelled in a slot, \(omitted) omitted" + pdfTiming
    }

    func recordPDF(open: TimeInterval, draw: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        guard pdfOpenTimes.count < 16_384 else { return }
        pdfOpenTimes.append(open)
        pdfDrawTimes.append(draw)
    }

    private static func milliseconds(_ times: [TimeInterval]) -> String {
        guard !times.isEmpty else { return "n/a" }
        let sorted = times.sorted()
        let index = max(0, Int((Double(sorted.count) * 0.95).rounded(.up)) - 1)
        return String(format: "%.1f ms", sorted[index] * 1_000)
    }
}

struct ImageDocumentMetadata {
    let pixelSize: CGSize?
    let pageCount: Int
}

struct RenderedImageFrame: @unchecked Sendable {
    // The bitmap-backed image is fully initialized and never mutated after decoding.
    let image: NSImage
    let sourceFingerprint: String?
}

enum ImagePreviewFailure: String, CaseIterable, Sendable {
    case passwordRequired = "preview.passwordRequired"
    case fileTooLarge = "preview.fileTooLarge"
    case unreadable = "preview.unreadable"
    case cannotDecode = "preview.cannotDecode"
}

enum ImageDecoder {
    /// Only diagnose after a failed decode, on the render worker.
    static func previewFailure(for url: URL) -> ImagePreviewFailure {
        guard FileManager.default.isReadableFile(atPath: url.path) else { return .unreadable }
        if url.pathExtension.lowercased() == "pdf" {
            let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            if bytes > maximumFallbackSourceBytes { return .fileTooLarge }
            if let document = openPDFDocument(for: url), !document.isUnlocked { return .passwordRequired }
        }
        return .cannotDecode
    }

    // Formats that cannot provide an ImageIO thumbnail fall back to AppKit. AppKit
    // may instantiate the original representation before our bounded bitmap exists,
    // so reject implausibly large source files/pages before taking that path.
    static let maximumFallbackSourceBytes = 128 * 1024 * 1024
    static let maximumFallbackSourcePixels = 48_000_000

    /// PDF documents are opened only inside a bounded worker operation. Never
    /// retain all pages or decoded page images in a window's model.
    static func documentMetadata(
        for url: URL, pageIndex: Int = 0,
        isCancelled: @escaping ImageCancellationProbe = { false }
    ) -> ImageDocumentMetadata? {
        if url.pathExtension.lowercased() == "pdf" {
            guard let document = openPDFDocument(for: url, isCancelled: isCancelled), document.isUnlocked,
                  document.numberOfPages > 0, !isCancelled() else { return nil }
            let page = (0..<document.numberOfPages).contains(pageIndex) ? document.page(at: pageIndex + 1) : nil
            return ImageDocumentMetadata(pixelSize: page.flatMap(pdfPageSize), pageCount: document.numberOfPages)
        }
        guard let size = pixelSize(for: url, isCancelled: isCancelled) else { return nil }
        return ImageDocumentMetadata(pixelSize: size, pageCount: 1)
    }

    private static func pdfPageSize(_ page: CGPDFPage) -> CGSize? {
        let rect = page.getBoxRect(.cropBox)
        let size = rect.size
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
              size.width * size.height <= CGFloat(maximumFallbackSourcePixels) else { return nil }
        return abs(page.rotationAngle % 180) == 90
            ? CGSize(width: size.height, height: size.width) : size
    }

    private static func openPDFDocument(
        for url: URL, isCancelled: ImageCancellationProbe = { false }
    ) -> CGPDFDocument? {
        guard !isCancelled(), fallbackSourceIsWithinBudget(url),
              let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        // Core Graphics can crash on files whose extension is PDF but whose
        // contents have no PDF header. Inspect a small prefix first, allowing
        // readers' customary tolerance for leading bytes before the header.
        guard let header = try? file.read(upToCount: 1024),
              header.range(of: Data("%PDF-".utf8)) != nil,
              !isCancelled() else { return nil }
        return CGPDFDocument(url as CFURL)
    }

    /// Reads source dimensions from metadata only. This avoids decoding every pixel merely
    /// to report the viewer's absolute scale relative to the original image.
    static func pixelSize(
        for url: URL,
        isCancelled: @escaping ImageCancellationProbe = { false }
    ) -> CGSize? {
        guard !isCancelled() else { return nil }
        if url.pathExtension.lowercased() == "pdf" {
            return documentMetadata(for: url, isCancelled: isCancelled)?.pixelSize
        }
        if let source = imageSource(for: url, isCancelled: isCancelled),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let size = orientedPixelSize(from: properties), !isCancelled() {
            return size
        }

        guard url.pathExtension.lowercased() != "sketch",
              !isCancelled(), fallbackSourceIsWithinBudget(url),
              let image = sourceImage(for: url, isCancelled: isCancelled), !isCancelled() else { return nil }
        // Vector representations (including PDF pages) report zero pixel counts;
        // their logical page bounds still define the viewer's aspect ratio.
        let pixelWidth = image.representations.map { CGFloat($0.pixelsWide) }.max() ?? 0
        let pixelHeight = image.representations.map { CGFloat($0.pixelsHigh) }.max() ?? 0
        let width = pixelWidth > 0 ? pixelWidth : image.size.width
        let height = pixelHeight > 0 ? pixelHeight : image.size.height
        guard width > 0, height > 0, width.isFinite, height.isFinite else { return nil }
        return CGSize(width: width, height: height)
    }

    /// Thumbnails apply EXIF orientation while decoding. Geometry and the
    /// inspector must use that same displayed orientation, including mirrored
    /// quarter turns, rather than the encoded sensor dimensions.
    static func orientedPixelSize(from properties: [CFString: Any]) -> CGSize? {
        guard let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0, width.isFinite, height.isFinite else { return nil }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        return (5...8).contains(orientation)
            ? CGSize(width: height, height: width)
            : CGSize(width: width, height: height)
    }

    /// Decodes an intentionally bounded bridge frame used only while a neighbour is
    /// promoted to the visible, display-sized render. This cache has no disk backing.
    static func navigationPreview(
        for url: URL,
        maxPixelSize: Int = 1_024,
        isCancelled: @escaping ImageCancellationProbe = { false }
    ) -> NSImage? {
        let cache = ImageMemoryCache.shared
        let generation = cache.previewWriteGeneration
        guard !isCancelled(), cache.allowsPrefetch else { return nil }
        // Keep the fingerprint captured before decoding. If an editor replaces
        // the file during the decode, old pixels must not acquire its new key.
        // This also avoids repeating filesystem metadata I/O on cache insertion.
        let key = ImageMemoryCache.cacheKey(for: url)
        if let cached = cache.navigationPreview(for: url, cacheKey: key) { return cached }
        guard let image = decode(url: url, maxPixelSize: maxPixelSize, isCancelled: isCancelled), !isCancelled() else { return nil }
        cache.storeNavigationPreview(image, for: url, pixelSize: maxPixelSize, cacheKey: key, generation: generation,
                                     isCancelled: isCancelled)
        return image
    }

    static func renderedImage(
        for request: ImageRenderRequest,
        isCancelled: @escaping ImageCancellationProbe = { false }
    ) -> NSImage? {
        renderedFrame(for: request, isCancelled: isCancelled)?.image
    }

    static func renderedFrame(
        for request: ImageRenderRequest,
        isCancelled: @escaping ImageCancellationProbe = { false },
        willDecode: () -> Void = {}
    ) -> RenderedImageFrame? {
        guard !isCancelled() else { return nil }
        return renderedFrame(PreparedImageRender(request), isCancelled: isCancelled, willDecode: willDecode)
    }

    private static func renderedFrame(
        _ prepared: PreparedImageRender, isCancelled: @escaping ImageCancellationProbe,
        willDecode: () -> Void
    ) -> RenderedImageFrame? {
        guard !isCancelled() else { return nil }
        let request = prepared.request
        guard let url = request.url else { return nil }
        let cache = ImageMemoryCache.shared
        let generation = cache.renderWriteGeneration
        let fingerprint = prepared.fingerprint
        let key = prepared.cacheKey.map { $0 as NSString }
        if let key, let cached = cache.renderedImage(for: key) {
            return RenderedImageFrame(image: cached, sourceFingerprint: fingerprint)
        }
        willDecode()
        guard let image = decode(url: url, maxPixelSize: request.maxPixelSize, pageIndex: request.pageIndex, isCancelled: isCancelled), !isCancelled() else { return nil }
        if let key {
            cache.storeRenderedImage(image, for: key, pixelSize: request.maxPixelSize, generation: generation,
                                     isCancelled: isCancelled)
        }
        return RenderedImageFrame(image: image, sourceFingerprint: fingerprint)
    }

    static func deliver(_ prepared: PreparedImageRender, isCancelled: @escaping ImageCancellationProbe,
                        willDecode: () -> Void) -> ImageRenderDelivery {
        // Admission can wait behind a different file. Recheck identity when
        // reading the pixels so a replaced file cannot be cached as its predecessor.
        guard !isCancelled(), let url = prepared.request.url else { return .cancelled }
        let current = PreparedImageRender(prepared.request)
        if let frame = renderedFrame(current, isCancelled: isCancelled, willDecode: willDecode) {
            return .rendered(frame)
        }
        guard !isCancelled() else { return .cancelled }
        return .failed(previewFailure(for: url), sourceFingerprint: current.fingerprint)
    }

    /// A print representation is deliberately separate from the screen cache:
    /// it uses enough detail for normal 300 DPI output while retaining a firm
    /// memory ceiling for very large TIFF, RAW, PDF and Sketch documents.
    static func printBitmap(
        for url: URL,
        maxPixelSize: Int,
        pageIndex: Int = 0,
        rotation: QuarterTurn = .zero,
        isCancelled: @escaping ImageCancellationProbe = { false }
    ) -> CGImage? {
        guard let image = decode(
            url: url,
            maxPixelSize: max(2_048, min(maxPixelSize, 5_120)),
            pageIndex: pageIndex,
            isCancelled: isCancelled
        ), !isCancelled(), let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return rotatedPrintBitmap(bitmap, rotation: rotation, isCancelled: isCancelled)
    }

    static func rotatedPrintBitmap(_ bitmap: CGImage, rotation: QuarterTurn,
                                   isCancelled: ImageCancellationProbe = { false }) -> CGImage? {
        guard !isCancelled() else { return nil }
        guard rotation != .zero else { return bitmap }
        let width = rotation.swapsAxes ? bitmap.height : bitmap.width
        let height = rotation.swapsAxes ? bitmap.width : bitmap.height
        let colorSpace = bitmap.colorSpace?.model == .rgb ? bitmap.colorSpace! : CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
        context.rotate(by: -rotation.degrees * .pi / 180)
        context.draw(bitmap, in: CGRect(x: -CGFloat(bitmap.width) / 2, y: -CGFloat(bitmap.height) / 2,
                                       width: CGFloat(bitmap.width), height: CGFloat(bitmap.height)))
        return isCancelled() ? nil : context.makeImage()
    }

    /// The image used for printing. Sketch documents print their exported page preview;
    /// regular images retain AppKit's normal source representation.
    static func sourceImage(
        for url: URL,
        isCancelled: @escaping ImageCancellationProbe = { false }
    ) -> NSImage? {
        guard !isCancelled() else { return nil }
        if url.pathExtension.lowercased() == "sketch" {
            return SketchPreviewExtractor.previewData(from: url, isCancelled: isCancelled)
                .flatMap { NSImage(data: $0) }
        }
        guard !isCancelled() else { return nil }
        return NSImage(contentsOf: url)
    }

    private static func decode(
        url: URL,
        maxPixelSize: Int,
        pageIndex: Int = 0,
        isCancelled: @escaping ImageCancellationProbe
    ) -> NSImage? {
        guard !isCancelled() else { return nil }
        if url.pathExtension.lowercased() == "pdf" {
            return decodePDF(url: url, pageIndex: pageIndex, maxPixelSize: maxPixelSize, isCancelled: isCancelled)
        }
        guard let source = imageSource(for: url, isCancelled: isCancelled) else {
            guard url.pathExtension.lowercased() != "sketch" else { return nil }
            return fallbackDecode(url: url, maxPixelSize: min(maxPixelSize, ImageRenderRequest.standardPixelLimit),
                                  isCancelled: isCancelled)
        }
        var target = maxPixelSize
        if target > ImageRenderRequest.standardPixelLimit {
            // Recheck the source here because the file may have changed since
            // the canvas read its dimensions. Use only single-frame PNG/JPEG.
            let type = CGImageSourceGetType(source) as String?
            let size: CGSize?
            if (type == UTType.png.identifier || type == UTType.jpeg.identifier),
               CGImageSourceGetCount(source) == 1,
               let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
                size = orientedPixelSize(from: properties)
            } else {
                size = nil
            }
            target = min(target, ImageRenderRequest.pixelLimit(for: url, sourcePixelSize: size))
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: target
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary), !isCancelled() else {
            return fallbackDecode(url: url, maxPixelSize: min(target, ImageRenderRequest.standardPixelLimit),
                                  isCancelled: isCancelled)
        }
        if target > ImageRenderRequest.standardPixelLimit {
            // Keep the native pixels as a bitmap rep. AppKit can otherwise
            // create a Retina-sized cache of the entire long image.
            let bitmap = NSBitmapImageRep(cgImage: cgImage)
            let image = NSImage(size: bitmap.size)
            image.cacheMode = .never
            image.addRepresentation(bitmap)
            return image
        }
        return NSImage(cgImage: cgImage, size: .zero)
    }

    private static func decodePDF(
        url: URL, pageIndex: Int, maxPixelSize: Int,
        isCancelled: ImageCancellationProbe
    ) -> NSImage? {
        guard !isCancelled() else { return nil }
        let metrics = ImageRenderMetrics.shared
        let openStart = metrics.map { _ in ProcessInfo.processInfo.systemUptime }
        let document = openPDFDocument(for: url, isCancelled: isCancelled)
        let openedAt = openStart.map { _ in ProcessInfo.processInfo.systemUptime }
        guard let document, document.isUnlocked,
              (0..<document.numberOfPages).contains(pageIndex),
              let page = document.page(at: pageIndex + 1), let size = pdfPageSize(page),
              !isCancelled() else { return nil }
        let longestEdge = max(size.width, size.height)
        let target = CGFloat(max(1, min(maxPixelSize, 5_120)))
        let width = max(1, Int((size.width / longestEdge * target).rounded()))
        let height = max(1, Int((size.height / longestEdge * target).rounded()))
        let scaleX = CGFloat(width) / size.width
        let scaleY = CGFloat(height) / size.height
        guard scaleX.isFinite, scaleY.isFinite else { return nil }
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(rect)
        // getDrawingTransform centres small pages without enlarging them.
        // First map crop/rotation into page points, then explicitly scale those
        // points to the bitmap; otherwise Retina/zoom renders acquire white rails.
        context.scaleBy(x: scaleX, y: scaleY)
        context.concatenate(page.getDrawingTransform(
            .cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true
        ))
        guard !isCancelled() else { return nil }
        let drawStart = metrics.map { _ in ProcessInfo.processInfo.systemUptime }
        context.drawPDFPage(page)
        if let openStart, let openedAt, let drawStart {
            metrics?.recordPDF(open: openedAt - openStart, draw: ProcessInfo.processInfo.systemUptime - drawStart)
        }
        guard !isCancelled(), let bitmap = context.makeImage() else { return nil }
        return NSImage(cgImage: bitmap, size: .zero)
    }

    private static func imageSource(for url: URL, isCancelled: @escaping ImageCancellationProbe) -> CGImageSource? {
        guard !isCancelled() else { return nil }
        if url.pathExtension.lowercased() == "sketch" {
            return SketchPreviewExtractor.previewData(from: url, isCancelled: isCancelled)
                .flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
        }
        guard !isCancelled() else { return nil }
        return CGImageSourceCreateWithURL(url as CFURL, nil)
    }

    /// Some system-provided formats, such as PDFs, do not always create an ImageIO source.
    /// Rasterise their fallback at the requested size rather than retaining an unbounded image.
    private static func fallbackDecode(
        url: URL,
        maxPixelSize: Int,
        isCancelled: @escaping ImageCancellationProbe
    ) -> NSImage? {
        guard !isCancelled(), fallbackSourceIsWithinBudget(url),
              let source = sourceImage(for: url, isCancelled: isCancelled), !isCancelled() else { return nil }
        let sourceSize = source.size
        let sourcePixels = sourceSize.width * sourceSize.height
        guard sourceSize.width > 0, sourceSize.height > 0,
              sourcePixels.isFinite,
              sourcePixels <= CGFloat(maximumFallbackSourcePixels) else { return nil }
        let scale = min(1, CGFloat(maxPixelSize) / max(sourceSize.width, sourceSize.height))
        let width = max(1, Int((sourceSize.width * scale).rounded(.up)))
        let height = max(1, Int((sourceSize.height * scale).rounded(.up)))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

        guard !isCancelled() else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        source.draw(in: NSRect(x: 0, y: 0, width: width, height: height), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard !isCancelled() else { return nil }
        guard let cgImage = bitmap.cgImage else { return nil }
        return NSImage(cgImage: cgImage, size: .zero)
    }

    private static func fallbackSourceIsWithinBudget(_ url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let byteCount = (attributes[.size] as? NSNumber)?.intValue,
              byteCount > 0,
              byteCount <= maximumFallbackSourceBytes else { return false }
        return true
    }
}
