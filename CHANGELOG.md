# Changelog

## Unreleased

- "Send to Auctionator" button in the editor: creates the Auctionator shopping list "BuffSentinel" with every item below its new per-item "Restock to" amount (default 10, food 20), quantity = what is missing.

## 0.9.0 (beta)

First public release.

- Bar that shows only missing (or expiring) consumable and class buffs, with a pulsing glow; click to use or cast.
- Editor (/bsent): build the list from your bags or by dragging items, class buffs tab, reorder, item types, per-item settings.
- Equivalent buffs: stronger buffs that don't stack count as up (defaults for Stamina, Intellect and Spirit scrolls).
- Key binding "Use next missing buff" to rebuff with one key.
- Alert panel on ready check, entering a dungeon or raid, and resurrecting there; draggable, fades out, X to close.
- Per-item low stock warning.
- "Not in bags" option: glow, dim or hide missing items you don't carry.
- Test warnings preview.
- Learns the buff of unknown consumables from your own use (buffs cast by other players are ignored).
