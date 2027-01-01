# BuffSentinel

**Keep every buff up without thinking about it.** BuffSentinel watches the consumables and class buffs you choose and shows *only what is missing*, so a glance tells you whether you are ready to pull.

Made for **WoW Forever**.

## Features

- **Only what's missing** - your list stays hidden while every buff is up. A missing buff shows up with a pulsing red glow; one about to run out shows its timer in orange.
- **Click to fix it** - click an icon to use the item (stones and oils go on the right weapon) or cast the class buff on yourself, at your highest rank.
- **One-key rebuff** - bind *Use next missing buff* (Key Bindings > BuffSentinel) and press it a few times before a pull to rebuff yourself, one buff per press.
- **Build your list from your bags** - the editor scans your bags and pre-checks the likely buff consumables (elixirs, flasks, scrolls, buff food, stones and oils). Or drag any item onto the window.
- **Presets** - no list yet, or nothing in your bags? Pick your class, spec and level and one of four spending tiers (Budget, Best value, Max, Luxury) and get a ready-made consumable list for levels 1 to 60. Add it with one click, then send it to Auctionator to buy everything.
- **Class buffs** - tick the self-buffs of your class: Mark of the Wild, Thorns, Power Word: Fortitude, Arcane Intellect, armors, aspects, blessings, Battle Shout and more. Group versions (Gift of the Wild, Prayer of Fortitude...) count too.
- **Equivalent buffs** - a stronger buff that doesn't stack counts as up (Fortitude instead of a Scroll of Stamina). Add your own per item.
- **Alerts before the fight** - on ready check, when entering a dungeon or raid, and after resurrecting there, a small panel lists what is missing and what is running low. It fades out on its own, can be dragged anywhere, and has an X to close it.
- **Low stock** - set a limit per item; below it the count turns yellow and the alert lists it.
- **Shopping list for Auctionator** - set a *Restock to* amount per item, click **Send to Auctionator** in the editor, and every item below its target lands in the Auctionator shopping list "BuffSentinel" with the amount you need. Prices and buying are up to Auctionator.
- **Estimated cost** - with Auctionator (or TSM) installed, the editor turns the last Auction House prices into gold per hour for your list and for each preset, and the "Send to Auctionator" tooltip shows the estimated total.
- **Upgrade hints** - an item on your list gets a green *Upgrade* badge when a stronger item of the same kind exists for your level (Scroll of Stamina -> Scroll of Stamina II at 20). *Replace* swaps it and keeps its settings.
- **Clean up your bags** - the *Clean up* page lists consumables that are weaker than an item on your list, or not on it. Check them and click **Sell checked** at a vendor, or **Mail to bank** at a mailbox: it fills in your bank character and attaches the items, and you press Send.
- **Hide the bar for a while** - know a buff is missing and don't want it now? `/bsent hide [minutes]`, the *Hide bar* button in Settings, or left-click the minimap button. The bar comes back when the time is up or when you press *Use next missing buff*; automatic alerts stay quiet meanwhile.
- **Not in bags** - choose how missing items you don't carry are shown: glow, dim, or hide.
- **Test warnings** - preview every kind of warning with your own list and settings.
- Food is matched by any *Well Fed*; weapon stones and oils by the weapon enchant. Buffs the addon doesn't know yet are learned the first time you use the item.

## How to use

1. Type **/bsent** to open the editor.
2. Under **From bags**, check what you want to watch and click **Add checked** (empty bags? use **Presets**). Under **Class buffs**, tick your self-buffs.
3. Close the editor. From now on, only missing buffs appear on the bar.

Tip: Shift+drag an icon to move the bar. Minimap button: left-click hides/shows the bar, right-click opens the editor, drag to move it.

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
| `/bsent hide [min]` / `show` | hide the bar for a while (30 min by default) / bring it back |
| `/bsent minimap` | show or hide the minimap button |
| `/bsent news` | open the News page: what's new, and where to leave comments or report bugs |
| `/bsent help` | every command |

## Notes

- WoW Forever hides buff details during combat. The bar keeps the last known state (timers keep counting) and rearranges itself when combat ends. A consumable, class buff or weapon stone/oil you use in combat counts as up right away and its icon disappears. In combat the "Use next missing buff" key moves on to the next missing buff each time you press it.
- Settings and the list are saved per character.

## License

MIT - see `LICENSE`.
