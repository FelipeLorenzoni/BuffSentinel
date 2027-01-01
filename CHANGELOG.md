# Changelog

## Unreleased

- Clean up page: items that can't be mailed (soulbound, conjured) have a group of their own, so what can go to your bank character is easy to tell apart.

## 0.11.0

- Clean up page in the editor: consumables in your bags that are weaker than an item on your list, or not on it at all, with vendor and Auction House prices. *Sell checked* sells them to an open vendor (12 stacks a click, so everything fits in the buyback tab); *Mail to bank* attaches them to a mail for your bank character, which you check and send yourself. Only weaker items whose stronger version you carry come pre-checked.

## 0.10.5

- Fixed: two items whose buffs have the same name (Scroll of Agility +5 and Elixir of Lesser Agility +8, both "Agility") were taken for each other, so using the scroll took the elixir off the bar. Buffs are now matched by spell ID.
- Two elixirs or scrolls on your list that raise the same stat: while the stronger one is up the weaker one isn't asked for, but with only the weaker one up the stronger one still shows, so you always use the best. The weaker one gets an amber "Weaker" badge in the editor saying which item on your list is stronger, so you can remove it. The From bags page shows the same badge on a bag item that is weaker than one already on your list, and doesn't pre-check it.

## 0.10.4

- News page in the editor: what changed in this version, a thank-you, and links to copy for comments (CurseForge) and bug reports (GitHub). After an update its menu item shows a small dot until you open it. `/bsent news` opens it.

## 0.10.3

- Fixed: a class buff cast in combat (Mark of the Wild, Arcane Intellect...) stayed "missing" until combat ended. It now counts as up as soon as the cast goes through, and its icon disappears.
- Fixed: weapon stones, oils and imbues put on in combat now count as up right away too, when the game hides weapon enchants in combat. With the same stone on both hands, the hand whose icon you clicked gets it.
- Fixed: in combat the "Use next missing buff" key used the same item on every press (the addon can't change it in combat), wasting one each time. It now moves on to the next missing buff after each press, skips buffs whose icon you already clicked, and an icon can't be clicked after the key used it.

## 0.10.2

- Fixed: a consumable used in combat (a scroll, an elixir) stayed "missing" until combat ended, because WoW Forever hides buffs in combat. Now, when a tracked item leaves your bags in combat, it counts as up right away and its icon disappears (the empty spot closes when combat ends). Each icon can be clicked once per fight, so a second click no longer uses (and wastes) another one. Once combat ends the real buffs take over.
- Fixed: a buff that ended or was removed in combat could stay "up" well after combat. If the game still hid the buffs at the moment combat ended, the old picture stayed until some buff changed. The buffs are now read again every half second until they can be read.
- Fixed: an elixir could stay "missing" or "expiring" with its buff up (seen with Elixir of Lesser Defense). The addon had taken a buff another player cast on you right after you drank it (Arcane Intellect, Blessing of Might) for the elixir's buff, and followed that buff's timer. Now the item's own buff is always checked first, buffs with no known source or from the world (Camp Benefits, Might of Stormwind, Rallying Cry...) are never learned, and an item whose own buff showed up learns nothing. Buffs learned by older versions are forgotten once; items relearn them on next use if they really need to.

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
