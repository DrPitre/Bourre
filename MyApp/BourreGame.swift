import Foundation
import Observation

/// A player at the table.
struct Player: Identifiable {
    let id: Int
    let name: String
    let isHuman: Bool
    var chips: Int
    var hand: [Card] = []
    var tricksWon: Int = 0
    /// True if the player chose to play (stay in) this hand.
    var inHand: Bool = false
    /// Set once the player has made their play/fold decision this hand.
    var hasDecided: Bool = false
}

/// The phases of a single hand of Bourré.
enum GamePhase {
    case idle          // waiting to start a hand
    case deciding      // players choose to play or fold
    case discarding    // staying players discard and draw replacements
    case playing       // the five tricks are played
    case handComplete  // hand settled, ready for the next one
}

/// The complete state and rules engine for a game of Cajun Bourré.
///
/// Bourré is a trick-taking gambling game from South Louisiana. Every player
/// antes into the pot, gets five cards, and decides whether to play. Trump is
/// set by a turned-up card. Staying players may swap cards, then play five
/// tricks under the strict rule that you must always try to win the trick if
/// you legally can. Whoever takes the most tricks wins the pot — but anyone who
/// stays and wins *no* tricks gets "bourréd" and must match the pot.
@MainActor
@Observable
final class BourreGame {

    // MARK: Configuration

    let ante = 5
    let handSize = 5

    // MARK: State

    var players: [Player]
    var pot: Int = 0
    var trump: Suit = .spades
    var trumpCard: Card? = nil

    var phase: GamePhase = .idle
    var dealerIndex: Int = 0
    var leaderIndex: Int = 0
    var currentPlayerIndex: Int = 0

    var currentTrick: [PlayedCard] = []
    var tricksPlayed: Int = 0

    /// Human-readable running commentary for the on-screen log.
    var log: [String] = []

    /// A prominent, single-line description of what just happened, shown in
    /// the table banner so each turn is easy to follow.
    var announcement: String = ""
    /// The card currently winning the trick on the table, highlighted so it's
    /// clear who is taking it.
    var winningCardID: String? = nil
    /// While a completed trick is being swept to its winner, this holds that
    /// player's seat. The UI reads it to animate the cards flying to the winner
    /// and to pulse their seat. It's cleared once the trick is collected.
    var trickWinnerIndex: Int? = nil

    private var deck = Deck()

    /// True while an async turn sequence is running. Guards against
    /// re-entrancy — e.g. a fast double-tap spawning a second play — which
    /// would otherwise commit cards twice and desync the trick.
    private var isResolvingTurns = false

    init() {
        players = [
            Player(id: 0, name: "You", isHuman: true, chips: 200),
            Player(id: 1, name: "Boudreaux", isHuman: false, chips: 200),
            Player(id: 2, name: "Thibodeaux", isHuman: false, chips: 200),
            Player(id: 3, name: "Fontenot", isHuman: false, chips: 200)
        ]
    }

    // MARK: Convenience

    var human: Player { players[0] }
    var activeCount: Int { players.filter { $0.inHand }.count }
    var isHumanTurn: Bool {
        phase == .playing && players[currentPlayerIndex].isHuman && players[currentPlayerIndex].inHand
    }

    private func note(_ message: String) {
        log.append(message)
        if log.count > 40 { log.removeFirst(log.count - 40) }
    }

    /// Picks the grammatically correct verb form for a player: second person
    /// for the human ("You win") and third person for the AI ("Boudreaux wins").
    private func verb(_ index: Int, _ second: String, _ third: String) -> String {
        players[index].isHuman ? second : third
    }

    // MARK: Starting a hand

