"""Runs tools/test_session_stats.lua in Lua 5.1 through lupa, like the rest of the suite."""
import sys
import unittest
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent / '.deps'))
from lupa.lua51 import LuaRuntime

TOOLS = Path(__file__).resolve().parent


class SessionStatsTest(unittest.TestCase):
    def test_session_stats_suite(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.globals().ROOT = str(TOOLS.parent).replace('\\', '/')
        lua.globals().NO_EXIT = True
        lua.execute((TOOLS / 'test_session_stats.lua').read_text(encoding='utf-8'))
        self.assertEqual(lua.globals().TEST_FAILURES, 0)


if __name__ == '__main__':
    unittest.main()
