----------------------------------------------------------------------
-- DEProfitCalc  –  core/Constants.lua
-- Materials, colors, fonts, backdrops, spell IDs, default prices,
-- weapon/armor types. No behavior, no event handlers — pure data.
----------------------------------------------------------------------

-- Global addon namespace
DEProfitCalc = DEProfitCalc or {}
local addon = DEProfitCalc

----------------------------------------------------------------------
-- SHARED ASSET PATHS / IDS (introduced for Phase 5 cleanup)
----------------------------------------------------------------------

addon.FONT_NORMAL          = "Fonts\\FRIZQT__.TTF"
addon.DISENCHANT_SPELL_ID  = 13262
addon.ICON_FALLBACK        = "Interface\\Icons\\INV_Misc_QuestionMark"

----------------------------------------------------------------------
-- ENCHANTING MATERIALS (Vanilla + TBC)
----------------------------------------------------------------------

-- Vanilla tiers (by iLvl bracket)
addon.VANILLA_LOW_MATS  = { "sd", "lme", "gme", "sgs", "lgs" }          -- iLvl 5-25
addon.VANILLA_MID_MATS  = { "sod", "lae", "gae", "sgws", "lgws" }       -- iLvl 26-35
addon.VANILLA_MID2_MATS = { "vd", "lmye", "gmye", "srs", "lrs" }        -- iLvl 36-45
addon.VANILLA_HIGH_MATS = { "dd", "lne", "gne", "id", "lee", "gee", "sbs", "lbs" }  -- iLvl 46-65

-- TBC materials (iLvl 66+)
addon.TBC_MATS = { "ad", "lpe", "gpe", "sps", "lps", "vc", "nc" }

-- Cloth materials (crafted, not DE outputs). Price is editable like DE mats;
-- used only for display/derivation (bolt cost, cloth recipes). NOT in ALL_MATS.
addon.CLOTH_MATS = { "bolt" }

-- Union of all Vanilla tiers (backward compat)
addon.VANILLA_MATS = {}
for _, group in ipairs({ addon.VANILLA_LOW_MATS, addon.VANILLA_MID_MATS, addon.VANILLA_MID2_MATS, addon.VANILLA_HIGH_MATS }) do
    for _, k in ipairs(group) do table.insert(addon.VANILLA_MATS, k) end
end

-- Master list: all materials
addon.ALL_MATS = {}
for _, k in ipairs(addon.VANILLA_MATS) do table.insert(addon.ALL_MATS, k) end
for _, k in ipairs(addon.TBC_MATS) do table.insert(addon.ALL_MATS, k) end

addon.MAT_NAMES = {
    -- Vanilla iLvl 5-25
    sd   = "Strange Dust",
    lme  = "Lesser Magic Essence",
    gme  = "Greater Magic Essence",
    sgs  = "Small Glimmering Shard",
    lgs  = "Large Glimmering Shard",
    -- Vanilla iLvl 26-35
    sod  = "Soul Dust",
    lae  = "Lesser Astral Essence",
    gae  = "Greater Astral Essence",
    sgws = "Small Glowing Shard",
    lgws = "Large Glowing Shard",
    -- Vanilla iLvl 36-45
    vd   = "Vision Dust",
    lmye = "Lesser Mystic Essence",
    gmye = "Greater Mystic Essence",
    srs  = "Small Radiant Shard",
    lrs  = "Large Radiant Shard",
    -- Vanilla iLvl 46-65
    dd   = "Dream Dust",
    lne  = "Lesser Nether Essence",
    gne  = "Greater Nether Essence",
    id   = "Illusion Dust",
    lee  = "Lesser Eternal Essence",
    gee  = "Greater Eternal Essence",
    sbs  = "Small Brilliant Shard",
    lbs  = "Large Brilliant Shard",
    -- TBC iLvl 66+
    ad   = "Arcane Dust",
    lpe  = "Lesser Planar Essence",
    gpe  = "Greater Planar Essence",
    sps  = "Small Prismatic Shard",
    lps  = "Large Prismatic Shard",
    vc   = "Void Crystal",
    nc   = "Nexus Crystal",
    -- Cloth (crafted, not a DE output)
    bolt = "Bolt of Netherweave",
}