    func startHand() {
        // Reset per-hand state.
        deck = Deck()
        deck.shuffle()
        for i in players.indices {
            players[i].hand = []
            players[i].tricksWon = 0
            players[i].inHand = false
            players[i].hasDecided = false
        }
        currentTrick = []
        tricksPlayed = 0

        // Everyone antes.
        for i in players.indices {
            players[i].chips -= ante
            pot += ante
        }
        note("New hand. Everyone antes \(ante). Pot is \(pot).")

        // Deal five cards each, starting left of the dealer.
        for _ in 0..<handSize {
            for offset in 1...players.count {
                let i = (dealerIndex + offset) % players.count
                if let card = deck.draw() { players[i].hand.append(card) }
            }
        }
        for i in players.indices { players[i].hand.sort(by: cardSortsBefore) }

        // Turn up a card to set trump.
        let up = deck.draw()!
        trumpCard = up
        trump = up.suit
        note("\(trump.symbol) \(trump.rawValue.capitalized) is trump (turned up \(up.label)).")

        // First to act and eventually to lead is left of the dealer.
        leaderIndex = (dealerIndex + 1) % players.count
        currentPlayerIndex = leaderIndex
        announcement = "Trump is \(trump.symbol). Play or fold?"
        winningCardID = nil
        phase = .deciding
    }

    // MARK: Decision phase (play or fold)

    /// Records the human's play/fold choice, then lets the AI decide.
    func humanDecision(play: Bool) {
        guard phase == .deciding, !players[0].hasDecided else { return }
        setDecision(for: 0, play: play)
        resolveRemainingDecisions()
    }

    private func setDecision(for index: Int, play: Bool) {
        players[index].inHand = play
        players[index].hasDecided = true
        note("\(players[index].name) \(play ? verb(index, "play", "plays") : verb(index, "fold", "folds")).")
    }

    private func resolveRemainingDecisions() {
        for i in players.indices where !players[i].hasDecided {
            let play = aiWantsToPlay(players[i].hand)
            setDecision(for: i, play: play)
        }

        // If the hand isn't contested, settle without playing tricks.
        if activeCount <= 1 {
            settleUncontested()
        } else {
            beginDiscardPhase()
        }
    }

    private func settleUncontested() {
        if let only = players.firstIndex(where: { $0.inHand }) {
            players[only].chips += pot
            note("\(players[only].name) \(verb(only, "are", "is")) alone and \(verb(only, "take", "takes")) the pot of \(pot).")
            pot = 0
        } else {
            note("Everyone folded. The pot of \(pot) carries over.")
        }
        finishHand()
    }

    // MARK: Discard phase

    private func beginDiscardPhase() {
        phase = .discarding
        // AI players discard immediately; the human uses the UI.
        for i in players.indices where players[i].inHand && !players[i].isHuman {
            let discards = aiDiscards(players[i].hand)
            replaceCards(for: i, discarding: discards)
        }
        let stayers = players.filter { $0.inHand }.map { $0.name }.joined(separator: ", ")
        announcement = "In this hand: \(stayers). Swap cards, then draw."
        if !players[0].inHand {
            // Human folded, so no human discard step is needed.
            finishDiscardPhase()
        }
    }

    /// Called from the UI when the human confirms their discards.
    func humanDiscardAndDraw(_ cardIDs: Set<String>) {
        guard phase == .discarding, players[0].inHand else { return }
        let discards = players[0].hand.filter { cardIDs.contains($0.id) }
        replaceCards(for: 0, discarding: discards)
        if !discards.isEmpty {
            note("You discard \(discards.count) and draw \(discards.count).")
        } else {
            note("You stand pat.")
        }
        finishDiscardPhase()
    }

    private func replaceCards(for index: Int, discarding discards: [Card]) {
        guard !discards.isEmpty else { return }
        let ids = Set(discards.map { $0.id })
        players[index].hand.removeAll { ids.contains($0.id) }
        players[index].hand.append(contentsOf: deck.draw(discards.count))
        players[index].hand.sort(by: cardSortsBefore)
    }

    private func finishDiscardPhase() {
        phase = .playing
        leaderIndex = (dealerIndex + 1) % players.count
        // Leader must be someone who stayed in.
        while !players[leaderIndex].inHand {
            leaderIndex = (leaderIndex + 1) % players.count
        }
        currentPlayerIndex = leaderIndex
        note("Play begins. \(players[leaderIndex].name) \(verb(leaderIndex, "lead", "leads")).")
        announcement = "Play begins. \(players[leaderIndex].name) \(verb(leaderIndex, "lead", "leads"))."
        Task { await runAITurns() }
    }

