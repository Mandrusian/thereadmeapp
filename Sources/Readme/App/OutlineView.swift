import SwiftUI

struct OutlineView: View {
    let text: String
    let onSelect: (Heading) -> Void

    @State private var headings: [Heading] = []

    var body: some View {
        content
            .task(id: text) {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                headings = Outline.headings(in: text)
            }
    }

    @ViewBuilder
    private var content: some View {
        if headings.isEmpty {
            Text("No headings yet")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(headings) { heading in
                Button {
                    onSelect(heading)
                } label: {
                    Text(heading.title)
                        .font(heading.level == 1 ? .headline : .callout)
                        .fontWeight(heading.level <= 2 ? .semibold : .regular)
                        .foregroundStyle(heading.level <= 3 ? .primary : .secondary)
                        .lineLimit(2)
                        .padding(.leading, CGFloat(heading.level - 1) * 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listStyle(.sidebar)
        }
    }
}
