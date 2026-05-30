# Changelog

All notable changes to DE Profit Calculator are documented here. This project follows [Semantic Versioning](https://semver.org/).

## 1.0.0 – 2026-05-29

First public release.

### Added
- Expected-value (EV) calculation for disenchanting green items, using TSM-derived yield tables across 6 brackets (3 item-level ranges x armor/weapon).
- Batch tracking : add items by bag scan, see total cost, EV, and projected profit/loss.
- Bag scanner that finds DE-eligible items (iLvl 66+) with full item tooltips on hover.
- One-press disenchanting via a configurable hotkey or the featured-item icon on the Analysis tab (secure action button, hardware-event driven).
- Actual-mats entry with automatic inventory diffing, plus variance analysis comparing real yields against expectation (color-coded per material).
- Batch history with optional names, pagination, and all-time aggregate stats (items, invested, profit, ROI).
- AH price integration : pull material prices from TradeSkillMaster or Auctionator.
- Arcane Dust price tracker and an optional 5% AH-cut toggle for net-profit math.
- Cost attribution from AH purchases and COD mailbox deliveries for tracked items.
- CSV export of batch history (per-batch and all-time, with per-material counts) via a copy-paste dialog on the Results tab.
- Minimap button and the `/de` slash command family.

### Notes
- Built for the TBC Anniversary client (Interface 20505).
- All data is stored locally in SavedVariables; nothing is transmitted anywhere.