addon.MAT_SHORT = {
    -- Vanilla iLvl 5-25
    sd   = "SD",
    lme  = "LME",
    gme  = "GME",
    sgs  = "SGS",
    lgs  = "LGS",
    -- Vanilla iLvl 26-35
    sod  = "SoD",
    lae  = "LAE",
    gae  = "GAE",
    sgws = "SGwS",
    lgws = "LGwS",
    -- Vanilla iLvl 36-45
    vd   = "VD",
    lmye = "LMyE",
    gmye = "GMyE",
    srs  = "SRS",
    lrs  = "LRS",
    -- Vanilla iLvl 46-65
    dd   = "DD",
    lne  = "LNE",
    gne  = "GNE",
    id   = "ID",
    lee  = "LEE",
    gee  = "GEE",
    sbs  = "SBS",
    lbs  = "LBS",
    -- TBC iLvl 66+
    ad   = "AD",
    lpe  = "LPE",
    gpe  = "GPE",
    sps  = "SPS",
    lps  = "LPS",
    vc   = "VC",
    nc   = "NC",
}

addon.MAT_ITEM_IDS = {
    -- Vanilla iLvl 5-25
    sd   = 10940,
    lme  = 10938,
    gme  = 10939,
    sgs  = 10978,
    lgs  = 11084,
    -- Vanilla iLvl 26-35
    sod  = 11083,
    lae  = 10998,
    gae  = 11082,
    sgws = 11138,
    lgws = 11139,
    -- Vanilla iLvl 36-45
    vd   = 11137,
    lmye = 11134,
    gmye = 11135,
    srs  = 11177,
    lrs  = 11178,
    -- Vanilla iLvl 46-65
    dd   = 11176,
    lne  = 11174,
    gne  = 11175,
    id   = 16204,
    lee  = 16202,
    gee  = 16203,
    sbs  = 14343,
    lbs  = 14344,
    -- TBC iLvl 66+
    ad   = 22445,
    lpe  = 22447,
    gpe  = 22446,
    sps  = 22448,
    lps  = 22449,
    vc   = 22450,
    nc   = 20725,
    -- Cloth
    bolt = 21877,  -- Bolt of Netherweave
}

addon.CRAFT_ITEM_IDS = {
    arcanedust = 22445,
}

----------------------------------------------------------------------
-- AUCTION HOUSE
----------------------------------------------------------------------

addon.AH_CUT = 0.05  -- 5% AH listing fee

----------------------------------------------------------------------
-- DE TABLE / ITEM-TYPE CLASSIFICATION DEFAULTS
----------------------------------------------------------------------

-- Backward-compat: the "default" table matches our prototype (100+ armor)
addon.DEFAULT_DE_TABLE = "100+_armor"

-- ── Item Type Classification ──
-- WoW itemType strings → armor or weapon
addon.WEAPON_TYPES = {
    -- GetItemInfo() returns these as itemType for weapons
    ["Weapon"] = true,
}
addon.ARMOR_TYPES = {
    ["Armor"] = true,
    ["Miscellaneous"] = true,  -- rings, necklaces, trinkets = armor table
}

----------------------------------------------------------------------
-- DEFAULT AH PRICES (copper)
----------------------------------------------------------------------

