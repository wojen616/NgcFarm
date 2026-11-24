"""Offline tests for tools/update_data.py (no network: fixtures stand in for the site)."""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import update_data as up  # noqa: E402


def entry(npc, chance, quantity='1–1', rules='Direct entry', condition=0, recorded=True):
    e = {'name': f'NPC {npc}', 'url': f'/npcs/{npc}/', 'chance': f'{chance}%', 'quantity': quantity,
         'rules': rules, 'conditionId': condition}
    if recorded:
        e['recordedChance'] = chance
    return e


ITEMS = {
    769: {'id': 769, 'classId': 7, 'category': 'Trade goods', 'qualityId': 1, 'dropNpcIds': [113, 999]},
    2318: {'id': 2318, 'classId': 7, 'category': 'Trade goods', 'qualityId': 1, 'skinningNpcIds': [113]},
    2934: {'id': 2934, 'classId': 7, 'category': 'Trade goods', 'qualityId': 1, 'skinningNpcIds': [113]},
    8623: {'id': 8623, 'classId': 12, 'category': 'Quest', 'qualityId': 1, 'dropNpcIds': [113]},
    1214: {'id': 1214, 'classId': 2, 'category': 'Weapon', 'qualityId': 2, 'dropNpcIds': [113]},
    11411: {'id': 11411, 'classId': 2, 'category': 'Weapon', 'qualityId': 0, 'dropNpcIds': [113]},
    3171: {'id': 3171, 'classId': 15, 'category': 'Junk', 'qualityId': 0, 'dropNpcIds': [113]},
    12432: {'id': 12432, 'classId': 0, 'category': 'Misc', 'qualityId': 1, 'dropNpcIds': [113]},
    6169: {'id': 6169, 'classId': 0, 'category': 'Misc', 'qualityId': 1, 'dropNpcIds': [113]},
}
ITEM_DATA = {
    769: {'id': 769, 'sources': {'creature': [entry(113, 75.7867), entry(999, 50)]}},
    2318: {'id': 2318, 'sources': {'skinning': [entry(113, 39.2962, rules='Exclusive group 1')]}},
    2934: {'id': 2934, 'sources': {'skinning': [entry(113, 60.7038, rules='Exclusive group 1')]}},
    8623: {'id': 8623, 'sources': {'creature': [entry(113, 1)]}},
    1214: {'id': 1214, 'sources': {'creature': [entry(113, 1.2)]}},
    11411: {'id': 11411, 'sources': {'creature': [entry(113, 15, quantity='1–3')]}},
    3171: {'id': 3171, 'sources': {'creature': [entry(113, 0.5)]}},
    12432: {'id': 12432, 'sources': {'creature': [entry(113, 20, condition=207)]}},
    6169: {'id': 6169, 'sources': {'creature': [entry(113, -25, recorded=True)]}},
}


