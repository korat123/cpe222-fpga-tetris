# Piece randomizer

## What guideline games do
- **Random Generator (7-bag):** deal all seven pieces in a shuffled "bag", then refill. 7! = 5,040
  possible bags. ([Hard Drop Random Generator](https://harddrop.com/wiki/Random_Generator),
  [tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- Consequences: at most **12 pieces between two I pieces**; a run of S/Z is at most 4.
  ([Hard Drop Random Generator](https://harddrop.com/wiki/Random_Generator)).
  **Inference:** the same 12-piece bound holds for every piece type.
- **First piece:** in *TGM Ace* the first piece of the first bag is always I, J, L or T (never S, Z, O,
  which make a bad opening). This is that game's rule, not a general guideline rule.
  ([Hard Drop Random Generator](https://harddrop.com/wiki/Random_Generator))
- Some games use other bag sizes (8-bag, multi-bag). ([Hard Drop Random Generator](https://harddrop.com/wiki/Random_Generator))
- A memoryless random source (each piece independent) can produce long droughts and repeats; the bag
  exists to bound them. ([Hard Drop Random Generator](https://harddrop.com/wiki/Random_Generator))

## CHAOTETRIS now
- 16-bit LFSR (`rtl/game/lfsr.v`), free-running every clock; `piece_type` advances on `step`.
- Memoryless: repeats and droughts are possible (no bag). Never outputs 0.
- First piece: since #103 the LFSR steps every clock in the menu, so the first piece depends on the
  start-press time; any of the 7 can come first. `seed_load` is tied off in `tetris_top`.

## Gaps (proposals)
- A 7-bag would need 7 flags + a reject-and-retry step in lfsr (owner Atom). Low priority before the demo:
  the LFSR already feels random; document it as a known difference.
- Optional TGM-style first piece (I/J/L/T only): retry the LFSR while the type is S, Z or O at start.
