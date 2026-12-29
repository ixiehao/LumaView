import Foundation
import ImageIO
import SwiftUI

/// A compact, value-only snapshot of one file's metadata. It is intentionally
/// created only when the inspector is opened: browsing never indexes EXIF or
/// keeps metadata for other files in memory.
struct ImageInformation: Equatable, Sendable {
    let fileName: String
    let fileFormat: String
    let fileSize: Int?
    let pixelWidth: Int?
    let pixelHeight: Int?
    let capturedAt: String?
    let camera: String?
    let lens: String?
    let exposure: String?
    let aperture: String?
    let iso: String?
    let focalLength: String?
    let shutterCount: UInt32?
    var pdfPageNumber: Int? = nil
    var pdfPageCount: Int? = nil
    var pdfPageSize: CGSize? = nil

    var hasEXIF: Bool {
        shutterCount != nil || [capturedAt, camera, lens, exposure, aperture, iso, focalLength].contains { $0 != nil }
    }

    var dimensions: String? {
        guard let pixelWidth, let pixelHeight else { return nil }
        return "\(pixelWidth) × \(pixelHeight)"
    }

    var formattedFileSize: String? {
        guard let fileSize else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file)
    }
}

enum ImageInformationReader {
    /// Image I/O reads the container header and EXIF dictionary without decoding
    /// image pixels. This is the same native metadata path used by the viewer's
    /// dimension probe, but it runs only after an explicit information request.
    static func read(
        from url: URL, pageIndex: Int = 0, isCancelled: @escaping ImageCancellationProbe = { false }
    ) -> ImageInformation {
        let fileValues = try? url.resourceValues(forKeys: [.fileSizeKey])
        let fileExtension = url.pathExtension.lowercased()
        let source = ["pdf", "sketch"].contains(fileExtension) || isCancelled()
            ? nil : CGImageSourceCreateWithURL(url as CFURL, nil)
        let properties = source.flatMap {
            CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any]
        }
        let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = properties?[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        // Sketch documents display their bundled preview, whose dimensions
        // come from the same bounded extractor used by the canvas.
        let pixelSize = fileExtension == "sketch"
            ? ImageDecoder.pixelSize(for: url, isCancelled: isCancelled)
            : properties.flatMap { ImageDecoder.orientedPixelSize(from: $0) }

        let make = string(in: tiff, for: kCGImagePropertyTIFFMake)
        let model = string(in: tiff, for: kCGImagePropertyTIFFModel)
        let camera = [make, model].compactMap { $0 }.joined(separator: " ")

        var information = ImageInformation(
            fileName: url.lastPathComponent,
            fileFormat: displayFormat(for: url),
            fileSize: fileValues?.fileSize,
            pixelWidth: pixelSize.flatMap { Int(exactly: $0.width) },
            pixelHeight: pixelSize.flatMap { Int(exactly: $0.height) },
            capturedAt: formattedCaptureDate(string(in: exif, for: kCGImagePropertyExifDateTimeOriginal)),
            camera: camera.isEmpty ? nil : camera,
            lens: string(in: exif, for: kCGImagePropertyExifLensModel),
            exposure: formattedExposure(number(in: exif, for: kCGImagePropertyExifExposureTime)),
            aperture: formattedAperture(number(in: exif, for: kCGImagePropertyExifFNumber)),
            iso: formattedISO(exif?[kCGImagePropertyExifISOSpeedRatings]),
            focalLength: formattedFocalLength(number(in: exif, for: kCGImagePropertyExifFocalLength)),
            shutterCount: nikonShutterCount(in: properties) ?? CameraShutterCount.read(from: url, make: make, model: model)
        )
        if fileExtension == "pdf",
           let metadata = ImageDecoder.documentMetadata(for: url, pageIndex: pageIndex, isCancelled: isCancelled) {
            information.pdfPageNumber = metadata.pixelSize == nil ? nil : pageIndex + 1
            information.pdfPageCount = metadata.pageCount
            information.pdfPageSize = metadata.pixelSize
        }
        return information
    }

