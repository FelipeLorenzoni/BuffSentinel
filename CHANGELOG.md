# Changelog

## Unreleased

## 0.10.1 (beta)

- Marked compatible with WoW Forever 1.60.2 as well as 1.60.1.
- Fixed: food could stay hidden without Well Fed. Getting Well-Rested (entering an inn or a city) soon after eating made the addon take Well-Rested for the food's buff. Food now counts as up only with Well Fed, Well-Rested is never learned as an item's buff, and buffs learned that way are forgotten on login.

## 0.10.0 (beta)

- Presets tab in the editor: a ready-made consumable list for a class, spec (role) and level 1-60, at four tiers (Budget, Best value, Max, Luxury). Items are added by ID, so it works with empty bags; the editor opens on it when the list and the bags are empty. When several items give the same buff (e.g. the +5 Stamina foods), the preset picks the cheapest on the Auction House. Buffs shorter than 15 minutes are never suggested.
- The same stone can now be on the list twice, once per hand.
- Hide the bar for a while when you know buffs are missing and don't want them now: `/bsent hide [minutes]` (30 by default, adjustable in Settings), `/bsent show`, a "Hide bar" button in Settings, or the new minimap button (left-click hide/show, right-click editor, drag to move; `/bsent minimap` toggles it). The bar comes back by itself when the time is up or when you press the "Use next missing buff" key. Automatic alerts stay quiet while it is hidden.
- Upgrade hints: items on your list get a green "Upgrade" badge when a stronger item of the same kind exists for your level (e.g. Scroll of Stamina -> Scroll of Stamina II at 20). The item panel shows it with a "Replace" button that keeps the item's type, place and stock settings.
- New editor layout: a menu on the left (My list, From bags, Class buffs, Presets, Settings) with the list's status counts, cost per hour and the Auctionator button; tables grouped by kind with status dots, stock and icon actions; item settings in a side panel; settings on their own page.
- Estimated cost: last Auction House prices from Auctionator (or TSM) turned into gold per hour for your list and for a preset, and the estimated total in the "Send to Auctionator" tooltip. Buff durations are learned from your own buffs.
- Class, spec, tier and type pickers are dropdowns.
- The addon icon is the BuffSentinel logo.
- Fixed: item names that showed as "#ID" until something else refreshed the editor.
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
