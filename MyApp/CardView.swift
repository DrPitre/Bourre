import SwiftUI

/// The face of a single playing card.
struct PlayingCardView: View {
    let card: Card
    var width: CGFloat = 54
    var highlighted: Bool = false
    var dimmed: Bool = false

    private var height: CGFloat { width * 1.45 }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.15)
                .fill(.white)
            RoundedRectangle(cornerRadius: width * 0.15)
                .strokeBorder(highlighted ? Color.yellow : Color.black.opacity(0.15),
                              lineWidth: highlighted ? 3 : 1)

            VStack(spacing: 0) {
                Text(card.rank.label)
                    .font(.system(size: width * 0.42, weight: .bold, design: .rounded))
                Text(card.suit.symbol)
                    .font(.system(size: width * 0.5))
            }
            .foregroundStyle(card.suit.isRed ? Color.red : Color.black)
            .minimumScaleFactor(0.5)
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
        .opacity(dimmed ? 0.4 : 1)
    }
}

/// The back of a face-down card.
struct CardBackView: View {
    var width: CGFloat = 40

    private var height: CGFloat { width * 1.45 }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.15)
                .fill(
                    LinearGradient(colors: [Color.red.opacity(0.85), Color.purple.opacity(0.85)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            RoundedRectangle(cornerRadius: width * 0.15)
                .strokeBorder(.white.opacity(0.7), lineWidth: 1)
                .padding(width * 0.12)
            Image(systemName: "suit.spade.fill")
                .font(.system(size: width * 0.5))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
    }
}

/// A small fanned stack of face-down cards, used for opponents' hands.
struct FaceDownFan: View {
    let count: Int
    var cardWidth: CGFloat = 30

    var body: some View {
        HStack(spacing: -cardWidth * 0.6) {
            ForEach(0..<max(count, 0), id: \.self) { _ in
                CardBackView(width: cardWidth)
            }
        }
    }
}
