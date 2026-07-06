# Bourré

A SwiftUI implementation of **Cajun Bourré** — the fast, cutthroat trick-taking
gambling game from South Louisiana. Ante up, take the most tricks to win the
pot, and whatever you do, don't get *bourréd*.

<!-- Add a screenshot here, e.g.:
![The Bourré table](Docs/screenshot.png)
-->

## How to play

Bourré is a trick-taking game with a sting. Each hand runs like this:

1. **Ante.** Every player pays into the pot.
2. **Deal.** Everyone gets five cards, and one card is turned up to set **trump**.
3. **Play or fold.** Looking at your hand, you decide whether to stay in. Fold
   and you're out for the hand — but you risk nothing more.
4. **Discard and draw.** Players who stayed may swap weak cards for fresh ones.
5. **Five tricks.** Play out the hand under Bourré's iron rule: **you must
   always try to win the trick if you legally can** — follow suit and head the
   trick, or trump in when you're void.
6. **Settle.** Whoever takes the most tricks wins the pot.

The catch that gives the game its name: if you **stay in and win no tricks**,
you get **bourréd** — you must match the entire pot, which rolls into the next
hand. Stay greedy and you can lose far more than your ante. A tie for most
tricks also explodes the pot: it carries over and the tied players each match
it.

## Features

- **Full rules engine** — antes, dealing, the play/fold decision,
  discard-and-draw, legal-play enforcement (the must-win rule), trick
  resolution, and the bourré / tie penalties.
- **Three AI opponents** — Boudreaux, Thibodeaux, and Fontenot each decide
  whether to play, which cards to pitch, and how to play a trick (win as
  cheaply as possible, else duck low).
- **Animated table** — a completed trick sweeps across the felt to the exact
  seat that won it, the winner's spot pulses with a trophy, and trick counts
  tick up as the cards land.
- **Readable turn-by-turn narration** — a banner and a rolling log describe
  every play in plain language ("You win trick 3 with A♠").

## Architecture

The app is a small, dependency-free SwiftUI project split into four files:

| File | Responsibility |
| --- | --- |
| `BourreGame.swift` | The `@Observable` rules engine and AI — all game state, phases, legal-play logic, trick resolution, and settlement. |
| `Card.swift` | Core models: `Suit`, `Rank`, `Card`, `PlayedCard`, and a shuffleable `Deck`. |
| `CardView.swift` | Reusable card rendering — the card face, the face-down back, and a fanned stack for opponents' hands. |
| `ContentView.swift` | The table UI and app entry point, driven entirely by the game's observable state. |

Trick play is driven by Swift concurrency (`async`/`await`) rather than Combine:
AI turns run in a `Task` with brief pauses so each play is legible, guarded
against re-entrancy so a fast double-tap can't desync the hand.

## Requirements

- Xcode 27 or later
- iOS 27 SDK (deployment target 27.0)
- Swift 5

## Running

Open `Bourre.xcodeproj` in Xcode, select an iOS Simulator (or a device), and
run. Tap **Deal Hand** to start, then **Play**/**Fold**, swap cards, and tap a
card to play it into the trick.

## License

No license has been specified yet. Add one if you intend for others to use or
contribute to this project.
