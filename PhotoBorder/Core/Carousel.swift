import Foundation

/// One step of the carousel. A split photo takes up two slides but moves and deletes as one.
struct CarouselItem: Identifiable, Equatable {
    enum Content: Equatable {
        case single(UUID)
        case split(UUID)
        case stacked(UUID, UUID)
    }

    var id = UUID()
    var content: Content

    var photoIDs: [UUID] {
        switch content {
        case .single(let photo), .split(let photo): return [photo]
        case .stacked(let first, let second): return [first, second]
        }
    }

    var slideCount: Int {
        if case .split = content { return 2 }
        return 1
    }

    var isSingle: Bool {
        if case .single = content { return true }
        return false
    }
}

extension Array where Element == CarouselItem {
    func canStack(at index: Int) -> Bool {
        indices.contains(index) && indices.contains(index + 1) && self[index].isSingle && self[index + 1].isSingle
    }

    /// Joins an item with the one after it.
    mutating func stack(at index: Int) {
        guard canStack(at: index) else { return }
        self[index].content = .stacked(self[index].photoIDs[0], self[index + 1].photoIDs[0])
        remove(at: index + 1)
    }

    mutating func unstack(at index: Int) {
        guard indices.contains(index), case .stacked(let first, let second) = self[index].content else { return }
        self[index].content = .single(first)
        insert(CarouselItem(content: .single(second)), at: index + 1)
    }

    mutating func toggleSplit(at index: Int) {
        guard indices.contains(index) else { return }
        switch self[index].content {
        case .single(let photo): self[index].content = .split(photo)
        case .split(let photo): self[index].content = .single(photo)
        case .stacked: break
        }
    }
}
