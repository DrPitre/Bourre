import Foundation

/// The four suits of a standard deck.
enum Suit: String, CaseIterable, Identifiable {
    case clubs, diamonds, hearts, spades

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .clubs: return "♣"
        case .diamonds: return "♦"
        case .hearts: return "♥"
        case .spades: return "♠"
        }
    }

    /// Diamonds and hearts are rendered in red.
    var isRed: Bool { self == .diamonds || self == .hearts }
}

/// Card ranks. In Bourré the ace is high.
enum Rank: Int, CaseIterable, Comparable, Identifiable {
    case two = 2, three, four, five, six, seven, eight, nine, ten, jack, queen, king, ace

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .jack: return "J"
        case .queen: return "Q"
        case .king: return "K"
        case .ace: return "A"
        case .ten: return "10"
        default: return String(rawValue)
        }
    }

    static func < (lhs: Rank, rhs: Rank) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A single playing card.
struct Card: Identifiable, Equatable, Hashable {
    let suit: Suit
    let rank: Rank

    /// Stable identifier used for view identity and selection.
    var id: String { "\(rank.rawValue)-\(suit.rawValue)" }

    var label: String { "\(rank.label)\(suit.symbol)" }
}

/// A card once it has been played into a trick, tagged with its owner.
struct PlayedCard: Identifiable {
    let playerIndex: Int
    let card: Card

    var id: String { card.id }
}

/// A standard 52-card deck that can be shuffled and drawn from.
struct Deck {
    private(set) var cards: [Card]

    init() {
        cards = Suit.allCases.flatMap { suit in
            Rank.allCases.map { rank in Card(suit: suit, rank: rank) }
        }
    }

    mutating func shuffle() { cards.shuffle() }

    mutating func draw() -> Card? {
        cards.isEmpty ? nil : cards.removeFirst()
    }

    mutating func draw(_ count: Int) -> [Card] {
        var drawn: [Card] = []
        for _ in 0..<count {
            if let card = draw() { drawn.append(card) }
        }
        return drawn
    }
}
