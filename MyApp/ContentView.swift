import SwiftUI
import Playgrounds

@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var game = BourreGame()
    @State private var selectedDiscards: Set<String> = []

    /// On-screen frames of each player's seat and of the trick pile, measured
    /// in the shared "table" coordinate space. Used to sweep a won trick along
    /// the exact vector to the winning seat.
    @State private var seatFrames: [Int: CGRect] = [:]
    @State private var trickFrame: CGRect = .zero

    private let felt = LinearGradient(
        colors: [Color(red: 0.05, green: 0.35, blue: 0.18),
                 Color(red: 0.02, green: 0.20, blue: 0.10)],
        startPoint: .top, endPoint: .bottom)

    var body: some View {
        ZStack {
            felt.ignoresSafeArea()

            VStack(spacing: 14) {
                header
                opponentsRow
                Spacer(minLength: 0)
                tableCenter
                Spacer(minLength: 0)
                logView
                humanArea
                controls
            }
            .padding()
        }
        .coordinateSpace(name: "table")
        .onPreferenceChange(SeatFramePreference.self) { seatFrames = $0 }
        .onPreferenceChange(TrickFramePreference.self) { trickFrame = $0 }
        .foregroundStyle(.white)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Cajun Bourré")
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                Text("Take the most tricks. Win nothing and you're bourréd.")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.7))
            }
            Spacer()
            VStack(spacing: 4) {
                Text("POT")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.yellow)
                Text("\(game.pot)")
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .contentTransition(.numericText())
            }
            Spacer()
            trumpBadge
        }
    }

    private var trumpBadge: some View {
        VStack(spacing: 4) {
            Text("TRUMP")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.7))
            if let tc = game.trumpCard {
                PlayingCardView(card: tc, width: 42)
            } else {
                Text("—")
            }
        }
    }

    // MARK: Opponents

    private var opponentsRow: some View {
        HStack(spacing: 12) {
            ForEach(1..<4) { index in
                opponentView(index)
            }
        }
    }

    private func opponentView(_ index: Int) -> some View {
        let p = game.players[index]
        let isTurn = game.phase == .playing && game.currentPlayerIndex == index && p.inHand
        let justWon = game.trickWinnerIndex == index
        return VStack(spacing: 6) {
            FaceDownFan(count: p.hand.count, cardWidth: 26)
                .frame(height: 42)
                .opacity(p.inHand || game.phase == .deciding ? 1 : 0.3)

            Text(p.name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)

            HStack(spacing: 6) {
                Label("\(p.chips)", systemImage: "dollarsign.circle")
                Label("\(p.tricksWon)", systemImage: "checkmark.seal")
                    .contentTransition(.numericText())
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.8))

            Text(statusText(for: p))
                .font(.caption2.weight(.bold))
                .foregroundStyle(statusColor(for: p))
        }
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(justWon ? Color.yellow.opacity(0.22) : .black.opacity(0.2))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .stroke(justWon ? Color.yellow : (isTurn ? Color.yellow : .clear),
                            lineWidth: justWon ? 3 : 2))
        )
        .scaleEffect(justWon ? 1.06 : 1)
        .shadow(color: justWon ? .yellow.opacity(0.7) : .clear, radius: justWon ? 12 : 0)
        .overlay(alignment: .top) {
            if justWon {
                trickWonBadge
            }
        }
        .overlay(alignment: .topTrailing) {
            if game.dealerIndex == index {
                dealerChip
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: justWon)
        .reportSeatFrame(index)
    }

    /// A trophy that pops above whoever just took the trick.
    private var trickWonBadge: some View {
        Image(systemName: "trophy.fill")
            .font(.subheadline)
            .foregroundStyle(.yellow)
            .padding(5)
            .background(Circle().fill(.black.opacity(0.55)))
            .offset(y: -14)
            .transition(.scale.combined(with: .opacity))
    }

    private var dealerChip: some View {
        Text("D")
            .font(.caption2.weight(.black))
            .foregroundStyle(.black)
            .frame(width: 20, height: 20)
            .background(Circle().fill(.white))
            .padding(4)
    }

    private func statusText(for p: Player) -> String {
        if !p.hasDecided { return " " }
        if !p.inHand { return "Folded" }
        if game.phase == .handComplete { return "\(p.tricksWon) tricks" }
        return "In"
    }

    private func statusColor(for p: Player) -> Color {
        if p.hasDecided && !p.inHand { return .red.opacity(0.8) }
        return .green
    }

    // MARK: Table center (current trick)

    private var tableCenter: some View {
        VStack(spacing: 10) {
            announcementBanner
            if game.currentTrick.isEmpty {
                Text(centerPrompt)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(height: 90)
            } else {
                HStack(spacing: 10) {
                    ForEach(game.currentTrick) { pc in
                        let winning = game.winningCardID == pc.card.id
                        VStack(spacing: 4) {
                            PlayingCardView(card: pc.card, width: 50, highlighted: winning)
                                .scaleEffect(winning ? 1.08 : 1)
                                .overlay(alignment: .top) {
                                    if winning {
                                        Image(systemName: "crown.fill")
                                            .font(.caption)
                                            .foregroundStyle(.yellow)
                                            .offset(y: -14)
                                    }
                                }
                            Text(game.players[pc.playerIndex].name)
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .animation(.snappy(duration: 0.2), value: winning)
                    }
                }
                .frame(height: 90)
                .reportTrickFrame()
                // Once a winner is decided, sweep the whole trick toward that
                // specific seat and fade it out as it's collected.
                .offset(x: trickSweep.width, y: trickSweep.height)
                .scaleEffect(game.trickWinnerIndex == nil ? 1 : 0.55)
                .opacity(game.trickWinnerIndex == nil ? 1 : 0)
                .animation(.easeIn(duration: 0.7), value: game.trickWinnerIndex)
            }
        }
    }

    /// The vector that slides the collected trick from the pile to the winning
    /// seat, computed from the measured on-screen frames so it lands on the
    /// specific player (each AI seat sits in a different column).
    private var trickSweep: CGSize {
        guard let winner = game.trickWinnerIndex else { return .zero }
        guard let seat = seatFrames[winner], trickFrame != .zero else {
            // Fall back to a rough direction if frames haven't been measured yet.
            return CGSize(width: 0, height: winner == 0 ? 220 : -180)
        }
        return CGSize(width: seat.midX - trickFrame.midX,
                      height: seat.midY - trickFrame.midY)
    }

    private var announcementBanner: some View {
        Text(game.announcement.isEmpty ? " " : game.announcement)
            .font(.callout.weight(.bold))
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(
                Capsule().fill(.black.opacity(0.35))
            )
            .contentTransition(.opacity)
            .animation(.easeInOut(duration: 0.2), value: game.announcement)
    }

    private var centerPrompt: String {
        switch game.phase {
        case .idle: return "Welcome to the table. Deal a hand to begin."
        case .deciding: return "Look at your hand and decide: play or fold?"
        case .discarding: return "Choose cards to swap, then draw."
        case .playing: return game.isHumanTurn ? "Your turn — tap a card to play." : "Waiting for other players…"
        case .handComplete: return "Hand over. Deal again when you're ready."
        }
    }

    // MARK: Log

    private var logView: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(game.log.suffix(3).enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(1)
            }
        }
        .frame(height: 46, alignment: .bottom)
    }

    // MARK: Human area

    private var humanArea: some View {
        let p = game.players[0]
        let isTurn = game.isHumanTurn
        let justWon = game.trickWinnerIndex == 0
        let legal = game.phase == .playing ? game.legalPlays(for: 0) : []
        return VStack(spacing: 8) {
            HStack {
                Text(p.name)
                    .font(.headline)
                if justWon {
                    Image(systemName: "trophy.fill")
                        .foregroundStyle(.yellow)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer()
                Label("\(p.chips)", systemImage: "dollarsign.circle")
                Label("\(p.tricksWon)", systemImage: "checkmark.seal")
                    .contentTransition(.numericText())
                if game.dealerIndex == 0 {
                    Text("Dealer").font(.caption2.weight(.bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(.white.opacity(0.2)))
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(justWon ? Color.yellow.opacity(0.18) : .clear)
            )
            .shadow(color: justWon ? .yellow.opacity(0.6) : .clear, radius: justWon ? 10 : 0)
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: justWon)
            .reportSeatFrame(0)

            HStack(spacing: -8) {
                ForEach(p.hand) { card in
                    let selected = selectedDiscards.contains(card.id)
                    let isLegal = legal.contains(card)
                    PlayingCardView(
                        card: card,
                        width: 56,
                        highlighted: (game.phase == .discarding && selected) || (isTurn && isLegal),
                        dimmed: (game.phase == .discarding && selected) || (isTurn && !isLegal)
                    )
                    .offset(y: (game.phase == .discarding && selected) ? -12 : 0)
                    .onTapGesture { tapCard(card, isLegal: isLegal) }
                    .animation(.snappy(duration: 0.15), value: selected)
                }
            }
            .frame(height: 90)
            .frame(maxWidth: .infinity)
            .opacity(p.inHand || game.phase == .deciding || game.phase == .idle ? 1 : 0.35)
        }
    }

    private func tapCard(_ card: Card, isLegal: Bool) {
        switch game.phase {
        case .discarding where game.players[0].inHand:
            if selectedDiscards.contains(card.id) {
                selectedDiscards.remove(card.id)
            } else {
                selectedDiscards.insert(card.id)
            }
        case .playing where game.isHumanTurn && isLegal:
            withAnimation { game.humanPlay(card) }
        default:
            break
        }
    }

    // MARK: Controls

    @ViewBuilder
    private var controls: some View {
        switch game.phase {
        case .idle, .handComplete:
            button(game.phase == .idle ? "Deal Hand" : "Deal Next Hand", .green) {
                selectedDiscards = []
                withAnimation { game.startHand() }
            }

        case .deciding:
            HStack(spacing: 12) {
                button("Fold", .red.opacity(0.85)) {
                    withAnimation { game.humanDecision(play: false) }
                }
                button("Play", .green) {
                    withAnimation { game.humanDecision(play: true) }
                }
            }

        case .discarding:
            if game.players[0].inHand {
                button(selectedDiscards.isEmpty ? "Stand Pat" : "Draw \(selectedDiscards.count)", .green) {
                    let picks = selectedDiscards
                    selectedDiscards = []
                    withAnimation { game.humanDiscardAndDraw(picks) }
                }
            } else {
                Text("You folded — sit this one out.")
                    .font(.callout).foregroundStyle(.white.opacity(0.7))
                    .frame(height: 44)
            }

        case .playing:
            Text(game.isHumanTurn ? "Your turn" : "Playing…")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(height: 44)
        }
    }

    private func button(_ title: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12).fill(color))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ContentView()
}
// MARK: - Seat / trick position tracking

/// Collects each seat's frame (keyed by player index) in the "table" space.
private struct SeatFramePreference: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Collects the trick pile's frame in the "table" space.
private struct TrickFramePreference: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

private extension View {
    /// Reports this view's frame (in the "table" coordinate space) as the
    /// given player's seat position.
    func reportSeatFrame(_ index: Int) -> some View {
        background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: SeatFramePreference.self,
                    value: [index: geo.frame(in: .named("table"))]
                )
            }
        )
    }

    /// Reports this view's frame (in the "table" coordinate space) as the
    /// trick pile position.
    func reportTrickFrame() -> some View {
        background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: TrickFramePreference.self,
                    value: geo.frame(in: .named("table"))
                )
            }
        )
    }
}

