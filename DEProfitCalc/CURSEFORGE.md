# CurseForge listing copy

Paste-ready text for the CurseForge project form. Not shipped to players – this is a publishing helper. (Safe to leave in the repo, or delete before zipping if you'd rather not ship it.)

---

## Project name

DE Profit Calculator

## Summary (one line)

Know whether a batch of greens is worth disenchanting : EV from TSM-derived yield tables, AH price import, bag scanning, and real-vs-expected variance tracking.

## Categories / tags

- Primary category: **Auction House & Vendors** (alternate: Professions)
- Tags: disenchant, enchanting, gold-making, auction house, professions, TBC, data export

## Game version

The Burning Crusade Classic / TBC Anniversary – Interface **20505**.

## License

MIT.

---

## Full description (markdown – paste into the CurseForge description editor)

**Should I disenchant these greens, or just vendor them?** DE Profit Calculator answers that for every batch, with numbers instead of guesses.

It uses TSM-derived disenchant yield tables across 6 brackets (3 item-level ranges x armor/weapon) to compute the expected value of a stack of greens, tracks what you actually paid (AH buyouts, COD mail, manual entry), and then records what you actually got back so you can see your real return vs the statistical expectation.

### Features

- **Expected-value calculation** per item and per batch, from yield tables tuned for TBC.
- **Bag scanner** that finds every DE-eligible item (iLvl 66+) with full tooltips.
- **Batch tracking** : total cost in, expected mats out, projected profit/loss.
- **One-press disenchanting** via a configurable hotkey or a click on the featured item.
- **Actual-mats entry** with automatic inventory diffing, and **variance analysis** color-coded per material.
- **Batch history** with all-time stats (items, invested, profit, ROI) and pagination.
- **AH price import** from TradeSkillMaster or Auctionator (or enter prices by hand).
- **Arcane Dust tracker** and an optional 5% AH-cut toggle for net-profit math.
- **CSV export** of your full history to paste into a spreadsheet.

### Getting started

1. Type `/de` to open the window. It scans your bags and pre-selects DE-eligible items.
2. Add them to a batch, disenchant with the hotkey or featured icon, and let the mats tracker auto-fill.
3. Save the batch and review profit, ROI, and variance on the Results tab.

### Optional addons

TradeSkillMaster or Auctionator enable one-click AH price import. Neither is required – you can enter material prices manually.

### Privacy

All data stays on your machine in SavedVariables. Nothing is transmitted anywhere.