addon.DEFAULT_PRICES = {
    -- Vanilla iLvl 5-25
    sd   =    500,  --  0g  5s 0c  (Strange Dust)
    lme  =   1000,  --  0g 10s 0c  (Lesser Magic Essence)
    gme  =   3000,  --  0g 30s 0c  (Greater Magic Essence)
    sgs  =   5000,  --  0g 50s 0c  (Small Glimmering Shard)
    lgs  =  10000,  --  1g  0s 0c  (Large Glimmering Shard)
    -- Vanilla iLvl 26-35
    sod  =   1500,  --  0g 15s 0c  (Soul Dust)
    lae  =   2000,  --  0g 20s 0c  (Lesser Astral Essence)
    gae  =   5000,  --  0g 50s 0c  (Greater Astral Essence)
    sgws =   5000,  --  0g 50s 0c  (Small Glowing Shard)
    lgws =  10000,  --  1g  0s 0c  (Large Glowing Shard)
    -- Vanilla iLvl 36-45
    vd   =   2000,  --  0g 20s 0c  (Vision Dust)
    lmye =   3000,  --  0g 30s 0c  (Lesser Mystic Essence)
    gmye =   8000,  --  0g 80s 0c  (Greater Mystic Essence)
    srs  =   8000,  --  0g 80s 0c  (Small Radiant Shard)
    lrs  =  20000,  --  2g  0s 0c  (Large Radiant Shard)
    -- Vanilla iLvl 46-65
    dd   =   3000,  --  0g 30s 0c  (Dream Dust)
    lne  =   4000,  --  0g 40s 0c  (Lesser Nether Essence)
    gne  =  15000,  --  1g 50s 0c  (Greater Nether Essence)
    id   =   8000,  --  0g 80s 0c  (Illusion Dust)
    lee  =   3000,  --  0g 30s 0c  (Lesser Eternal Essence)
    gee  =  30000,  --  3g  0s 0c  (Greater Eternal Essence)
    sbs  =  15000,  --  1g 50s 0c  (Small Brilliant Shard)
    lbs  =  40000,  --  4g  0s 0c  (Large Brilliant Shard)
    -- TBC iLvl 66+
    ad   =  12000,  --  1g 20s 0c  (Arcane Dust)
    lpe  =   5000,  --  0g 50s 0c  (Lesser Planar Essence)
    gpe  =  60000,  --  6g  0s 0c  (Greater Planar Essence)
    sps  =  20000,  --  2g  0s 0c  (Small Prismatic Shard)
    lps  = 135000,  -- 13g 50s 0c  (Large Prismatic Shard)
    vc   = 200000,  -- 20g  0s 0c  (Void Crystal)
    nc   =  80000,  --  8g  0s 0c  (Nexus Crystal)
}

----------------------------------------------------------------------
-- COLOR PALETTES
----------------------------------------------------------------------

-- ── Quality Color Reference ──
addon.COLORS = {
    gold     = { r = 1.00, g = 0.82, b = 0.00 },  -- #ffd100
    green    = { r = 0.12, g = 1.00, b = 0.00 },  -- #1eff00  (uncommon / profit)
    red      = { r = 1.00, g = 0.25, b = 0.25 },  -- #ff4040  (loss)
    blue     = { r = 0.00, g = 0.44, b = 0.87 },  -- #0070dd  (rare)
    purple   = { r = 0.64, g = 0.21, b = 0.93 },  -- #a335ee  (epic)
    white    = { r = 1.00, g = 1.00, b = 1.00 },
    grey     = { r = 0.50, g = 0.50, b = 0.63 },
    header   = { r = 0.63, g = 0.50, b = 1.00 },  -- #a080ff  (panel headers)
}

-- Item quality color map (for item names in bag scanner)
addon.QUALITY_COLORS = {
    [2] = { r = 0.12, g = 1.00, b = 0.00 },  -- Green (Uncommon)
    [3] = { r = 0.00, g = 0.44, b = 0.87 },  -- Blue (Rare)
    [4] = { r = 0.64, g = 0.21, b = 0.93 },  -- Purple (Epic)
}

----------------------------------------------------------------------
-- BACKDROP DEFINITIONS
-- TBC Anniversary uses modern 10.x client — needs BackdropTemplate
----------------------------------------------------------------------

addon.BD_MAIN = {
    bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile     = true,
    tileSize = 32,
    edgeSize = 24,
    insets   = { left = 6, right = 6, top = 6, bottom = 6 },
}

addon.BD_PANEL = {
    bgFile   = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile     = true,
    tileSize = 16,
    edgeSize = 14,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
}

addon.BD_INPUT = {
    bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile     = true,
    tileSize = 16,
    edgeSize = 10,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
}

addon.BD_TAB = {
    bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile     = true,
    tileSize = 16,
    edgeSize = 10,
    insets   = { left = 2, right = 2, top = 2, bottom = 2 },
}
