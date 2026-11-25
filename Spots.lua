local _, ns = ...
-- Every farm is generated from public Classic-baseline data (SpotsExtra.lua, written by
-- tools/generate_spots.py and by NgcFarm Downloader): loot, Skinning, spawns and levels.
-- ns.Spots starts empty here; SpotsExtra.lua fills it.
ns.Spots = {}

-- The ten original hand-picked farms keep what a generator cannot know: the map point
-- chosen in game, the zone shown, the faction (false: none) and a note. Applied by SpotsExtra.lua on
-- top of the generated values (loot and spawns stay generated, so updates reach them).
ns.SpotOverrides = {
    [113] = {zone='Elwynn Forest', side='Alliance', x=44.1, y=69.4, note='Around Goldshire. Includes selected common drops; rare equipment is excluded.'}, -- Stonetusk Boar
    [3099] = {zone='Durotar', side='Horde', x=52, y=50, note='Around Tiragarde Keep. Avoid hostile camps.'}, -- Dire Mottled Boar
    [547] = {zone='Redridge Mountains', side='Alliance', x=9.9, y=49.5, note='Western Redridge Mountains. Also found in Westfall.'}, -- Great Goretusk
    [3256] = {zone='The Barrens', side='Horde', x=57, y=53, note='Raptor Grounds. Quest items and rare recipes are excluded.'}, -- Sunscale Scytheclaw
    [3824] = {zone='Ashenvale', side=false, x=54.5, y=72, note='Around Mystral Lake. Contested territory; watch for patrols.'}, -- Ghostpaw Howler
    [2408] = {zone='Alterac Mountains', side=false, x=72.5, y=68.6, note='Also found in Hillsbrad Foothills. Clam contents are not counted separately.'}, -- Snapjaw
    [767] = {zone='Swamp of Sorrows', side=false, x=37.5, y=37.6, note='Western marshes. Hostile patrols and extra enemies may slow down farming.'}, -- Swamp Jaguar
    [5425] = {zone='Tanaris', side=false, note='Desert hyenas outside Gadgetzan.'}, -- Starving Blisterpaw
    [2505] = {zone='The Hinterlands', side=false, x=84.9, y=45.4, note='Eastern coast. Clam contents and pearls are not included in the estimate.'}, -- Saltwater Snapjaw
    [7458] = {zone='Winterspring', side=false, x=52.4, y=32.4, note='Skinnable humanoid. Includes selected drops; coin and rare equipment are excluded.'}, -- Ice Thistle Yeti
}