    // MARK: Trick play

    /// Cards the given player is legally allowed to play right now. Bourré
    /// requires following suit and heading the trick when possible.
    func legalPlays(for index: Int) -> [Card] {
        let hand = players[index].hand
        guard let led = currentTrick.first?.card.suit else {
            return hand // leading — anything goes
        }

        let winner = winningCard(in: currentTrick)
        let ledCards = hand.filter { $0.suit == led }

        if !ledCards.isEmpty {
            // Must follow suit.
            if winner.suit == trump {
                // Already trumped; can't beat it with the led suit.
                return ledCards
            }
            // Must play higher in the led suit if able.
            let higher = ledCards.filter { $0.rank > winner.rank }
            return higher.isEmpty ? ledCards : higher
        }

        // Void in the led suit — must trump if able.
        let trumps = hand.filter { $0.suit == trump }
        if !trumps.isEmpty {
            if winner.suit == trump {
                // Must overtrump if able, otherwise any trump.
                let higher = trumps.filter { $0.rank > winner.rank }
                return higher.isEmpty ? trumps : higher
            }
            return trumps
        }

        // Can neither follow nor trump — play anything.
        return hand
    }

    /// Called from the UI when the human taps a card to play.
    func humanPlay(_ card: Card) {
        guard isHumanTurn, !isResolvingTurns, legalPlays(for: 0).contains(card) else { return }
        // Set the guard synchronously so a second tap can't slip in before
        // the Task below starts running.
        isResolvingTurns = true
        Task {
            defer { isResolvingTurns = false }
            await commit(card, by: 0)
            await runAITurns()
        }
    }

    private func runAITurns() async {
        while phase == .playing,
              players[currentPlayerIndex].inHand,
              !players[currentPlayerIndex].isHuman {
            let index = currentPlayerIndex
            announcement = "\(players[index].name) is thinking…"
            try? await Task.sleep(for: .milliseconds(900))
            guard phase == .playing else { return }
            let card = aiChooseCard(for: index)
            await commit(card, by: index)
        }
        if phase == .playing && isHumanTurn {
            announcement = "Your turn — tap a card to play."
        }
    }

