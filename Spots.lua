local _, ns = ...
-- Baseline probabilities from Classic DB; NOT verified Forever drop rates.
-- Per-NPC sources: https://bindonforever.com/npc/<id> (loot, location)
-- https://www.wowforeverfriends.org/npcs/<id>/<slug>/ (skinning).
-- Entries are {itemID, name, quality, chance, meanQuantity}; independent
-- skinning groups may sum to >1 (e.g. Turtle Scales). No quest drops included.
local function item(id, name, quality, chance, quantity)
    return {id=id, name=name, quality=quality, chance=chance, quantity=quantity or 1}
end
local function leather(id, chance, quantity)
    local names = {[2934]='Ruined Leather Scraps',[2318]='Light Leather',[2319]='Medium Leather',
        [4234]='Heavy Leather',[4304]='Thick Leather',[8170]='Rugged Leather',
        [4232]='Medium Hide',[783]='Light Hide',[4235]='Heavy Hide',[8169]='Thick Hide',
        [8171]='Rugged Hide',[8167]='Turtle Scale'}
    return item(id,names[id],1,chance,quantity)
end
ns.Spots = {
    {id=113, name='Stonetusk Boar', zone='Elwynn Forest', spawnCount=51, min=5, max=6, side='Alliance', x=44.1,y=69.4,
        note='Around Goldshire. Includes selected common drops; rare equipment is excluded.',
        loot={item(769,'Chunk of Boar Meat',1,.758),item(3171,'Broken Boar Tusk',0,.273),item(771,'Chipped Boar Tusk',0,.181)},
        skin={leather(2934,.607038),leather(2318,.392962)}},
    {id=3099,name='Dire Mottled Boar',zone='Durotar', spawnCount=116,min=6,max=7,side='Horde',x=52,y=50,
        note='Around Tiragarde Keep. Avoid hostile camps.',
        loot={item(769,'Chunk of Boar Meat',1,.977),item(3171,'Broken Boar Tusk',0,.178),item(771,'Chipped Boar Tusk',0,.128),
            item(774,'Malachite',2,.013)},
        skin={leather(2934,.594717),leather(2318,.393146)}},
    {id=547,name='Great Goretusk',zone='Redridge Mountains', spawnCount=30,min=16,max=17,side='Alliance',x=9.9,y=49.5,
        note='Western Redridge Mountains. Also found in Westfall.',
        loot={item(769,'Chunk of Boar Meat',1,.772,1.5),item(723,'Goretusk Liver',1,.37),
            item(3172,'Boar Intestines',0,.368),item(2296,'Great Goretusk Snout',0,.364),
            item(2677,'Boar Ribs',1,.318),item(771,'Chipped Boar Tusk',0,.06),item(2295,'Large Boar Tusk',0,.044)},
        skin={leather(2318,.735049,1.5),leather(2319,.197513),leather(783,.048709),leather(4232,.018728)}},
    {id=3256,name='Sunscale Scytheclaw',zone='The Barrens', spawnCount=89,min=16,max=18,side='Horde',x=57,y=53,
        note='Raptor Grounds. Quest items and rare recipes are excluded.',
        loot={item(5124,'Small Raptor Tooth',0,.364),item(3180,'Flecked Raptor Scale',0,.107),item(5635,'Sharp Claw',1,.039)},
        skin={leather(2318,.732721,1.5),leather(2319,.20167),leather(783,.045751),leather(4232,.019788)}},
    {id=3824,name='Ghostpaw Howler',zone='Ashenvale', spawnCount=34,min=23,max=24,x=54.5,y=72,
        note='Around Mystral Lake. Contested territory; watch for patrols.',
        loot={item(1015,'Lean Wolf Flank',1,.592),item(3301,'Sharp Canine',0,.297),
            item(3402,'Soft Patch of Fur',0,.221),item(5635,'Sharp Claw',1,.066)},
        skin={leather(2319,.479562),leather(2318,.444585,1.5),leather(4232,.050147),leather(783,.025706)}},
    {id=2408,name='Snapjaw',zone='Alterac Mountains', spawnCount=67,min=29,max=31,x=72.5,y=68.6,
        note='Also found in Hillsbrad Foothills. Clam contents are not counted separately.',
        loot={item(5524,'Thick-shelled Clam',1,.531),item(3712,'Turtle Meat',1,.15,1.5),
            item(4556,'Speckled Shell Fragment',0,.264),item(4555,'Thick Scaly Tail',0,.262),
            item(6308,'Raw Bristle Whisker Catfish',1,.132,1.5)},
        skin={leather(2319,.733891),leather(4234,.199391),leather(4232,.047184),leather(4235,.01928)}},
    {id=767,name='Swamp Jaguar',zone='Swamp of Sorrows', spawnCount=46,min=36,max=37,x=37.5,y=37.6,
        note='Western marshes. Hostile patrols and extra enemies may slow down farming.',
        loot={item(1688,'Long Soft Tail',0,.639),item(1686,'Bristly Whisker',0,.178),
            item(5637,'Large Fang',1,.135),item(8146,'Wicked Claw',1,.032)},
        skin={leather(4234,.766857),leather(4304,.202673),leather(4235,.03047)}},
    {id=5425,name='Starving Blisterpaw',zone='Tanaris', spawnCount=61,min=41,max=42,x=0,y=0,
        note='Desert hyenas outside Gadgetzan. No verified farming coordinates available.',
        loot={item(12037,'Mystery Meat',1,.448),item(12203,'Red Wolf Meat',1,.447),
            item(12208,'Tender Wolf Meat',1,.35),item(4583,'Thick Furry Mane',0,.279),
            item(4584,'Large Trophy Paw',0,.119),item(8146,'Wicked Claw',1,.023)},
        skin={leather(4304,.503423),leather(4234,.425271),leather(8169,.041072),leather(4235,.030234)}},
    {id=2505,name='Saltwater Snapjaw',zone='The Hinterlands', spawnCount=63,min=49,max=50,x=84.9,y=45.4,
        note='Eastern coast. Clam contents and pearls are not included in the estimate.',
        loot={item(4556,'Speckled Shell Fragment',0,.615),item(4555,'Thick Scaly Tail',0,.613),
            item(3712,'Turtle Meat',1,.408),item(7973,'Big-mouth Clam',1,.40274),item(8167,'Turtle Scale',1,.1665),item(4603,'Raw Spotted Yellowtail',1,.104,1.5)},
        skin={leather(4304,.77),leather(8170,.20),leather(8169,.03),leather(8167,.5,1.5)}},
    {id=7458,name='Ice Thistle Yeti',zone='Winterspring', spawnCount=40,min=55,max=56,x=52.4,y=32.4,
        note='Skinnable humanoid. Includes selected drops; coin and rare equipment are excluded.',
        loot={item(8146,'Wicked Claw',1,.049),item(8952,'Roasted Quail',1,.046),
            item(8766,'Morning Glory Dew',1,.024),item(13446,'Major Healing Potion',1,.019),item(13443,'Superior Mana Potion',1,.0098)},
        skin={leather(8170,.5),leather(4304,.43),leather(8171,.04),leather(8169,.03)}},
}
