@preconcurrency import AppKit
import Foundation
import SwiftUI

/// Update metadata is deliberately kept separate from image browsing. The app
/// only asks GitHub for public release metadata; no file paths, images, or
/// other personal data are ever sent from LumaView.
struct ReleaseVersion: Comparable, Equatable, Sendable {
    let major: Int
    let minor: Int
    let patch: Int

    init?(tag: String) {
        let raw = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        let version = raw.hasPrefix("v") ? String(raw.dropFirst()) : raw
        let components = version.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count == 3,
              let major = Int(components[0]),
              let minor = Int(components[1]),
              let patch = Int(components[2]),
              major >= 0, minor >= 0, patch >= 0 else { return nil }
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

struct AvailableUpdate: Equatable, Sendable {
    let version: String
    let downloadURL: URL
}

struct GitHubRelease: Decodable {
    let tagName: String
    let htmlURL: URL
    let draft: Bool
    let prerelease: Bool

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case draft, prerelease
    }

    func stableVersion(expectedRepositoryPath: String) -> ReleaseVersion? {
        guard !draft,
              !prerelease,
              let releaseVersion = ReleaseVersion(tag: tagName),
              htmlURL.scheme == "https",
              htmlURL.host == "github.com",
              htmlURL.port == nil, htmlURL.user == nil, htmlURL.password == nil,
              htmlURL.path.hasPrefix("/\(expectedRepositoryPath)/releases/") else { return nil }
        return releaseVersion
    }

    func update(
        newerThan installedVersion: ReleaseVersion,
        expectedRepositoryPath: String
    ) -> AvailableUpdate? {
        guard let releaseVersion = stableVersion(expectedRepositoryPath: expectedRepositoryPath),
              installedVersion < releaseVersion else { return nil }
        return AvailableUpdate(version: tagName, downloadURL: htmlURL)
    }
}

enum UpdateCheckNotice: Equatable {
    case available
    case upToDate
    case unavailable
    case downloadUnavailable
}

/// Keep these endpoints in one place. `repositorySlug` must be changed when
/// the project is published; the app validates every returned download link
/// against this exact repository before making it clickable.
enum LumaViewProjectLinks {
    static let developer = URL(string: "https://github.com/ixiehao")!
    static let repositorySlug = "ixiehao/LumaView"
    static let repository = URL(string: "https://github.com/\(repositorySlug)")!
    static let issues = URL(string: "https://github.com/\(repositorySlug)/issues/new/choose")!
    static let releases = URL(string: "https://github.com/\(repositorySlug)/releases")!
    static let latestReleaseAPI = URL(string: "https://api.github.com/repos/\(repositorySlug)/releases/latest")!
    static let latestReleasePage = URL(string: "https://github.com/\(repositorySlug)/releases/latest")!

    static func website(for language: AppLanguage) -> URL {
        let root = "https://ixiehao.github.io/LumaView/"
        let language = language.resolvedLanguage
        if language == .english { return URL(string: root)! }
        let route = language == .chinese ? "zh" : language.localizationCode ?? "en"
        return URL(string: root + route + "/")!
    }
}

@MainActor
final class UpdateChecker: ObservableObject {
    @Published private(set) var availableUpdate: AvailableUpdate?
    @Published private(set) var notice: UpdateCheckNotice?

    private let session: URLSession
    private let currentVersion: ReleaseVersion
    private let releaseURL: URL
    private let expectedRepositoryPath: String
    private let defaults: UserDefaults
    private let lastCheckedDefaultsKey: String
    private let now: () -> Date
    @Published private(set) var isChecking = false
    @Published private(set) var dismissedUpdateVersion: String?
    var noticeHandler: ((UpdateCheckNotice) -> Void)?
    private var shouldAnnounceResult = false
    private(set) weak var noticeWindow: NSWindow?
    private var lastCheckedAt: Date?
    private let openURL: (URL) -> Bool
    private let quitApplication: () -> Void

    private static let checkInterval: TimeInterval = 12 * 60 * 60
    nonisolated static let defaultLastCheckedDefaultsKey = "luma.update.last-checked-at"

