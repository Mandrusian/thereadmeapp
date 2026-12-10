import AppKit

/// One line of the document that holds only images (a badge row, a screenshot, an html img).
final class ImageLine: NSObject {
    struct Ref {
        var src: String
        var alt: String
        var width: CGFloat?
        var height: CGFloat?
    }

    let refs: [Ref]
    let centered: Bool
    let base: URL?

    init(refs: [Ref], centered: Bool, base: URL?) {
        self.refs = refs
        self.centered = centered
        self.base = base
    }
}

@MainActor
final class ImageStore {
    enum State {
        case ready(NSImage)
        case loading
        case failed
    }

    var onChange: (() -> Void)?

    private var cache: [String: NSImage] = [:]
    private var pending: Set<String> = []
    private var failed: Set<String> = []

    func state(for src: String, base: URL?) -> State {
        guard let url = Self.resolve(src, base: base) else { return .failed }
        let key = url.absoluteString
        if let image = cache[key] { return .ready(image) }
        if failed.contains(key) { return .failed }
        if pending.contains(key) { return .loading }

        if url.isFileURL {
            if let image = NSImage(contentsOf: url) {
                cache[key] = image
                return .ready(image)
            }
            failed.insert(key)
            return .failed
        }

        pending.insert(key)
        Task { [weak self] in
            var loaded: NSImage?
            if let (data, _) = try? await URLSession.shared.data(from: url) {
                loaded = NSImage(data: data)
            }
            guard let self else { return }
            self.pending.remove(key)
            if let loaded { self.cache[key] = loaded } else { self.failed.insert(key) }
            self.onChange?()
        }
        return .loading
    }

    static func resolve(_ src: String, base: URL?) -> URL? {
        if let url = URL(string: src), let scheme = url.scheme?.lowercased(),
           ["http", "https", "file"].contains(scheme) {
            return url
        }
        let decoded = src.removingPercentEncoding ?? src
        if decoded.hasPrefix("/") { return URL(fileURLWithPath: decoded) }
        if decoded.hasPrefix("~") { return URL(fileURLWithPath: (decoded as NSString).expandingTildeInPath) }
        guard let base else { return nil }
        return URL(fileURLWithPath: decoded, relativeTo: base.deletingLastPathComponent()).standardizedFileURL
    }
}

@MainActor
enum ImageLayout {
    struct Item {
        let image: NSImage?
        let size: CGSize
    }

    static let gap: CGFloat = 8
    static let maxHeight: CGFloat = 460
    static let placeholder = CGSize(width: 72, height: 20)

    static func items(for line: ImageLine, store: ImageStore, available: CGFloat) -> [Item] {
        var items: [Item] = line.refs.map { ref in
            guard case .ready(let image) = store.state(for: ref.src, base: line.base),
                  image.size.width > 0, image.size.height > 0 else {
                return Item(image: nil, size: placeholder)
            }
            let ratio = image.size.height / image.size.width
            var size = image.size
            if let w = ref.width {
                size = CGSize(width: w, height: w * ratio)
            } else if let h = ref.height {
                size = CGSize(width: h / ratio, height: h)
            }
            if size.height > maxHeight {
                size = CGSize(width: maxHeight / ratio, height: maxHeight)
            }
            return Item(image: image, size: size)
        }

        let total = items.reduce(0) { $0 + $1.size.width } + gap * CGFloat(max(0, items.count - 1))
        if total > available, total > 0 {
            let factor = available / total
            items = items.map { Item(image: $0.image, size: CGSize(width: $0.size.width * factor, height: $0.size.height * factor)) }
        }
        return items
    }

    static func rowHeight(_ items: [Item]) -> CGFloat {
        items.map(\.size.height).max() ?? 0
    }
}
