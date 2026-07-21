import SwiftUI
import AppKit

struct ReaderView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var canvasFocused: Bool

    var body: some View {
        @Bindable var reader = model.reader
        NavigationStack {
            HStack(spacing: 0) {
                main(reader)
                ReaderSidebar(reader: reader)
            }
            .background(Color(red: 0.1, green: 0.1, blue: 0.1))
            .navigationTitle("\(reader.mangaTitle) · \(reader.chapterLabel)")
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button(action: reader.close) {
                        Image(systemName: "chevron.left")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { reader.sidebarCollapsed.toggle() } label: {
                        Image(systemName: "sidebar.trailing")
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func main(_ reader: ReaderModel) -> some View {
        canvas(reader)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(red: 0.1, green: 0.1, blue: 0.1))
            .overlay(alignment: reader.pageMode == .verticalScroll ? .trailing : .bottom) {
                if reader.showProgressBar, !reader.loadingPages, reader.error.isEmpty, !reader.pageURLs.isEmpty {
                    ReaderProgressBar(reader: reader)
                        .padding(reader.pageMode == .verticalScroll ? .trailing : .bottom, 22)
                        .padding(reader.pageMode == .verticalScroll ? .vertical : .horizontal, 24)
                }
            }
            .focusable()
            .focused($canvasFocused)
            .focusEffectDisabled()
            .onAppear { canvasFocused = true }
            .onChange(of: reader.chapterIndex) { canvasFocused = true }
            .onChange(of: reader.loadingPages) { _, loading in if !loading { canvasFocused = true } }
            .onKeyPress(.escape) { reader.close(); return .handled }
            .onKeyPress(.leftArrow) { reader.step(forward: reader.isRTL); return .handled }
            .onKeyPress(.rightArrow) { reader.step(forward: !reader.isRTL); return .handled }
            .onKeyPress(.upArrow) { reader.step(forward: false); return .handled }
            .onKeyPress(.downArrow) { reader.step(forward: true); return .handled }
            .onKeyPress(.space) { reader.step(forward: true); return .handled }
    }

    @ViewBuilder
    private func canvas(_ reader: ReaderModel) -> some View {
        if reader.loadingPages {
            ProgressView().controlSize(.large)
        } else if !reader.error.isEmpty {
            ContentUnavailableView("Couldn't load chapter", systemImage: "wifi.exclamationmark", description: Text(reader.error))
        } else if reader.pageURLs.isEmpty {
            ReaderEndOfChapter(reader: reader)
        } else {
            ReaderCanvas(reader: reader)
        }
    }
}

private struct ReaderCanvas: View {
    @Bindable var reader: ReaderModel

    private var pageScrollBinding: Binding<Int?> {
        Binding(
            get: { reader.currentPage },
            set: { if let new = $0, new != reader.currentPage { reader.pageBecameVisible(new) } }
        )
    }

    private let progressBarInset: CGFloat = 84

    var body: some View {
        GeometryReader { proxy in
            let barOnTrailing = reader.pageMode == .verticalScroll
            let inset = reader.showProgressBar ? progressBarInset : 0
            let size = CGSize(
                width: proxy.size.width - (barOnTrailing ? inset : 0),
                height: proxy.size.height - (barOnTrailing ? 0 : inset)
            )
            content(size: size)
                .frame(width: size.width, height: size.height)
                .frame(width: proxy.size.width, height: proxy.size.height,
                       alignment: barOnTrailing ? .leading : .top)
        }
    }

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        switch reader.pageMode {
        case .verticalScroll:
            scroll(axis: .vertical, size: size)
        case .horizontalScroll:
            scroll(axis: .horizontal, size: size)
                .environment(\.layoutDirection, reader.isRTL ? .rightToLeft : .leftToRight)
        case .single:
            paged(indices: [reader.currentPage], size: size)
        case .double:
            paged(indices: doubleIndices, size: size)
        }
    }

    private var doubleIndices: [Int] {
        let base = reader.currentPage - (reader.currentPage % 2)
        return [base, base + 1].filter { reader.pageURLs.indices.contains($0) }
    }

    @ViewBuilder
    private func scroll(axis: Axis.Set, size: CGSize) -> some View {
        ScrollViewReader { proxy in
            ScrollView(reader.fitMode == .original ? [.horizontal, .vertical] : axis) {
                let content = ForEach(Array(reader.pageURLs.enumerated()), id: \.offset) { index, url in
                    ReaderPageCell(index: index, url: url, fit: reader.fitMode, container: size)
                        .id(index)
                }
                if axis == .vertical {
                    LazyVStack(spacing: 10) {
                        content
                        ReaderEndOfChapter(reader: reader).padding(.vertical, 18)
                    }
                    .scrollTargetLayout()
                } else {
                    LazyHStack(spacing: 10) {
                        content
                    }
                    .scrollTargetLayout()
                }
            }
            .contentMargins(.horizontal, axis == .horizontal ? size.width / 2 : 0, for: .scrollContent)
            .scrollPosition(id: pageScrollBinding, anchor: axis == .horizontal ? .center : nil)
            .scrollIndicators(reader.showProgressBar ? .never : .automatic)
            .onChange(of: reader.pageURLs, initial: true) {
                guard axis == .horizontal, !reader.pageURLs.isEmpty else { return }
                Task { @MainActor in proxy.scrollTo(reader.currentPage, anchor: .center) }
            }
        }
    }

    @ViewBuilder
    private func paged(indices: [Int], size: CGSize) -> some View {
        let valid = indices.filter { reader.pageURLs.indices.contains($0) }
        let ordered = reader.isRTL ? valid.reversed() : valid
        ZStack {
            pages(ordered: ordered, count: valid.count, size: size)
            HStack(spacing: 0) {
                tapZone { reader.step(forward: reader.isRTL) }
                Spacer(minLength: 0).frame(maxWidth: .infinity).allowsHitTesting(false)
                tapZone { reader.step(forward: !reader.isRTL) }
            }
        }
        .onAppear { reader.pageBecameVisible(reader.currentPage) }
        .onChange(of: reader.currentPage) { _, page in reader.pageBecameVisible(page) }
    }

    @ViewBuilder
    private func pages(ordered: [Int], count: Int, size: CGSize) -> some View {
        let row = HStack(spacing: 4) {
            ForEach(Array(ordered), id: \.self) { index in
                if reader.pageURLs.indices.contains(index) {
                    ReaderPageCell(index: index, url: reader.pageURLs[index], fit: reader.fitMode, container: pageSize(count: count, in: size))
                }
            }
        }
        if reader.fitMode == .original {
            ScrollView([.horizontal, .vertical]) {
                row.frame(minWidth: size.width, minHeight: size.height)
            }
        } else {
            row.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func pageSize(count: Int, in size: CGSize) -> CGSize {
        count > 1 ? CGSize(width: (size.width - 4) / 2, height: size.height) : size
    }

    @ViewBuilder
    private func tapZone(_ action: @escaping () -> Void) -> some View {
        Rectangle()
            .fill(Color.clear)
            .contentShape(Rectangle())
            .frame(width: 120)
            .onTapGesture(perform: action)
    }
}

private struct ReaderPageCell: View {
    @Environment(AppModel.self) private var model
    let index: Int
    let url: String
    let fit: ReaderFitMode
    let container: CGSize

    @State private var image: NSImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                fitted(Image(nsImage: image))
            } else if failed {
                placeholder(retry: true)
            } else {
                placeholder(retry: false)
            }
        }
        .task(id: url) { await load() }
    }

    @ViewBuilder
    private func fitted(_ image: Image) -> some View {
        switch fit {
        case .fit:
            image.resizable().aspectRatio(contentMode: .fit).frame(maxWidth: container.width, maxHeight: container.height)
        case .original:
            image
        }
    }

    @ViewBuilder
    private func placeholder(retry: Bool) -> some View {
        ZStack {
            Rectangle().fill(Color.white.opacity(0.04))
            if retry {
                VStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise")
                    Button("Retry") { failed = false; Task { await load() } }
                        .buttonStyle(.bordered)
                }
                .foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .frame(width: fit == .original ? container.width : nil, height: container.height * 0.6)
    }

    private func load() async {
        do {
            let data = try await model.reader.pageData(at: index)
            if let nsImage = NSImage(data: data) {
                image = nsImage
                failed = false
            } else {
                failed = true
            }
        } catch {
            failed = true
        }
    }
}

private struct ReaderEndOfChapter: View {
    @Bindable var reader: ReaderModel

    var body: some View {
        VStack(spacing: 14) {
            Text("End of \(reader.chapterLabel)")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            if reader.hasNextChapter {
                Button("Next Chapter") { reader.nextChapter() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ReaderSidebar: View {
    @Bindable var reader: ReaderModel

    var body: some View {
        if !reader.sidebarCollapsed {
            expanded
                .frame(width: 280)
                .background(.ultraThinMaterial)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1)
                }
        }
    }

    private var expanded: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                navigationIsland
                displayIsland
            }
            .padding(16)
        }
    }

    private var navigationIsland: some View {
        let pageCount = reader.pageURLs.count
        let isDouble = reader.pageMode == .double
        let step = isDouble ? 2 : 1
        let base = isDouble ? reader.currentPage - reader.currentPage % 2 : reader.currentPage
        let lastBase = pageCount > 0 ? (isDouble ? (pageCount - 1) - (pageCount - 1) % 2 : pageCount - 1) : 0
        return island {
            islandLabel("Jump to Page")
            stepperRow(
                selection: Binding(get: { base }, set: { reader.pageBecameVisible($0) }),
                options: Array(stride(from: 0, to: pageCount, by: step)),
                label: { isDouble && $0 + 1 < pageCount ? "\($0 + 1)-\($0 + 2)" : "\($0 + 1)" },
                canPrev: base > 0,
                canNext: base + step < pageCount,
                first: { reader.pageBecameVisible(0) },
                prev: { reader.pageBecameVisible(base - step) },
                next: { reader.pageBecameVisible(base + step) },
                last: { reader.pageBecameVisible(lastBase) }
            )
            islandLabel("Jump to Chapter")
            stepperRow(
                selection: chapterSelection,
                options: Array(reader.chapters.indices.reversed()),
                label: { index in
                    guard reader.chapters.indices.contains(index) else { return "Oneshot" }
                    return reader.chapters[index].chapter.map { "Chapter \($0)" } ?? "Oneshot"
                },
                canPrev: reader.hasPrevChapter,
                canNext: reader.hasNextChapter,
                first: { reader.openChapter(at: 0) },
                prev: { reader.prevChapter() },
                next: { reader.nextChapter() },
                last: { reader.openChapter(at: reader.chapters.count - 1) }
            )
        }
    }

    @ViewBuilder
    private func stepperRow(
        selection: Binding<Int>,
        options: [Int],
        label: @escaping (Int) -> String,
        canPrev: Bool,
        canNext: Bool,
        first: @escaping () -> Void,
        prev: @escaping () -> Void,
        next: @escaping () -> Void,
        last: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 4) {
            stepButton("chevron.left.to.line", action: first, enabled: canPrev)
            stepButton("chevron.left", action: prev, enabled: canPrev)
            FullWidthMenuPicker(selection: selection, options: options, title: label)
            stepButton("chevron.right", action: next, enabled: canNext)
            stepButton("chevron.right.to.line", action: last, enabled: canNext)
        }
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void, enabled: Bool) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 18, height: 24)
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
    }

    private var displayIsland: some View {
        island {
            islandLabel("Page Mode")
            FullWidthMenuPicker(selection: $reader.pageMode, options: ReaderPageMode.allCases, title: { $0.title })
            islandLabel("Fit Mode")
            FullWidthMenuPicker(selection: $reader.fitMode, options: ReaderFitMode.allCases, title: { $0.title })
            HStack {
                Text("Reading RTL").font(.system(size: 12, weight: .medium))
                Spacer()
                Toggle("", isOn: $reader.isRTL)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            HStack {
                Text("Show Progress Bar").font(.system(size: 12, weight: .medium))
                Spacer()
                Toggle("", isOn: $reader.showProgressBar)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
        }
    }

    private var chapterSelection: Binding<Int> {
        Binding(
            get: { reader.chapterIndex },
            set: { reader.openChapter(at: $0) }
        )
    }

    @ViewBuilder
    private func island<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1)
        }
    }

    private func islandLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .kerning(0.5)
            .foregroundStyle(.secondary)
    }
}

private struct FullWidthMenuPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                } label: {
                    if option == selection {
                        Label(title(option), systemImage: "checkmark")
                    } else {
                        Text(title(option))
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(title(selection)).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .frame(maxWidth: .infinity)
    }
}

#if DEBUG
#Preview("Reader") {
    ReaderView()
        .environment(AppModel.readerPreview(pageMode: .single))
        .frame(width: 1100, height: 780)
}
#endif
