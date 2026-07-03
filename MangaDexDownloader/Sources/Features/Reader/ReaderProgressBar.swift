import SwiftUI

struct ReaderProgressBar: View {
    @Bindable var reader: ReaderModel
    @State private var dragging = false

    private let accent = Color(red: 10 / 255, green: 132 / 255, blue: 1)
    private let accentLight = Color(red: 88 / 255, green: 176 / 255, blue: 1)
    private let grooveThickness: CGFloat = 8
    private let trackCross: CGFloat = 34
    private let knobRadius: CGFloat = 11

    private var total: Int { reader.pageURLs.count }
    private var isVertical: Bool { reader.pageMode == .verticalScroll }
    private var page: Int { reader.currentPage }
    private var ratio: Double { total > 1 ? Double(page) / Double(total - 1) : 0 }

    private var stride: Int { reader.pageMode == .double ? 2 : 1 }
    private var base: Int { reader.pageMode == .double ? page - page % 2 : page }
    private var lastBase: Int {
        guard total > 0 else { return 0 }
        return reader.pageMode == .double ? (total - 1) - (total - 1) % 2 : total - 1
    }
    private var canPrev: Bool { base > 0 }
    private var canNext: Bool { base + stride < total }

    var body: some View {
        if total > 0 {
            pill
                .background {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.5), radius: 24, y: 14)
                }
                .frame(maxWidth: isVertical ? nil : 720, maxHeight: isVertical ? 620 : nil)
                .animation(dragging ? nil : .easeOut(duration: 0.18), value: reader.currentPage)
        }
    }

    private var mirrored: Bool { !isVertical && reader.isRTL }

    @ViewBuilder
    private var pill: some View {
        if isVertical {
            VStack(spacing: 6) {
                firstButton; prevButton; currentLabel; track; totalLabel; nextButton; lastButton
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
        } else if mirrored {
            HStack(spacing: 6) {
                lastButton; nextButton; totalLabel; track; currentLabel; prevButton; firstButton
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        } else {
            HStack(spacing: 6) {
                firstButton; prevButton; currentLabel; track; totalLabel; nextButton; lastButton
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
    }

    private var startIcon: String { isVertical ? "arrow.up.to.line" : (mirrored ? "chevron.right.to.line" : "chevron.left.to.line") }
    private var prevIcon: String { isVertical ? "chevron.up" : (mirrored ? "chevron.right" : "chevron.left") }
    private var nextIcon: String { isVertical ? "chevron.down" : (mirrored ? "chevron.left" : "chevron.right") }
    private var endIcon: String { isVertical ? "arrow.down.to.line" : (mirrored ? "chevron.left.to.line" : "chevron.right.to.line") }

    private var firstButton: some View {
        DockButton(system: startIcon, enabled: canPrev) { reader.pageBecameVisible(0) }
    }
    private var prevButton: some View {
        DockButton(system: prevIcon, enabled: canPrev) { reader.pageBecameVisible(base - stride) }
    }
    private var nextButton: some View {
        DockButton(system: nextIcon, enabled: canNext) { reader.pageBecameVisible(base + stride) }
    }
    private var lastButton: some View {
        DockButton(system: endIcon, enabled: canNext) { reader.pageBecameVisible(lastBase) }
    }
    private var currentLabel: some View { pageLabel("\(page + 1)", primary: true) }
    private var totalLabel: some View { pageLabel("\(total)", primary: false) }

    private var track: some View {
        GeometryReader { geo in
            let length = isVertical ? geo.size.height : geo.size.width
            let display = isVertical ? ratio : (reader.isRTL ? 1 - ratio : ratio)
            let center = knobRadius + display * max(0, length - 2 * knobRadius)
            let fillLength = mirrored ? length - center : center
            ZStack(alignment: fillAlignment) {
                Capsule()
                    .fill(Color.white.opacity(0.14))
                    .frame(width: isVertical ? grooveThickness : geo.size.width,
                           height: isVertical ? geo.size.height : grooveThickness)
                Capsule()
                    .fill(LinearGradient(colors: [accent, accentLight],
                                         startPoint: isVertical ? .top : .leading,
                                         endPoint: isVertical ? .bottom : .trailing))
                    .frame(width: isVertical ? grooveThickness : fillLength,
                           height: isVertical ? fillLength : grooveThickness)
                    .shadow(color: accent.opacity(0.5), radius: 6)
                knob
                    .position(x: isVertical ? geo.size.width / 2 : center,
                              y: isVertical ? center : geo.size.height / 2)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(drag(size: geo.size))
        }
        .frame(maxWidth: isVertical ? nil : .infinity, maxHeight: isVertical ? .infinity : nil)
        .frame(width: isVertical ? trackCross : nil, height: isVertical ? nil : trackCross)
    }

    private var knob: some View {
        Circle()
            .fill(Color.white)
            .frame(width: 22, height: 22)
            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
            .overlay(Circle().stroke(accent.opacity(0.28), lineWidth: dragging ? 6 : 0))
            .overlay {
                if dragging {
                    Text("Page \(page + 1)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(accent.opacity(0.94), in: Capsule())
                        .fixedSize()
                        .offset(x: isVertical ? -52 : 0, y: isVertical ? 0 : -30)
                }
            }
    }

    private var fillAlignment: Alignment {
        if isVertical { return .top }
        return reader.isRTL ? .trailing : .leading
    }

    private func pageLabel(_ text: String, primary: Bool) -> some View {
        Text(text)
            .font(.system(size: primary ? 14 : 13, weight: primary ? .bold : .semibold))
            .foregroundStyle(Color.white.opacity(primary ? 0.95 : 0.45))
            .monospacedDigit()
            .lineLimit(1)
            .frame(width: 36)
    }

    private func drag(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard total > 1 else { return }
                dragging = true
                let span = isVertical ? size.height : size.width
                let raw = min(max((isVertical ? value.location.y : value.location.x) / max(span, 1), 0), 1)
                let scrubbed = (!isVertical && reader.isRTL) ? 1 - raw : raw
                let target = min(max(Int((scrubbed * Double(total - 1)).rounded()), 0), total - 1)
                if target != reader.currentPage { reader.pageBecameVisible(target) }
            }
            .onEnded { _ in dragging = false }
    }
}

private struct DockButton: View {
    let system: String
    let enabled: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(enabled ? 0.8 : 0.3))
                .frame(width: 34, height: 34)
                .background(Color.white.opacity(hovering && enabled ? 0.14 : 0.06),
                            in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hovering = $0 }
    }
}

#if DEBUG
#Preview("Progress Bar") {
    HStack(spacing: 60) {
        ReaderProgressBar(reader: AppModel.readerPreview(pageMode: .single).reader)
            .frame(width: 640)
        ReaderProgressBar(reader: AppModel.readerPreview(pageMode: .verticalScroll).reader)
            .frame(height: 460)
    }
    .padding(50)
    .background(Color(red: 0.07, green: 0.07, blue: 0.09))
}
#endif
