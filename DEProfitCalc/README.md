# DE Profit Calculator

A World of Warcraft addon for **TBC Anniversary Edition** that answers one question: *should I disenchant these greens, or vendor them?* Track batch purchases, compute expected value from disenchanting using TSM-derived yield tables, and record actual results for variance analysis.

### Who it's for

- **Gold-makers** running the green-item disenchant shuffle who want real cost-in vs mats-out numbers per batch, not guesses.
- **Everyday enchanters** who just want to know whether a bag of greens is worth DE'ing before they burn the mats.

## Features

- **Expected Value (EV) calculation** using TSM-derived yield tables across 6 DE brackets (3 iLvl ranges x armor/weapon)
- **Batch tracking** — add items via bag scan, see total cost, EV, and projected profit/loss
- **Bag scanner** — automatically finds DE-eligible items (iLvl 66+) in your bags, sorted by bag/slot, with full item tooltips on hover
- **One-press disenchanting** — configurable hotkey casts Disenchant on the next batch item via a secure action button. Or just click the featured-item icon on the Analysis tab.
- **Actual mats entry** — automatic inventory diffing records what you actually received and compares against expected yields
- **Variance analysis** — see how your real results compare to statistical expectations, color-coded green/red per material
- **Batch history** — save completed batches with optional names, all-time aggregate stats (items, invested, profit, ROI), and pagination
- **AH price integration** — pull material prices from the Auction House (TSM/Auctionator) to keep EV calculations current
- **Arcane Dust tracker** — track AD purchase prices and calculate flip profitability
- **AH cut toggle** — optionally factor in the 5% AH cut when computing net profit
- **Cost attribution** — automatically pulls AH purchase costs and COD mailbox prices for tracked items
- **CSV export** : copy your full batch history (per-batch and all-time, with per-material counts) out of the Results tab to paste into a spreadsheet

## Installation

Copy the `DEProfitCalc` folder to your AddOns directory:

```
World of Warcraft\_anniversary_\Interface\AddOns\DEProfitCalc\
```

Restart the game or type `/reload` if already logged in.

## Usage

Type `/de` to open the main window. It scans bags automatically and pre-selects all DE-eligible items. The addon has three tabs:

| Tab | Purpose |
|-----|---------|
| **Input** | Bag scanner with checkboxes per item, AH prices, settings (DE hotkey capture, AH-cut toggle) |
| **Analysis** | Featured next-up item with click-to-DE, embedded materials tracker (expected vs. actual), Save Results |
| **Results** | Saved batch history with pagination, edit/delete rows, all-time aggregate stats |

### Workflow

1. `/de` opens the window on the Input tab and pre-selects DE-eligible items in your bags.
2. Press your configured hotkey on Tab 1 — selected items are added to the batch and the window switches to Analysis.
3. On Analysis, press the hotkey again (or click the featured item's icon) to cast Disenchant on the next item. Repeat until the batch is empty.
4. The materials tracker auto-fills "Actual" counts via inventory diffing.
5. Click the icon (now showing the placeholder) or the **Save Results** button to save the batch to history.

The DE hotkey is configured under **Settings** on the Input tab — click "Set Hotkey", press a key (modifiers supported), then Confirm.

### Exporting your history

On the **Results** tab, click **Export** to open a copy box containing your full batch history as CSV (one row per batch plus an all-time total, with per-material counts). WoW addons can't write files to disk directly, so press Ctrl+C to copy the text and paste it into a `.csv` of your own. The dialog suggests a filename built from your character name and the date.

### Slash Commands

| Command | Description |
|---------|-------------|
| `/de` | Open window + scan bags + auto-select |
| `/de toggle` | Toggle the window without rescanning |
| `/de prices` | Show current AH prices and EV in chat |
| `/de ev` | Show EV breakdown for all yield tables |
| `/de tables` | List all DE yield tables with their EVs |
| `/de scan` | Scan bags for disenchantable items (chat output) |
| `/de history` | Show saved batch results in chat |
| `/de ad` | Arcane Dust buy/sell price tracker |
| `/de ad reset` | Clear AD tracker history |
| `/de reset` | Clear the current batch |
| `/de debug` | Toggle debug mode |

Aliases for `/de`: `/deprof`, `/deprofitcalc`

## Requirements

- WoW TBC Anniversary Edition (Interface 20505)
- Enchanting profession (for disenchanting)

### Optional (recommended)

- **TradeSkillMaster (TSM)** or **Auctionator** — enables one-click AH price import via the "Pull from AH" button. Without either addon, you can still enter material prices manually.

## Compatibility

Built and tested for the **TBC Anniversary** client (Interface **20505**), which runs on the modern 10.x WoW engine. The yield tables and disenchant logic are tuned for The Burning Crusade. It is not designed for Wrath Classic, Cataclysm Classic, or Retail, and the iLvl brackets won't match those item pools.

## Your data

The addon stores everything locally in WoW's SavedVariables (`WTF\Account\...\SavedVariables\DEProfitCalc.lua`) – nothing is ever sent anywhere. That saved data includes your batch history with item names and, where a tracked item arrived by mail, the character name of the sender. Keep that in mind before sharing your SavedVariables file (for example in a bug report).

## License

[MIT](LICENSE)
