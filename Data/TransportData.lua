local _, addon = ...

-- Adapted from OneForAll's transport landmark data and Azeroth Tripview route
-- identifiers for WoW Forever. See the project's third-party license notices.
addon.TransportData = {
    -- Station coordinates are normalized map coordinates from WoW Forever.
    stations = {
        { mapID = 1437, x = 5.0, y = 63.4, route = "MH_TH" },
        { mapID = 1437, x = 4.5, y = 56.6, route = "MH_AU" },
        { mapID = 1424, x = 50.7, y = 70.5, route = "MH_AU" },
        { mapID = 1439, x = 32.3, y = 44.1, route = "MH_AU" },
        { mapID = 1439, x = 33.2, y = 40.1, route = "RT_AU" },
        { mapID = 1439, x = 30.5, y = 40.9, route = "SW_AU" },
        { mapID = 1453, x = 21.8, y = 56.8, route = "SW_AU" },
        { mapID = 1438, x = 54.9, y = 96.8, route = "RT_AU" },
        { mapID = 1445, x = 71.6, y = 56.4, route = "MH_TH" },
        { mapID = 1444, x = 31.0, y = 39.5, route = "FM_FC" },
        { mapID = 1444, x = 43.1, y = 42.8, route = "FM_FC" },
        { mapID = 1434, x = 25.9, y = 73.1, route = "RA_BB" },
        { mapID = 1413, x = 63.7, y = 38.6, route = "RA_BB" },
        { mapID = 1446, x = 68.6, y = 23.0, route = "RG_TA" },
        { mapID = 2548, x = 80.6, y = 54.6, route = "RG_TA" },
        { mapID = 1434, x = 31.4, y = 29.9, route = "OG_GG" },
        { mapID = 1420, x = 61.8, y = 59.2, route = "UC_GG" },
        { mapID = 1411, x = 50.8, y = 13.5, route = "OG_UC" },
    },

    routes = {
        MH_TH = { maps = { 1437, 1445 } },
        MH_AU = { maps = { 1424, 1437, 1439 } },
        RT_AU = { maps = { 1438, 1439 } },
        SW_AU = { maps = { 1439, 1453 } },
        FM_FC = { maps = { 1444 } },
        RA_BB = { maps = { 1413, 1434 } },
        RG_TA = { maps = { 1446, 2548 } },
        OG_UC = { maps = { 1411, 1420 } },
        OG_GG = { maps = { 1411, 1434 } },
        UC_GG = { maps = { 1420, 1434 } },
        TRAM_N = { maps = { 1453, 1455 } },
        TRAM_S = { maps = { 1453, 1455 } },
    },
}
