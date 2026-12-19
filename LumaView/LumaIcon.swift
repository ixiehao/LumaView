import SwiftUI

/// Tabler Icons Outline assets for the toolbar and canvas.
enum LumaIconKind: Equatable {
    static let tablerVersion = "3.57.0"

    case previous, next, zoomOut, zoomIn, fit, rotateLeft, rotateRight, information
    case image, previousPage, nextPage

    var tablerAssetName: String {
        switch self {
        case .previous: return "TablerChevronLeft"
        case .next: return "TablerChevronRight"
        case .previousPage: return "TablerChevronUp"
        case .nextPage: return "TablerChevronDown"
        case .zoomOut: return "TablerZoomOut"
        case .zoomIn: return "TablerZoomIn"
        case .fit: return "TablerFocusCentered"
        case .rotateLeft: return "TablerRotateCounterclockwise"
        case .rotateRight: return "TablerRotateClockwise"
        case .information: return "TablerInfoCircle"
        case .image: return "TablerPhoto"
        }
    }
}

struct LumaIcon: View {
    let kind: LumaIconKind
    var size: CGFloat = 16
    var color: Color = .primary

    var body: some View {
        Image(kind.tablerAssetName)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct LumaIconButton: View {
    let kind: LumaIconKind
    let label: String
    var isProminent = false
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            LumaIcon(kind: kind, size: 17, color: foregroundColor)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.34)
        .accessibilityLabel(label)
        .onHover { isHovering = isEnabled && $0 }
    }

    private var foregroundColor: Color {
        if isProminent || isHovering { return .accentColor }
        return .primary
    }
}