    init(
        currentVersion: ReleaseVersion? = nil,
        session: URLSession = .shared,
        releaseURL: URL = LumaViewProjectLinks.latestReleaseAPI,
        expectedRepositoryPath: String = LumaViewProjectLinks.repositorySlug,
        defaults: UserDefaults = .standard,
        lastCheckedDefaultsKey: String = UpdateChecker.defaultLastCheckedDefaultsKey,
        now: @escaping () -> Date = Date.init,
        openURL: ((URL) -> Bool)? = nil,
        quitApplication: (() -> Void)? = nil
    ) {
        self.currentVersion = currentVersion ?? Self.installedVersion
        self.session = session
        self.releaseURL = releaseURL
        self.expectedRepositoryPath = expectedRepositoryPath
        self.defaults = defaults
        self.lastCheckedDefaultsKey = lastCheckedDefaultsKey
        self.now = now
        self.openURL = openURL ?? { NSWorkspace.shared.open($0) }
        self.quitApplication = quitApplication ?? { NSApp.terminate(nil) }
        self.lastCheckedAt = defaults.object(forKey: lastCheckedDefaultsKey) as? Date
    }

    var hasUpdate: Bool { availableUpdate != nil }

    var showsUpdateBanner: Bool {
        availableUpdate.map { $0.version != dismissedUpdateVersion } ?? false
    }

    func dismissBanner() { dismissedUpdateVersion = availableUpdate?.version }

    func checkForUpdate(force: Bool = false, announceResult: Bool = false) async {
        if announceResult, !shouldAnnounceResult { noticeWindow = NSApp.keyWindow }
        if isChecking {
            shouldAnnounceResult = shouldAnnounceResult || announceResult
            return
        }
        if !force, let lastCheckedAt {
            let elapsed = now().timeIntervalSince(lastCheckedAt)
            if elapsed >= 0, elapsed < Self.checkInterval { return }
        }

        isChecking = true
        shouldAnnounceResult = announceResult
        var outcome: UpdateCheckNotice = .unavailable
        defer {
            let completedAt = now()
            lastCheckedAt = completedAt
            defaults.set(completedAt, forKey: lastCheckedDefaultsKey)
            isChecking = false
            let announce = shouldAnnounceResult
            shouldAnnounceResult = false
            if announce {
                notice = outcome
                noticeHandler?(outcome)
            }
        }

        var request = URLRequest(url: releaseURL)
        request.timeoutInterval = 10
        request.setValue("LumaView update checker", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            if let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
               let release = try? JSONDecoder().decode(GitHubRelease.self, from: data),
               release.stableVersion(expectedRepositoryPath: expectedRepositoryPath) != nil {
                availableUpdate = release.update(newerThan: currentVersion, expectedRepositoryPath: expectedRepositoryPath)
                outcome = availableUpdate == nil ? .upToDate : .available
                return
            }
        } catch {
            // Try the official release-page redirect below if the API is unavailable.
        }

        // GitHub's unauthenticated API can be rate-limited independently of the
        // website. Follow only the official repository's latest-release redirect;
        // an unavailable or unexpected page is never reported as up to date.
        guard releaseURL == LumaViewProjectLinks.latestReleaseAPI,
              expectedRepositoryPath == LumaViewProjectLinks.repositorySlug else { return }
        var fallback = URLRequest(url: LumaViewProjectLinks.latestReleasePage)
        fallback.httpMethod = "HEAD"
        fallback.timeoutInterval = 10
        fallback.setValue("LumaView update checker", forHTTPHeaderField: "User-Agent")
        do {
            let (_, response) = try await session.data(for: fallback)
            guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
                  let url = response.url,
                  url.scheme == "https", url.host == "github.com", url.port == nil,
                  url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return }
            let prefix = "/\(expectedRepositoryPath)/releases/tag/"
            guard url.path.hasPrefix(prefix) else { return }
            let tag = String(url.path.dropFirst(prefix.count))
            guard !tag.contains("/"), let version = ReleaseVersion(tag: tag) else { return }
            availableUpdate = currentVersion < version ? AvailableUpdate(version: tag, downloadURL: url) : nil
            outcome = availableUpdate == nil ? .upToDate : .available
        } catch {
            // Offline or inaccessible services must not interrupt image viewing.
        }
    }

