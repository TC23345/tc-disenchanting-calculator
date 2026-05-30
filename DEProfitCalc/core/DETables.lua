----------------------------------------------------------------------
-- DEProfitCalc  –  core/DETables.lua
-- Multi-bracket disenchant yield tables and the YIELD_CACHE builder.
-- Pure data + one builder function. Loads after Constants, before Core.
----------------------------------------------------------------------

-- Global addon namespace
DEProfitCalc = DEProfitCalc or {}
local addon = DEProfitCalc

-- ── Multi-Bracket Yield Tables ──
-- Each table: { matKey = { chance, minQty, maxQty, amountOfMats } }
-- amountOfMats = chance * (minQty + maxQty) / 2  (expected yield per DE)
--
-- Source: Warcraft Wiki Disenchanting_tables, cross-referenced with
-- TradeSkillMaster LibTSMData/Destroy/Disenchant.lua
--
-- Key pattern: armor favors dust (75%), weapons favor essence (75%).
-- Shard chance is ~3-5% for greens. Rare items always give 1 shard.

addon.DE_TABLES = {

    -- ══════════════════════════════════════════════
    -- VANILLA  (iLvl 5-65)
    -- ══════════════════════════════════════════════

    -- ── iLvl 5-15 ── Strange Dust / Lesser Magic Essence (NO shard)
    ["5-15_armor"] = {
        label    = "iLvl 5-15 Armor",
        mats     = { "sd", "lme" },
        yields   = {
            sd  = { chance = 0.800, minQty = 1, maxQty = 2, amountOfMats = 1.200 },
            lme = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
        },
    },
    ["5-15_weapon"] = {
        label    = "iLvl 5-15 Weapon",
        mats     = { "lme", "sd" },
        yields   = {
            lme = { chance = 0.800, minQty = 1, maxQty = 2, amountOfMats = 1.200 },
            sd  = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
        },
    },

    -- ── iLvl 16-20 ── Strange Dust / Greater Magic Essence / Small Glimmering Shard
    ["16-20_armor"] = {
        label    = "iLvl 16-20 Armor",
        mats     = { "sd", "gme", "sgs" },
        yields   = {
            sd  = { chance = 0.750, minQty = 2, maxQty = 3, amountOfMats = 1.875 },
            gme = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            sgs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["16-20_weapon"] = {
        label    = "iLvl 16-20 Weapon",
        mats     = { "gme", "sd", "sgs" },
        yields   = {
            gme = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            sd  = { chance = 0.200, minQty = 2, maxQty = 3, amountOfMats = 0.500 },
            sgs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },

    -- ── iLvl 21-25 ── Strange Dust / Lesser Astral Essence / Small Glimmering Shard
    -- Note: unusual 75/15/10 split (higher shard chance)
    ["21-25_armor"] = {
        label    = "iLvl 21-25 Armor",
        mats     = { "sd", "lae", "sgs" },
        yields   = {
            sd  = { chance = 0.750, minQty = 4, maxQty = 6, amountOfMats = 3.750 },
            lae = { chance = 0.150, minQty = 1, maxQty = 2, amountOfMats = 0.225 },
            sgs = { chance = 0.100, minQty = 1, maxQty = 1, amountOfMats = 0.100 },
        },
    },
    ["21-25_weapon"] = {
        label    = "iLvl 21-25 Weapon",
        mats     = { "lae", "sd", "sgs" },
        yields   = {
            lae = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            sd  = { chance = 0.150, minQty = 4, maxQty = 6, amountOfMats = 0.750 },
            sgs = { chance = 0.100, minQty = 1, maxQty = 1, amountOfMats = 0.100 },
        },
    },

    -- ── iLvl 26-30 ── Soul Dust / Greater Astral Essence / Large Glimmering Shard
    ["26-30_armor"] = {
        label    = "iLvl 26-30 Armor",
        mats     = { "sod", "gae", "lgs" },
        yields   = {
            sod = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            gae = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            lgs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["26-30_weapon"] = {
        label    = "iLvl 26-30 Weapon",
        mats     = { "gae", "sod", "lgs" },
        yields   = {
            gae = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            sod = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            lgs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },

    -- ── iLvl 31-35 ── Soul Dust / Lesser Mystic Essence / Small Glowing Shard
    ["31-35_armor"] = {
        label    = "iLvl 31-35 Armor",
        mats     = { "sod", "lmye", "sgws" },
        yields   = {
            sod  = { chance = 0.750, minQty = 2, maxQty = 5, amountOfMats = 2.625 },
            lmye = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            sgws = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["31-35_weapon"] = {
        label    = "iLvl 31-35 Weapon",
        mats     = { "lmye", "sod", "sgws" },
        yields   = {
            lmye = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            sod  = { chance = 0.200, minQty = 2, maxQty = 5, amountOfMats = 0.700 },
            sgws = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },

    -- ── iLvl 36-40 ── Vision Dust / Greater Mystic Essence / Large Glowing Shard
    ["36-40_armor"] = {
        label    = "iLvl 36-40 Armor",
        mats     = { "vd", "gmye", "lgws" },
        yields   = {
            vd   = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            gmye = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            lgws = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["36-40_weapon"] = {
        label    = "iLvl 36-40 Weapon",
        mats     = { "gmye", "vd", "lgws" },
        yields   = {
            gmye = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            vd   = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            lgws = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },

    -- ── iLvl 41-45 ── Vision Dust / Lesser Nether Essence / Small Radiant Shard
    ["41-45_armor"] = {
        label    = "iLvl 41-45 Armor",
        mats     = { "vd", "lne", "srs" },
        yields   = {
            vd  = { chance = 0.750, minQty = 2, maxQty = 5, amountOfMats = 2.625 },
            lne = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            srs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["41-45_weapon"] = {
        label    = "iLvl 41-45 Weapon",
        mats     = { "lne", "vd", "srs" },
        yields   = {
            lne = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            vd  = { chance = 0.200, minQty = 2, maxQty = 5, amountOfMats = 0.700 },
            srs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },

    -- ── iLvl 46-50 ── Dream Dust / Greater Nether Essence / Large Radiant Shard
    ["46-50_armor"] = {
        label    = "iLvl 46-50 Armor",
        mats     = { "dd", "gne", "lrs" },
        yields   = {
            dd  = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            gne = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            lrs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["46-50_weapon"] = {
        label    = "iLvl 46-50 Weapon",
        mats     = { "gne", "dd", "lrs" },
        yields   = {
            gne = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            dd  = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            lrs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },

    -- ── iLvl 51-55 ── Dream Dust / Lesser Eternal Essence / Small Brilliant Shard
    ["51-55_armor"] = {
        label    = "iLvl 51-55 Armor",
        mats     = { "dd", "lee", "sbs" },
        yields   = {
            dd  = { chance = 0.750, minQty = 2, maxQty = 5, amountOfMats = 2.625 },
            lee = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            sbs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["51-55_weapon"] = {
        label    = "iLvl 51-55 Weapon",
        mats     = { "lee", "dd", "sbs" },
        yields   = {
            lee = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            dd  = { chance = 0.220, minQty = 2, maxQty = 5, amountOfMats = 0.770 },
            sbs = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },

    -- ── iLvl 56-60 ── Illusion Dust / Greater Eternal Essence / Large Brilliant Shard
    ["56-60_armor"] = {
        label    = "iLvl 56-60 Armor",
        mats     = { "id", "gee", "lbs" },
        yields   = {
            id  = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            gee = { chance = 0.200, minQty = 1, maxQty = 2, amountOfMats = 0.300 },
            lbs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["56-60_weapon"] = {
        label    = "iLvl 56-60 Weapon",
        mats     = { "gee", "id", "lbs" },
        yields   = {
            gee = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.125 },
            id  = { chance = 0.220, minQty = 1, maxQty = 2, amountOfMats = 0.330 },
            lbs = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },

    -- ── iLvl 61-65 ── Illusion Dust / Greater Eternal Essence / Large Brilliant Shard
    -- (higher essence qty than 56-60: 2-3x instead of 1-2x)
    ["61-65_armor"] = {
        label    = "iLvl 61-65 Armor",
        mats     = { "id", "gee", "lbs" },
        yields   = {
            id  = { chance = 0.750, minQty = 2, maxQty = 5, amountOfMats = 2.625 },
            gee = { chance = 0.200, minQty = 2, maxQty = 3, amountOfMats = 0.500 },
            lbs = { chance = 0.050, minQty = 1, maxQty = 1, amountOfMats = 0.050 },
        },
    },
    ["61-65_weapon"] = {
        label    = "iLvl 61-65 Weapon",
        mats     = { "gee", "id", "lbs" },
        yields   = {
            gee = { chance = 0.750, minQty = 2, maxQty = 3, amountOfMats = 1.875 },
            id  = { chance = 0.220, minQty = 2, maxQty = 5, amountOfMats = 0.770 },
            lbs = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },

    -- ── Vanilla RARE (Blue) — Shards ──
    ["1-25_rare"] = {
        label    = "iLvl 1-25 Rare",
        mats     = { "sgs" },
        yields   = {
            sgs = { chance = 1.000, minQty = 1, maxQty = 1, amountOfMats = 1.000 },
        },
    },
    ["26-30_rare"] = {
        label    = "iLvl 26-30 Rare",
        mats     = { "lgs" },
        yields   = {
            lgs = { chance = 1.000, minQty = 1, maxQty = 1, amountOfMats = 1.000 },
        },
    },
    ["31-35_rare"] = {
        label    = "iLvl 31-35 Rare",
        mats     = { "sgws" },
        yields   = {
            sgws = { chance = 1.000, minQty = 1, maxQty = 1, amountOfMats = 1.000 },
        },
    },
    ["36-40_rare"] = {
        label    = "iLvl 36-40 Rare",
        mats     = { "lgws" },
        yields   = {
            lgws = { chance = 1.000, minQty = 1, maxQty = 1, amountOfMats = 1.000 },
        },
    },
    ["41-45_rare"] = {
        label    = "iLvl 41-45 Rare",
        mats     = { "srs" },
        yields   = {
            srs = { chance = 1.000, minQty = 1, maxQty = 1, amountOfMats = 1.000 },
        },
    },
    ["46-50_rare"] = {
        label    = "iLvl 46-50 Rare",
        mats     = { "lrs" },
        yields   = {
            lrs = { chance = 1.000, minQty = 1, maxQty = 1, amountOfMats = 1.000 },
        },
    },
    ["51-55_rare"] = {
        label    = "iLvl 51-55 Rare",
        mats     = { "sbs" },
        yields   = {
            sbs = { chance = 1.000, minQty = 1, maxQty = 1, amountOfMats = 1.000 },
        },
    },
    ["56-65_rare"] = {
        label    = "iLvl 56-65 Rare",
        mats     = { "lbs", "nc" },
        yields   = {
            lbs = { chance = 0.995, minQty = 1, maxQty = 1, amountOfMats = 0.995 },
            nc  = { chance = 0.005, minQty = 1, maxQty = 1, amountOfMats = 0.005 },
        },
    },

    -- ── Vanilla EPIC (Purple) — Shards/Crystals ──
    ["40-45_epic"] = {
        label    = "iLvl 40-45 Epic",
        mats     = { "srs" },
        yields   = {
            srs = { chance = 1.000, minQty = 2, maxQty = 4, amountOfMats = 3.000 },
        },
    },
    ["46-50_epic"] = {
        label    = "iLvl 46-50 Epic",
        mats     = { "lrs" },
        yields   = {
            lrs = { chance = 1.000, minQty = 2, maxQty = 4, amountOfMats = 3.000 },
        },
    },
    ["51-55_epic"] = {
        label    = "iLvl 51-55 Epic",
        mats     = { "sbs" },
        yields   = {
            sbs = { chance = 1.000, minQty = 2, maxQty = 4, amountOfMats = 3.000 },
        },
    },
    ["56-65_epic"] = {
        label    = "iLvl 56-65 Epic",
        mats     = { "nc" },
        yields   = {
            nc  = { chance = 1.000, minQty = 1, maxQty = 2, amountOfMats = 1.500 },
        },
    },

    -- ══════════════════════════════════════════════
    -- TBC  (iLvl 66+)
    -- ══════════════════════════════════════════════

    -- iLvl 66–79 GREEN ARMOR
    ["66-79_armor"] = {
        label    = "iLvl 66-79 Armor",
        mats     = { "ad", "lpe", "sps" },
        yields   = {
            ad  = { chance = 0.750, minQty = 1, maxQty = 3, amountOfMats = 1.500 },
            lpe = { chance = 0.220, minQty = 1, maxQty = 3, amountOfMats = 0.340 },
            sps = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },
    -- iLvl 66–79 GREEN WEAPON
    ["66-79_weapon"] = {
        label    = "iLvl 66-79 Weapon",
        mats     = { "lpe", "ad", "sps" },
        yields   = {
            lpe = { chance = 0.750, minQty = 1, maxQty = 3, amountOfMats = 1.175 },
            ad  = { chance = 0.220, minQty = 1, maxQty = 3, amountOfMats = 0.440 },
            sps = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },
    -- iLvl 80–99 GREEN ARMOR
    ["80-99_armor"] = {
        label    = "iLvl 80-99 Armor",
        mats     = { "ad", "lpe", "sps" },
        yields   = {
            ad  = { chance = 0.750, minQty = 2, maxQty = 3, amountOfMats = 1.800 },
            lpe = { chance = 0.220, minQty = 2, maxQty = 3, amountOfMats = 0.550 },
            sps = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },
    -- iLvl 80–99 GREEN WEAPON
    ["80-99_weapon"] = {
        label    = "iLvl 80-99 Weapon",
        mats     = { "lpe", "ad", "sps" },
        yields   = {
            lpe = { chance = 0.750, minQty = 2, maxQty = 3, amountOfMats = 1.850 },
            ad  = { chance = 0.220, minQty = 2, maxQty = 3, amountOfMats = 0.550 },
            sps = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },
    -- iLvl 100+ GREEN ARMOR
    ["100+_armor"] = {
        label    = "iLvl 100+ Armor",
        mats     = { "ad", "gpe", "lps" },
        yields   = {
            ad  = { chance = 0.750, minQty = 2, maxQty = 5, amountOfMats = 2.550 },
            gpe = { chance = 0.220, minQty = 1, maxQty = 2, amountOfMats = 0.330 },
            lps = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },
    -- iLvl 100+ GREEN WEAPON
    ["100+_weapon"] = {
        label    = "iLvl 100+ Weapon",
        mats     = { "gpe", "ad", "lps" },
        yields   = {
            gpe = { chance = 0.750, minQty = 1, maxQty = 2, amountOfMats = 1.100 },
            ad  = { chance = 0.220, minQty = 2, maxQty = 5, amountOfMats = 0.770 },
            lps = { chance = 0.030, minQty = 1, maxQty = 1, amountOfMats = 0.030 },
        },
    },

    -- ══════════════════════════════════════════════
    -- TBC RARE (Blue) — Shards with rare Crystal proc
    -- ══════════════════════════════════════════════

    ["66-99_rare"] = {
        label    = "iLvl 66-99 Rare",
        mats     = { "sps", "nc" },
        yields   = {
            sps = { chance = 0.995, minQty = 1, maxQty = 1, amountOfMats = 0.995 },
            nc  = { chance = 0.005, minQty = 1, maxQty = 1, amountOfMats = 0.005 },
        },
    },
    ["100+_rare"] = {
        label    = "iLvl 100+ Rare",
        mats     = { "lps", "vc" },
        yields   = {
            lps = { chance = 0.995, minQty = 1, maxQty = 1, amountOfMats = 0.995 },
            vc  = { chance = 0.005, minQty = 1, maxQty = 1, amountOfMats = 0.005 },
        },
    },

    -- ══════════════════════════════════════════════
    -- TBC EPIC (Purple) — Crystals
    -- ══════════════════════════════════════════════

    ["66-99_epic"] = {
        label    = "iLvl 66-99 Epic",
        mats     = { "nc" },
        yields   = {
            nc  = { chance = 1.000, minQty = 1, maxQty = 2, amountOfMats = 1.500 },
        },
    },
    ["100+_epic"] = {
        label    = "iLvl 100+ Epic",
        mats     = { "vc" },
        yields   = {
            vc  = { chance = 1.000, minQty = 1, maxQty = 2, amountOfMats = 1.500 },
        },
    },
}

-- ── Computed expected yields per table ──
-- Populated at load time by addon.BuildYieldCache()
addon.YIELD_CACHE = {}

--- Build expected yield values from TSM's pre-computed amountOfMats
--- amountOfMats is the authoritative expected quantity per disenchant,
--- accounting for non-uniform quantity distributions within each range.
function addon.BuildYieldCache()
    for tableKey, tbl in pairs(addon.DE_TABLES) do
        addon.YIELD_CACHE[tableKey] = {}
        for matKey, data in pairs(tbl.yields) do
            addon.YIELD_CACHE[tableKey][matKey] = data.amountOfMats
        end
    end
end
addon.BuildYieldCache()
