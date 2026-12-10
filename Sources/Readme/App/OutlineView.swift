import SwiftUI

struct OutlineView: View {
    let headings: [Heading]
    let onSelect: (Heading) -> Void

    var body: some View {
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
