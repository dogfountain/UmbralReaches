# Pillars

Umbral Reaches is a short, dark, solo action game about carrying light into a valley the sky is draining.

1. **The dark is the clock.** Gloom rises away from light; everything else in the night is measured against it. If a system makes the player forget the dark, it does not ship.
2. **Warmth is earned.** Light on screen is light the player made or reached: a brazier kindled, a fire lit, a bell rung. Nothing glows for free.
3. **The world teaches.** A mechanic that needs a sentence of UI text is wrong. Show it in the place, the person, the enemy; fix the design before adding the tooltip.
4. **Small and finished beats big and promised.** A thirty-minute slice that is whole is worth more than a night that is wide and half-built.

## Not this game

- An MMO treadmill (gear grind for its own sake, borrowed MMO scaffolding). The five daily quest chains are an exception Luke kept on 14 Nov 2026, for content (docs/DECISIONS.md).
- A survival-crafter (hunger, durability, base-building).
- An open world (a map to clear; the Realm is a path through one night, not a checklist).

## Kept by decision

Item level, gear sets and rested XP stay, by Luke's decision of 5 November. Fit them to the pillars. See `docs/DECISIONS.md`.

## How to use this

Before adding anything, ask which pillar it serves. If the answer is none, or only "more", leave it out.
## Where the game stands against these (10 Nov 2026)

- The consolidation phase ended on 6 November 2026 (`docs/DECISIONS.md`: "Consolidation ends").
- The Realm was 520 x 390 m in the same DECISIONS row; it is 1110 x 822 m now (doubled on 15 November, spread 1.5 times on 24 November: `core/world/realm/realm_layout.gd` BOUNDS). The full night is the default (6 November); the 30-minute slice is behind `-- --slice`.
- Item level, gear sets and rested XP are kept by decision (5 November).
- Pillar 4 and the "not an open world" line are in tension with these decisions; the decisions stand, and this file records the tension rather than hiding it.