    func dismissNotice() {
        notice = nil
    }

    @discardableResult
    func openDownloadPage() -> Bool {
        guard let downloadURL = availableUpdate?.downloadURL else { return false }
        guard openURL(downloadURL) else {
            notice = .downloadUnavailable
            noticeHandler?(.downloadUnavailable)
            return false
        }
        return true
    }

    @discardableResult
    func openDownloadAndQuit() -> Bool {
        guard openDownloadPage() else { return false }
        quitApplication()
        return true
    }

    private static var installedVersion: ReleaseVersion {
        let rawVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return ReleaseVersion(tag: rawVersion ?? "0.0.0") ?? ReleaseVersion(tag: "0.0.0")!
    }
}

struct UpdateAvailableBanner: View {
    @ObservedObject var checker: UpdateChecker
    let l: L10n

    var body: some View {
        if checker.showsUpdateBanner, let update = checker.availableUpdate {
            HStack(spacing: 10) {
                LumaMark(size: 18)
                Text(l.text("update.available", update.version))
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                Spacer(minLength: 12)
                Button(l.text("update.viewVersion")) {
                    if checker.openDownloadPage() { checker.dismissBanner() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                Button(l.text("update.later")) { checker.dismissBanner() }
                    .buttonStyle(.borderless).controlSize(.small)
            }
            .padding(.horizontal, 16)
            .frame(height: 42)
            .background(Color.accentColor.opacity(0.09))
            .overlay(alignment: .bottom) { Divider().opacity(0.55) }
            .accessibilityElement(children: .contain)
        }
    }
}

/// One presenter for the application, including checks made with no document open.
/// Tests exercise the checker with an injected callback and never display an alert.
@MainActor
final class UpdateNoticePresenter {
    private weak var checker: UpdateChecker?
    private var presenting = false
    init(checker: UpdateChecker) {
        self.checker = checker
        checker.noticeHandler = { [weak self] notice in self?.present(notice) }
    }
    private func present(_ notice: UpdateCheckNotice) {
        guard let checker, !presenting else { return }
        presenting = true
        let window = checker.noticeWindow
        let update = checker.availableUpdate
        Task { @MainActor in
            // A check can finish while an Open dialog is still on screen.
            while NSApp.modalWindow != nil || window?.attachedSheet != nil {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            let language = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "luma.language") ?? "") ?? .automatic
            let l = L10n(language: language)
            let alert = NSAlert()
            alert.messageText = l.text("update.check.title")
            switch notice {
            case .available:
                alert.informativeText = l.text("update.available", update?.version ?? "") + "\n\n" + l.text("update.quitHint")
                alert.addButton(withTitle: l.text("update.viewVersion"))
                alert.addButton(withTitle: l.text("update.later")).keyEquivalent = "\u{1b}"
                alert.addButton(withTitle: l.text("button.downloadAndQuit"))
            case .upToDate:
                alert.informativeText = l.text("update.check.upToDate")
                alert.addButton(withTitle: l.text("button.ok"))
            case .unavailable:
                alert.informativeText = l.text("update.check.unavailable")
                alert.addButton(withTitle: l.text("button.ok"))
            case .downloadUnavailable:
                alert.informativeText = l.text("update.downloadUnavailable")
                alert.addButton(withTitle: l.text("button.ok"))
            }
            checker.dismissNotice()
            let response: NSApplication.ModalResponse
            if let window, window.isVisible {
                response = await withCheckedContinuation { continuation in
                    alert.beginSheetModal(for: window) { continuation.resume(returning: $0) }
                }
            } else {
                response = alert.runModal()
            }
            presenting = false
            guard notice == .available else { return }
            switch response {
            case .alertFirstButtonReturn:
                if checker.openDownloadPage() { checker.dismissBanner() }
            case .alertSecondButtonReturn:
                checker.dismissBanner()
            case .alertThirdButtonReturn:
                checker.openDownloadAndQuit()
            default:
                break
            }
        }
    }
}
