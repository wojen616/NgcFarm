"""tools/migrate_savedvariables.py on made-up SavedVariables files (never a real player's data): the farm
schema moves to loot by source once, the other saved variables stay as they were, the file is read only
as data, a second run changes nothing and a file that is not data is refused."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS))
import migrate_savedvariables as mig  # noqa: E402

SAMPLE = '''
NgcFarmDB = {
["fee"] = 0.05,
["customSchema"] = 6,
["customNextID"] = 3,
["history"] = {
{
["total"] = 1200,
["coins"] = 200,
}, -- [1]
},
["customFarms"] = {
{
["id"] = 1,
["name"] = "Two mobs, one removed",
["schema"] = 6,
["seconds"] = 1800,
["killCount"] = 40,
["coins"] = 5000,
["xp"] = 900,
["items"] = {
[2589] = 12.5,
[769] = 4,
},
["npcs"] = {
{
["id"] = 113,
["name"] = "Boar",
["count"] = 40,
}, -- [1]
},
["kills"] = {
},
["mobLoot"] = {
[113] = {
["items"] = {
[2589] = 3,
},
["coins"] = 100,
},
},
["removedMobs"] = {
{
["key"] = 525,
["name"] = "Wolf",
["killCount"] = 10,
["items"] = {
[2589] = 2.5,
},
}, -- [1]
},
}, -- [1]
{
["id"] = 2,
["name"] = "One mob",
["schema"] = 6,
["seconds"] = 600,
["killCount"] = 5,
["coins"] = 70,
["xp"] = 0,
["items"] = {
[769] = 2,
},
["npcs"] = {
{
["id"] = 113,
["name"] = "Boar",
["count"] = 5,
}, -- [1]
},
}, -- [2]
},
}
SkinningGoldDB = {
["enabled"] = true,
["text"] = "line\\nwith \\"quotes\\"",
}
'''


class MigrateSavedVariablesTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.src = Path(self.dir.name) / 'NgcFarm.lua'
        self.src.write_text(SAMPLE, encoding='utf-8')

    def tearDown(self):
        self.dir.cleanup()

    def read(self, path):
        lua = mig.runtime(1796360000)
        env, _ = mig.load(lua, path)
        return lua, env

    def test_migrates_once_and_keeps_the_rest(self):
        out = Path(self.dir.name) / 'out.lua'
        report = mig.migrate(self.src, out, None, 1796360000)
        self.assertTrue(report['changed'])
        self.assertEqual(report['globals'], ['NgcFarmDB', 'SkinningGoldDB'])
        self.assertFalse((Path(self.dir.name) / 'out.lua.tmp').exists())
        self.assertEqual(self.src.read_text(encoding='utf-8'), SAMPLE, 'the input is never written')
        lua, env = self.read(out)
        db = env['NgcFarmDB']
        self.assertEqual(db['customSchema'], 7)
        two, one = db['customFarms'][1], db['customFarms'][2]
        # The farm that lost a mob: only the boar's loot per corpse is counted, the rest is set aside.
        self.assertEqual(two['items'][2589], 3)
        self.assertIsNone(two['items'][769])
        self.assertEqual(two['coins'], 100)
        self.assertEqual(two['xp'], 0)
        self.assertAlmostEqual(two['uncertain']['items'][2589], 9.5)
        self.assertEqual(two['uncertain']['coins'], 4900)
        self.assertEqual(two['uncertain']['xp'], 900)
        self.assertIsNone(two['removedMobs'])
        self.assertEqual(two['formerMobs'][525], 'Wolf')
        self.assertEqual(two['killCount'], 40)
        self.assertEqual(two['seconds'], 1800)
        # The farm that never lost a mob keeps everything.
        self.assertEqual(one['items'][769], 2)
        self.assertEqual(one['coins'], 70)
        self.assertIsNone(one['uncertain'])
        # Everything else is unchanged.
        self.assertEqual(db['history'][1]['total'], 1200)
        self.assertEqual(db['fee'], 0.05)
        self.assertEqual(env['SkinningGoldDB']['text'], 'line\nwith "quotes"')
        self.assertTrue(env['SkinningGoldDB']['enabled'])

    def test_second_run_changes_nothing(self):
        out1, out2 = Path(self.dir.name) / 'a.lua', Path(self.dir.name) / 'b.lua'
        mig.migrate(self.src, out1, None, 1796360000)
        report = mig.migrate(out1, out2, None, 1796360000)
        self.assertFalse(report['changed'])
        self.assertEqual(out1.read_bytes(), out2.read_bytes())

    def test_the_file_is_only_data(self):
        bad = Path(self.dir.name) / 'bad.lua'
        bad.write_text('NgcFarmDB = {}\nos.exit(1)\n', encoding='utf-8')
        with self.assertRaises(Exception):
            mig.migrate(bad, None, None, 1796360000)
        bad.write_text('NgcFarmDB = {x = io.open("secret")}\n', encoding='utf-8')
        with self.assertRaises(Exception):
            mig.migrate(bad, None, None, 1796360000)

    def test_command_line_refuses_to_overwrite_the_input(self):
        r = subprocess.run([sys.executable, str(TOOLS / 'migrate_savedvariables.py'), '--in', str(self.src), '--out', str(self.src)],
                           capture_output=True, text=True)
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(self.src.read_text(encoding='utf-8'), SAMPLE)


if __name__ == '__main__':
    unittest.main()
