import Foundation

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespaces) }
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

extension Set {
    /// Membership as a value that can be read, set and bound to a toggle.
    subscript(contains element: Element) -> Bool {
        get { contains(element) }
        set { if newValue { insert(element) } else { remove(element) } }
    }
}

extension Array where Element: Identifiable {
    /// The element with this id. Setting a value replaces it or appends it; setting nil removes it.
    subscript(id id: Element.ID) -> Element? {
        get { first { $0.id == id } }
        set {
            guard let newValue else { return removeAll { $0.id == id } }
            if let i = firstIndex(where: { $0.id == id }) { self[i] = newValue } else { append(newValue) }
        }
    }
}

extension Date {
    static var currentYear: Int { Calendar.current.component(.year, from: Date()) }
}
