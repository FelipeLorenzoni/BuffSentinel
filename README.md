# BuffSentinel

**Keep every buff up without thinking about it.** BuffSentinel watches the consumables and class buffs you choose and shows *only what is missing*, so a glance tells you whether you are ready to pull.

Made for **WoW Forever**.

## Features

- **Only what's missing** - your list stays hidden while every buff is up. A missing buff shows up with a pulsing red glow; one about to run out shows its timer in orange.
- **Click to fix it** - click an icon to use the item (stones and oils go on the right weapon) or cast the class buff on yourself, at your highest rank.
- **One-key rebuff** - bind *Use next missing buff* (Key Bindings > BuffSentinel) and press it a few times before a pull to rebuff yourself, one buff per press.
- **Build your list from your bags** - the editor scans your bags and pre-checks the likely buff consumables (elixirs, flasks, scrolls, buff food, stones and oils). Or drag any item onto the window.
- **Class buffs** - tick the self-buffs of your class: Mark of the Wild, Thorns, Power Word: Fortitude, Arcane Intellect, armors, aspects, blessings, Battle Shout and more. Group versions (Gift of the Wild, Prayer of Fortitude...) count too.
- **Equivalent buffs** - a stronger buff that doesn't stack counts as up (Fortitude instead of a Scroll of Stamina). Add your own per item.
- **Alerts before the fight** - on ready check, when entering a dungeon or raid, and after resurrecting there, a small panel lists what is missing and what is running low. It fades out on its own, can be dragged anywhere, and has an X to close it.
- **Low stock** - set a limit per item; below it the count turns yellow and the alert lists it.
- **Shopping list for Auctionator** - set a *Restock to* amount per item, click **Send to Auctionator** in the editor, and every item below its target lands in the Auctionator shopping list "BuffSentinel" with the amount you need. Prices and buying are up to Auctionator.
- **Not in bags** - choose how missing items you don't carry are shown: glow, dim, or hide.
- **Test warnings** - preview every kind of warning with your own list and settings.
- Food is matched by any *Well Fed*; weapon stones and oils by the weapon enchant. Buffs the addon doesn't know yet are learned the first time you use the item.

## How to use

1. Type **/bsent** to open the editor.
2. Under **In bags**, check what you want to watch and click **Add checked**. Under **Class buffs**, tick your self-buffs.
3. Close the editor. From now on, only missing buffs appear on the bar.

Tip: Shift+drag an icon to move the bar.

## Commands

| Command | What it does |
|---|---|
| `/bsent` | open the editor |
| `/bsent missing` | print what is missing |
| `/bsent check` | show the alert panel now |
| `/bsent test` | preview the warnings for 10 seconds |
| `/bsent lock` / `unlock` | lock the bar / show every item and move the bar |
| `/bsent warn <min>` | show a buff again before it runs out (0.5 = 30 s) |
| `/bsent notinbags glow\|dim\|hide` | how missing items you don't carry are shown |
| `/bsent help` | every command |

## Notes

- WoW Forever hides buff details during combat. The bar keeps the last known state (timers keep counting) and rearranges itself when combat ends.
- Settings and the list are saved per character.

## License

MIT - see `LICENSE`.