class UpdateDataTest(unittest.TestCase):
    def test_quantity_and_npc_urls(self):
        self.assertEqual(up.parse_quantity('1–2'), 1.5)
        self.assertEqual(up.parse_quantity('1-3'), 2)
        self.assertEqual(up.parse_quantity('4'), 4)
        self.assertEqual(up.parse_quantity(None), 1)
        self.assertEqual(up.npc_from_url('/npcs/113/'), 113)
        self.assertIsNone(up.npc_from_url('/objects/5/'))
        self.assertAlmostEqual(up.entry_chance({'chance': '39.2962%'}), .392962)

    def test_loot_tables_apply_the_same_filters_as_the_hand_made_ones(self):
        fetched = []
        tables, skipped = up.loot_tables({113}, ITEMS, lambda i: fetched.append(i) or ITEM_DATA.get(i))
        self.assertEqual(sorted(fetched), sorted(ITEMS))       # only items that list NPC 113
        loot = {r[0]: r for r in tables[113]['loot']}
        skin = {r[0]: r for r in tables[113]['skin']}
        self.assertEqual(loot[769], [769, 0.757867, 1.0])
        self.assertEqual(loot[11411][2], 2.0)                    # gray equipment stays, mean of 1-3
        for gone in (8623, 1214, 3171, 12432, 6169):             # quest, green weapon, <1%, conditional, quest-only
            self.assertNotIn(gone, loot)
        self.assertEqual(set(skin), {2318, 2934})
        self.assertLessEqual(sum(r[1] for r in tables[113]['skin']), 1.0001)
        reasons = {item: why for _, item, _, why in skipped}
        self.assertEqual(reasons[8623], 'quest item')
        self.assertEqual(reasons[1214], 'equipment')
        self.assertEqual(reasons[3171], 'below 1%')
        self.assertEqual(reasons[12432], 'conditional drop')
        self.assertEqual(reasons[6169], 'quest-only or no chance')
        self.assertEqual([r[0] for r in tables[113]['loot']], [769, 11411])   # sorted by chance

    def test_separate_skinning_groups_are_not_merged(self):
        items = {4304: {'id': 4304, 'classId': 7, 'category': 'Trade goods', 'qualityId': 1, 'skinningNpcIds': [2505]},
                 8170: {'id': 8170, 'classId': 7, 'category': 'Trade goods', 'qualityId': 1, 'skinningNpcIds': [2505]},
                 8167: {'id': 8167, 'classId': 7, 'category': 'Trade goods', 'qualityId': 1, 'skinningNpcIds': [2505]}}
        def e(chance, group, quantity='1–1'):
            x = entry(2505, chance, quantity=quantity, rules=f'Exclusive group {group}'); x['groupId'] = group; x['lootId'] = 2505
            return x
        data = {4304: {'id': 4304, 'sources': {'skinning': [e(77.1, 1)]}},
                8170: {'id': 8170, 'sources': {'skinning': [e(23.0, 1)]}},
                8167: {'id': 8167, 'sources': {'skinning': [e(50, 2, '1–2')]}}}
        tables, _ = up.loot_tables({2505}, items, data.get)
        skin = {r[0]: r for r in tables[2505]['skin']}
        self.assertEqual(skin[8167], [8167, 0.5, 1.5])                  # independent roll untouched
        self.assertAlmostEqual(skin[4304][1] + skin[8170][1], 1.0, places=5)
        self.assertAlmostEqual(skin[4304][1], .771 / 1.001, places=5)

    def test_diff_reports_added_removed_and_changed_rows(self):
        old = {113: {'loot': [[769, .75, 1]], 'skin': [[2318, .39, 1]]}, 30: {'loot': [], 'skin': []}}
        new = {113: {'loot': [[769, .80, 1], [3171, .2, 1]], 'skin': []}, 525: {'loot': [], 'skin': []}}
        text = '\n'.join(up.diff_tables(old, new, {113: 'Stonetusk Boar'}))
        self.assertIn('Stonetusk Boar (113) loot: item 769 75.00% x1 -> 80.00% x1', text)
        self.assertIn('loot: + item 3171', text)
        self.assertIn('skin: - item 2318', text)
        self.assertIn('- 30 (30): no longer tracked', text)
        self.assertIn('+ 525 (525): new NPC', text)
        self.assertEqual(up.diff_tables(old, old), [])

    def test_spots_lua_tables_are_read_for_comparison(self):
        spots = up.parse_spots((up.ROOT / 'Spots.lua').read_text(encoding='utf-8'))
        self.assertEqual(set(spots), set(up.gen.HAND_ANCHORS))
        self.assertIn([2318, 0.392962, 1.0], spots[113]['skin'])
        self.assertIn([769, 0.758, 1.0], spots[113]['loot'])
        self.assertIn([2318, 0.735049, 1.5], spots[547]['skin'])
        self.assertTrue(all(spots[n]['loot'] and spots[n]['skin'] for n in spots))

    def test_spawn_refresh_writes_only_changes_and_validates(self):
        with tempfile.TemporaryDirectory() as tmp:
            saved = up.CACHE
            up.CACHE = Path(tmp)
            try:
                (up.CACHE / 'npc-113.json').write_bytes(json.dumps({'id': 113, 'verificationStatus': 'classic-baseline',
                                                                    'locations': [1]}).encode())
                fresh = {113: {'id': 113, 'name': 'Boar', 'verificationStatus': 'classic-baseline', 'locations': [1, 2]},
                         30: {'id': 31, 'verificationStatus': 'classic-baseline'},          # wrong id
                         525: {'id': 525, 'verificationStatus': 'verified'}}               # wrong provenance
                log = []
                changed, failed = up.refresh_spawns({113, 30, 525}, lambda n: json.dumps(fresh[n]).encode(), True, log.append)
                self.assertEqual(changed, [113])
                self.assertEqual(sorted(failed), [30, 525])
                self.assertEqual(len(json.loads((up.CACHE / 'npc-113.json').read_text())['locations']), 1, 'dry run wrote')
                up.refresh_spawns({113}, lambda n: json.dumps(fresh[n]).encode(), False, log.append)
                self.assertEqual(len(json.loads((up.CACHE / 'npc-113.json').read_text())['locations']), 2)
                self.assertTrue(any('1 -> 2 spawns' in line for line in log))
            finally:
                up.CACHE = saved

    def test_offline_run_changes_nothing(self):
        before = {p: p.read_bytes() for p in (up.gen.LOOT, up.gen.OUTPUT)}
        up.main(['--offline'])
        self.assertEqual(before, {p: p.read_bytes() for p in before})


if __name__ == '__main__':
    unittest.main()