    private func commit(_ card: Card, by index: Int) async {
        players[index].hand.removeAll { $0.id == card.id }
        currentTrick.append(PlayedCard(playerIndex: index, card: card))
        announcement = "\(players[index].name) \(verb(index, "play", "plays")) \(card.label)."
        // Recompute who is currently winning so the table can highlight it.
        winningCardID = winningCard(in: currentTrick).id

        if currentTrick.count == activeCount {
            // Hold the completed trick on screen so the outcome is readable,
            // then run the win animation.
            try? await Task.sleep(for: .milliseconds(1000))
            await resolveTrick()
        } else {
            currentPlayerIndex = nextActive(after: index)
            // A brief beat between plays so each card is noticeable.
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private func resolveTrick() async {
        let winningPlayed = currentTrick.max { rank($0.card) < rank($1.card) }!
        let winner = winningPlayed.playerIndex
        announcement = "\(players[winner].name) \(verb(winner, "win", "wins")) trick \(tricksPlayed + 1) with \(winningPlayed.card.label)."
        note("\(players[winner].name) \(verb(winner, "take", "takes")) trick \(tricksPlayed + 1) with \(winningPlayed.card.label).")

        // Signal the win so the UI can pulse the winner's seat and sweep the
        // cards toward them. Award the trick now so the seat's count ticks up
        // as the animation plays.
        trickWinnerIndex = winner
        players[winner].tricksWon += 1
        try? await Task.sleep(for: .milliseconds(900))

        // Collect the trick and hand the lead to the winner.
        currentTrick = []
        winningCardID = nil
        trickWinnerIndex = nil
        tricksPlayed += 1
        leaderIndex = winner
        currentPlayerIndex = winner

        if tricksPlayed == handSize {
            settleHand()
        }
    }

    private func nextActive(after index: Int) -> Int {
        var i = index
        repeat { i = (i + 1) % players.count } while !players[i].inHand
        return i
    }

    // MARK: Ranking helpers

    /// Effective strength of a card in the current trick context: trumps
    /// outrank everything, then the led suit, then off-suit cards.
    private func rank(_ card: Card) -> Int {
        let ledSuit = currentTrick.first?.card.suit
        if card.suit == trump { return 200 + card.rank.rawValue }
        if card.suit == ledSuit { return 100 + card.rank.rawValue }
        return card.rank.rawValue
    }

    private func winningCard(in trick: [PlayedCard]) -> Card {
        trick.max { rank($0.card) < rank($1.card) }!.card
    }

    /// Sort order for a hand: group by suit, high card first.
    private func cardSortsBefore(_ a: Card, _ b: Card) -> Bool {
        if a.suit != b.suit {
            if a.suit == trump { return true }
            if b.suit == trump { return false }
            return a.suit.rawValue < b.suit.rawValue
        }
        return a.rank > b.rank
    }

    // MARK: Settlement

    private func settleHand() {
        let stayers = players.indices.filter { players[$0].inHand }
        let maxTricks = stayers.map { players[$0].tricksWon }.max() ?? 0
        let winners = stayers.filter { players[$0].tricksWon == maxTricks }

        // The bourré penalty: anyone who stayed and won no tricks must match
        // the pot, which rolls into the next pot.
        var carry = 0
        for i in stayers where players[i].tricksWon == 0 {
            players[i].chips -= pot
            carry += pot
            note("\(players[i].name) got bourréd! \(verb(i, "Match", "Matches")) the pot (\(pot)).")
        }

        if winners.count == 1 {
            let w = winners[0]
            players[w].chips += pot
            let sweep = players[w].tricksWon == handSize ? " — a clean sweep!" : ""
            note("\(players[w].name) \(verb(w, "win", "wins")) the pot of \(pot) with \(players[w].tricksWon) tricks\(sweep)")
            announcement = "\(players[w].name) \(verb(w, "win", "wins")) the pot of \(pot) with \(players[w].tricksWon) tricks\(sweep)"
            pot = carry
        } else {
            // A tie for most tricks: the pot carries over and the tied
            // players must each match it (a classic Bourré pot explosion).
            note("Tie for most tricks — the pot carries over.")
            announcement = "Tie for most tricks — the pot carries over!"
            for i in winners {
                players[i].chips -= pot
                carry += pot
            }
            pot += carry
        }

        finishHand()
    }

    private func finishHand() {
        phase = .handComplete
        dealerIndex = (dealerIndex + 1) % players.count
    }

    // MARK: AI

    private func aiWantsToPlay(_ hand: [Card]) -> Bool {
        let trumps = hand.filter { $0.suit == trump }
        let strength = handStrength(hand)
        // Stay with a couple of trumps or a genuinely strong hand.
        return trumps.count >= 2 || strength >= 9
    }

    private func handStrength(_ hand: [Card]) -> Int {
        var score = 0
        for c in hand {
            if c.suit == trump {
                score += 4 + max(0, c.rank.rawValue - 9)
            } else if c.rank >= .queen {
                score += (c.rank.rawValue - 10)
            }
        }
        return score
    }

    private func aiDiscards(_ hand: [Card]) -> [Card] {
        // Keep trumps and high cards; pitch the weakest off-suit cards.
        let junk = hand
            .filter { $0.suit != trump && $0.rank < .jack }
            .sorted { $0.rank < $1.rank }
        return Array(junk.prefix(3))
    }

    private func aiChooseCard(for index: Int) -> Card {
        let legal = legalPlays(for: index)

        // If leading, lead the boss card (highest available strength).
        if currentTrick.isEmpty {
            return legal.max { rank($0) < rank($1) } ?? legal[0]
        }

        let currentBest = rank(winningCard(in: currentTrick))
        let winners = legal.filter { rank($0) > currentBest }

        if let cheapestWin = winners.min(by: { rank($0) < rank($1) }) {
            // Win as cheaply as possible.
            return cheapestWin
        }
        // Can't win — throw the lowest card.
        return legal.min { rank($0) < rank($1) } ?? legal[0]
    }
}
