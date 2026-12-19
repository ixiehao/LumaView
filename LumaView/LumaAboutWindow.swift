import AppKit
import SwiftUI

struct LumaAboutVersion {
    let number: String?
    let build: String?

    init(bundle: Bundle) {
        self.init(
            version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            build: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        )
    }

    init(version: String?, build: String?) {
        let version = version?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let build = build?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        number = version.isEmpty ? (build.isEmpty ? nil : build) : version
        self.build = build.isEmpty || build == number ? nil : build
    }

    var copyText: String? {
        number.map { "LumaView \($0)" + (build.map { " (\($0))" } ?? "") }
    }
}

enum LumaAboutLicense: String, CaseIterable, Identifiable {
    case lumaView = "LumaView"
    case tablerIcons = "Tabler Icons"

    var id: Self { self }
    var noticeTitle: String { self == .tablerIcons ? "MIT · \(LumaIconKind.tablerVersion)" : "MIT" }

    func licenseText(in bundle: Bundle = .main) -> String? {
        let name = self == .lumaView ? "LICENSE" : "Tabler-Icons-LICENSE"
        let fileExtension = self == .lumaView ? nil : "txt"
        guard let url = bundle.url(forResource: name, withExtension: fileExtension) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}

enum LumaAboutControl: Hashable {
    case copyVersion, website, source, reportIssue, developer, licenses

    func destination(for language: AppLanguage) -> URL? {
        switch self {
        case .website: LumaViewProjectLinks.website(for: language)
        case .source: LumaViewProjectLinks.repository
        case .reportIssue: LumaViewProjectLinks.issues
        case .developer: LumaViewProjectLinks.developer
        case .copyVersion, .licenses: nil
        }
    }
}

@MainActor
final class LumaAboutActions: ObservableObject {
    @Published var showingLicenses = false
    @Published var copied = false
    var focusedControl: LumaAboutControl?
    private let pasteboard: NSPasteboard
    private let openURL: (URL) -> Void

    init(pasteboard: NSPasteboard = .general, openURL: @escaping (URL) -> Void = { _ = NSWorkspace.shared.open($0) }) {
        self.pasteboard = pasteboard
        self.openURL = openURL
    }

    func copy(_ value: String) {
        pasteboard.clearContents()
        copied = pasteboard.setString(value, forType: .string)
    }

    func activate(_ control: LumaAboutControl, language: AppLanguage, version: LumaAboutVersion) {
        switch control {
        case .copyVersion:
            if let value = version.copyText { copy(value) }
        case .licenses:
            showingLicenses = true
        default:
            if let url = control.destination(for: language) { openURL(url) }
        }
    }
}

@MainActor
final class LumaAboutWindow: NSWindow {
    private let hosting: NSHostingView<LumaAboutView>
    private let actions: LumaAboutActions

    init(localization: L10n, appearance: AppAppearance, actions: LumaAboutActions? = nil) {
        let actions = actions ?? LumaAboutActions()
        self.actions = actions
        hosting = NSHostingView(rootView: LumaAboutView(
            localization: L10n(language: localization.language.resolvedLanguage),
            version: LumaAboutVersion(bundle: .main),
            actions: actions
        ))
        super.init(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        titleVisibility = .hidden
        contentView = hosting
        applyPreferences(localization: localization, appearance: appearance)
        setContentSize(hosting.fittingSize)
        center()
    }

    func applyPreferences(localization: L10n, appearance: AppAppearance) {
        self.appearance = appearance.nsAppearance
        title = localization.text("about.menu")
        let language = localization.language.resolvedLanguage
        guard language != hosting.rootView.localization.language else { return }
        hosting.rootView.localization = L10n(language: language)
        setContentSize(hosting.fittingSize)
    }

    override func cancelOperation(_ sender: Any?) {
        if attachedSheet == nil { close() }
    }

    override func sendEvent(_ event: NSEvent) {
        // The SwiftUI focusable wrapper takes Tab focus but can consume
        // Return and Space without activating the wrapped control.
        guard attachedSheet == nil, event.type == .keyDown,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              [36, 49, 76].contains(event.keyCode), let control = actions.focusedControl else {
            super.sendEvent(event)
            return
        }
        if !event.isARepeat {
            actions.activate(control, language: hosting.rootView.localization.language, version: hosting.rootView.version)
        }
    }
}

private struct LumaAboutView: View {
    var localization: L10n
    let version: LumaAboutVersion
    @ObservedObject var actions: LumaAboutActions
    @FocusState private var focusedControl: LumaAboutControl?

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text("LumaView")
                    .font(.system(size: 24, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                if let number = version.number, let copyText = version.copyText {
                    versionRow(number: number, copyText: copyText)
                }
            }

            Text(localization.text("about.description"))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                projectLink("about.website", label: localization.text("about.website"), control: .website)
                projectLink("about.source", label: localization.text("about.source"), control: .source)
                projectLink("about.reportIssue", label: localization.text("about.reportIssue"), control: .reportIssue)
            }

            Divider()

            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Text(localization.text("about.developer"))
                        .foregroundStyle(.secondary)
                    projectLink("about.developer", label: "ixiehao", control: .developer)
                }
                Spacer(minLength: 0)
                Button(localization.text("about.license")) { actions.showingLicenses = true }
                    .buttonStyle(.link)
                    .focusable()
                    .focused($focusedControl, equals: .licenses)
                    .accessibilityIdentifier("about.licenses")
            }
            .font(.caption)
        }
        .font(.callout)
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: 380)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: focusedControl) { actions.focusedControl = $0 }
        .sheet(isPresented: $actions.showingLicenses) {
            LumaAboutLicensesView(localization: localization)
        }
    }

    @ViewBuilder
    private func projectLink(_ id: String, label: String, control: LumaAboutControl) -> some View {
        if let destination = control.destination(for: localization.language) {
            Link(label, destination: destination)
                .focusable()
                .focused($focusedControl, equals: control)
                .accessibilityIdentifier(id)
        }
    }

    private func versionRow(number: String, copyText: String) -> some View {
        let label = version.build.map { localization.text("about.versionBuild", number, $0) }
            ?? localization.text("about.version", number)
        return HStack(spacing: 8) {
            Text(label)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("about.version")
            Button(localization.text(actions.copied ? "about.versionCopied" : "about.copyVersion")) {
                actions.copy(copyText)
            }
            .controlSize(.small)
            .focusable()
            .focused($focusedControl, equals: .copyVersion)
            .accessibilityLabel(localization.text("about.copyVersion"))
            .accessibilityValue(actions.copied ? localization.text("about.versionCopied") : "")
            .accessibilityIdentifier("about.copyVersion")
        }
        .task(id: actions.copied) {
            if actions.copied, (try? await Task.sleep(nanoseconds: 1_800_000_000)) != nil {
                actions.copied = false
            }
        }
    }
}

private struct LumaAboutLicensesView: View {
    let localization: L10n
    @Environment(\.dismiss) private var dismiss
    @State private var license = LumaAboutLicense.lumaView

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localization.text("about.license"))
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)

            Picker(localization.text("about.license"), selection: $license) {
                ForEach(LumaAboutLicense.allCases) { license in
                    Text(license.rawValue).tag(license)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            Text(license.noticeTitle)
                .font(.headline)
            ScrollView {
                Text(license.licenseText() ?? localization.text("about.licenseUnavailable"))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 6)
                    .accessibilityIdentifier("about.licenseText")
            }
            .id(license)
            .frame(height: 210)

            HStack {
                Spacer()
                Button(localization.text("system.item.close")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("about.closeLicenses")
            }
        }
        .padding(22)
        .frame(width: 420)
    }
}