    private static func string(in dictionary: [CFString: Any]?, for key: CFString) -> String? {
        guard let value = dictionary?[key] as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func number(in dictionary: [CFString: Any]?, for key: CFString) -> Double? {
        guard let value = dictionary?[key] as? NSNumber else { return nil }
        let number = value.doubleValue
        return number.isFinite && number > 0 ? number : nil
    }

    private static func nikonShutterCount(in properties: [CFString: Any]?) -> UInt32? {
        let nikon = properties?[kCGImagePropertyMakerNikonDictionary] as? [CFString: Any]
        guard let count = nikon?[kCGImagePropertyMakerNikonShutterCount] as? NSNumber,
              CFGetTypeID(count) != CFBooleanGetTypeID() else { return nil }
        return UInt32(exactly: count.doubleValue)
    }

    private static func displayFormat(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "jpg", "jpeg": return "JPEG"
        case "tif", "tiff": return "TIFF"
        case "heic", "heif": return "HEIF"
        case "png": return "PNG"
        case "gif": return "GIF"
        case "webp": return "WebP"
        case "avif": return "AVIF"
        case "pdf": return "PDF"
        default:
            let extensionName = url.pathExtension.uppercased()
            return extensionName.isEmpty ? "—" : extensionName
        }
    }

    private static func formattedCaptureDate(_ rawValue: String?) -> String? {
        guard let rawValue else { return nil }
        // EXIF's locale-independent canonical format is more reliable than
        // guessing a time zone that is not stored in many camera files.
        guard rawValue.count >= 19 else { return rawValue }
        let prefix = rawValue.prefix(19)
        let components = prefix.split(separator: " ", maxSplits: 1)
        guard components.count == 2 else { return rawValue }
        return "\(components[0].replacingOccurrences(of: ":", with: "-")) \(components[1])"
    }

    static func formattedExposure(_ seconds: Double?) -> String? {
        guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
        if seconds < 1 {
            let reciprocal = (1 / seconds).rounded()
            // Use familiar shutter fractions only when they preserve the exposure.
            // Rounding every reciprocal turns 0.8 seconds into an incorrect 1/1 s.
            if reciprocal.isFinite, abs((1 / reciprocal) - seconds) <= seconds * 0.01 {
                return "1/\(formattedDecimal(reciprocal)) s"
            }
            return "\(String(format: "%.3g", seconds)) s"
        }
        return "\(formattedDecimal(seconds)) s"
    }

    private static func formattedAperture(_ aperture: Double?) -> String? {
        aperture.map { "f/\(formattedDecimal($0))" }
    }

    private static func formattedISO(_ rawValue: Any?) -> String? {
        if let values = rawValue as? [NSNumber], let value = values.first, value.intValue > 0 {
            return String(value.intValue)
        }
        if let value = rawValue as? NSNumber, value.intValue > 0 {
            return String(value.intValue)
        }
        return nil
    }

    private static func formattedFocalLength(_ focalLength: Double?) -> String? {
        focalLength.map { "\(formattedDecimal($0)) mm" }
    }

    static func formattedDecimal(_ value: Double) -> String {
        // Metadata is untrusted: finite Double values may still lie outside
        // Int's range. Formatting directly avoids a conversion trap.
        if value.rounded() == value { return String(format: "%.0f", value) }
        return String(format: "%.1f", value)
    }
}

/// A deliberately compact inspector: general file facts are always available;
/// camera rows appear only when the source really contains EXIF data.
struct ImageInformationInspector: View {
    static let maximumPreferredWidth: CGFloat = 340
    static let maximumPreferredHeight: CGFloat = 560

    let information: ImageInformation
    let l: L10n
    let contentSize: CGSize
    private let content: ImageInformationContent

    init(information: ImageInformation, l: L10n, visibleScreenSize: CGSize, maximumContentHeight: CGFloat? = nil) {
        self.information = information
        self.l = l
        // Reserve room for the menu bar, toolbar anchor and popover chrome.
        let widthLimit = max(1, min(Self.maximumPreferredWidth, visibleScreenSize.width - 48))
        let heightLimit = max(1, min(
            Self.maximumPreferredHeight, visibleScreenSize.height - 96,
            maximumContentHeight ?? Self.maximumPreferredHeight
        ))
        let content = ImageInformationContent(information: information, l: l, widthLimit: widthLimit)
        self.content = content

        // Measure the height only after fixing the width. Unconstrained hosting
        // view fitting sizes can differ across macOS versions and languages.
        let width = content.preferredWidth
        let measuringView = NSHostingView(rootView: content.frame(width: width))
        let measuredHeight = measuringView.fittingSize.height
        let height = measuredHeight.isFinite && measuredHeight > 0 ? ceil(measuredHeight) : heightLimit
        contentSize = CGSize(width: width, height: min(max(100, height), heightLimit))
    }

