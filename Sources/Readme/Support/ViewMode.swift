import Foundation

enum ViewMode: String, CaseIterable, Identifiable {
    case read, edit, source

    var id: String { rawValue }

    var title: String {
        switch self {
        case .read: "Read"
        case .edit: "Edit"
        case .source: "Source"
        }
    }

    var isEditable: Bool { self != .read }
}
