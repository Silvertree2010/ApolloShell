/// Laesst Werte aus, die dem vorigen gleichen. Fuer `Observations` auf
/// den Einstellungen: die melden jede Aenderung irgendeines Feldes, auch
/// wenn der beobachtete Teil gleich blieb. Der erste Wert kommt immer.
public struct Distinct<Base: AsyncSequence>: AsyncSequence {
    public typealias Element = Base.Element

    let base: Base
    let same: (Element, Element) -> Bool
    var seed: Element? = nil

    public struct AsyncIterator: AsyncIteratorProtocol {
        var it: Base.AsyncIterator
        let same: (Element, Element) -> Bool
        var last: Element?

        public mutating func next(isolation actor: isolated (any Actor)? = #isolation) async throws(Base.Failure) -> Element? {
            while let e = try await it.next(isolation: actor) {
                if let l = last, same(l, e) { continue }
                last = e
                return e
            }
            return nil
        }

        public mutating func next() async throws -> Element? {
            try await next(isolation: nil)
        }
    }

    public func makeAsyncIterator() -> AsyncIterator {
        AsyncIterator(it: base.makeAsyncIterator(), same: same, last: seed)
    }
}

extension AsyncSequence {
    public func distinct(by same: @escaping (Element, Element) -> Bool) -> Distinct<Self> {
        Distinct(base: self, same: same)
    }

    public func distinct(after seed: Element, by same: @escaping (Element, Element) -> Bool) -> Distinct<Self> {
        Distinct(base: self, same: same, seed: seed)
    }
}

extension AsyncSequence where Element: Equatable {
    public func distinct() -> Distinct<Self> {
        Distinct(base: self, same: { $0 == $1 })
    }

    public func distinct(after seed: Element) -> Distinct<Self> {
        Distinct(base: self, same: { $0 == $1 }, seed: seed)
    }
}
