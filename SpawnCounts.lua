local _, ns = ...
-- Wowhead Forever "This NPC can be found in" location counts, by zone.
-- Snapshot: 2026-11-21. These are reported map locations, not simultaneous
-- alive mobs, respawn timers, route density, or a live population API.
ns.SpawnCounts = {
    [113] = {['Elwynn Forest']=44},
    [3099] = {['Durotar']=15, ['Orgrimmar']=36},
    [547] = {['Redridge Mountains']=196, ['Westfall']=16},
    [3256] = {['The Barrens']=11},
    [3824] = {['Ashenvale']=42},
    [2408] = {['Alterac Mountains']=89, ['Hillsbrad Foothills']=78,
        ['Western Plaguelands']=7, ['Silverpine Forest']=3},
    [767] = {['Swamp of Sorrows']=158},
    [5425] = {['Tanaris']=148},
    [2505] = {['The Hinterlands']=92},
    [7458] = {['Winterspring']=42},
}
ns.SpawnCountsChecked = '2026-11-21'
-- Every entry is traceable to https://www.wowhead.com/forever/npc=<id>/<slug>