    var body: some View {
        ScrollView(.vertical) {
            content
        }
        .frame(width: contentSize.width, height: contentSize.height)
        .accessibilityIdentifier("image.informationInspector")
    }
}

private struct ImageInformationContent: View {
    private static let padding: CGFloat = 16
    private static let columnSpacing: CGFloat = 14
    private let calloutFont = NSFont.preferredFont(forTextStyle: .callout)

    let information: ImageInformation
    let l: L10n
    let widthLimit: CGFloat

    var preferredWidth: CGFloat {
        let sections = [fileRows(for: information), exifRows(for: information)]
        let rowWidth = sections.map { rows in
            labelWidth(for: rows) + Self.columnSpacing + (rows.map { textWidth($0.1) }.max() ?? 0)
        }.max() ?? 0
        let titleWidth = textWidth(l.text("metadata.title"))
        let noteWidth = information.hasEXIF || information.fileFormat == "PDF" ? 0 : textWidth(l.text("metadata.noExif"))
        return min(widthLimit, max(220, ceil(max(rowWidth, titleWidth, noteWidth) + 2 * Self.padding)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(l.text("metadata.title"))
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)

            informationSection(
                title: l.text("metadata.fileSection"),
                rows: fileRows(for: information),
                allowsFirstValueWrapping: true
            )

            if information.hasEXIF {
                informationSection(
                    title: l.text("metadata.exifSection"),
                    rows: exifRows(for: information)
                )
            } else if information.fileFormat != "PDF" {
                Text(l.text("metadata.noExif"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Self.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.locale, l.language.locale)
    }

    private func textWidth(_ string: String) -> CGFloat {
        (string as NSString).size(withAttributes: [.font: calloutFont]).width
    }

    private func labelWidth(for rows: [(String, String)]) -> CGFloat {
        ceil(rows.map { textWidth($0.0) }.max() ?? 0)
    }

    private func informationSection(
        title: String,
        rows: [(String, String)],
        allowsFirstValueWrapping: Bool = false
    ) -> some View {
        // Long translations must wrap while leaving enough room for values.
        let availableWidth = max(1, preferredWidth - 2 * Self.padding - Self.columnSpacing)
        let labelWidth = min(labelWidth(for: rows), floor(availableWidth * 0.45))
        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            VStack(alignment: .leading, spacing: 7) {
                ForEach(rows.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: Self.columnSpacing) {
                        Text(rows[index].0)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: labelWidth, alignment: .leading)
                        Text(rows[index].1)
                            .textSelection(.enabled)
                            .lineLimit(allowsFirstValueWrapping && index == 0 ? nil : 2)
                            .truncationMode(.middle)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .font(.callout)
        }
    }

    private func fileRows(for information: ImageInformation) -> [(String, String)] {
        let pagePosition: String? = information.pdfPageNumber.flatMap { page in
            information.pdfPageCount.map { l.text("pdf.pagePosition", page, $0) }
        }
        let pageSize = information.pdfPageSize.map {
            "\(ImageInformationReader.formattedDecimal($0.width)) × \(ImageInformationReader.formattedDecimal($0.height)) pt"
        }
        return compactRows([
            (l.text("metadata.name"), information.fileName),
            (l.text("metadata.format"), information.fileFormat),
            (l.text("metadata.dimensions"), information.dimensions),
            (l.text("metadata.page"), pagePosition),
            (l.text("metadata.pageSize"), pageSize),
            (l.text("metadata.fileSize"), information.formattedFileSize)
        ])
    }

    private func exifRows(for information: ImageInformation) -> [(String, String)] {
        compactRows([
            (l.text("metadata.capturedAt"), information.capturedAt),
            (l.text("metadata.camera"), information.camera),
            (l.text("metadata.lens"), information.lens),
            (l.text("metadata.exposure"), information.exposure),
            (l.text("metadata.aperture"), information.aperture),
            (l.text("metadata.iso"), information.iso),
            (l.text("metadata.focalLength"), information.focalLength),
            (l.text("metadata.shutterCount"), information.shutterCount?.formatted(.number.locale(l.language.locale)))
        ])
    }

    private func compactRows(_ rows: [(String, String?)]) -> [(String, String)] {
        rows.compactMap { label, value in value.map { (label, $0) } }
    }
}
