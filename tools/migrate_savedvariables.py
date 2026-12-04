"""Offline migration of NgcFarm's account SavedVariables (WTF/Account/<account>/SavedVariables/NgcFarm.lua)
to the farm schema of this version, with the addon's own Lua code (Core/Recorder.lua: R.Store -> R.Upgrade ->
R.MigrateLedger), so the file and an in-game load give the same result.

Safety:
  * the SavedVariables file is only read as data: it is compiled as a text chunk with an empty environment
    (no os, io, require, load or any other global) and only the tables it assigns are taken;
  * nothing is written in place: the result goes to a temporary file next to --out, is parsed again the same
    way and compared with the migrated data (and every part the migration does not touch with the input),
    and only then renamed over --out (atomic on the same disk);
  * idempotent: data already at the current schema come out unchanged (the addon checks the same marker).

Usage:
  python3 migrate_savedvariables.py --in NgcFarm.lua --out NgcFarm.migrated.lua [--report report.json]
  python3 migrate_savedvariables.py --in NgcFarm.lua --check      (dry run: report only, nothing written)
Needs lupa (pip install lupa). Never run on a file the game may still write: close WoW completely first.
"""
import argparse
import json
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parent.parent

STUBS = r'''
local F = {}
F.__index = function() return function() end end
function CreateFrame() return setmetatable({}, F) end
function time() return MIGRATE_TIME end
function GetTime() return 0 end
function date(fmt, t) return os_date(fmt, t) end
C_Timer = {After = function() end}
-- Only for the value estimate of the report (the price snapshot shipped with the addon); the
-- migration itself never reads prices.
function GetRealmName() return REPORT_REALM end
function UnitFactionGroup() return REPORT_FACTION end
function GetItemInfo(id) return 'Item ' .. tostring(id), nil, 1 end   -- (quality unknown offline: common)
'''

LOAD_DATA = r'''
return function(src)
    local env = {}
    local chunk, err = loadstring(src, '=SavedVariables')
    if not chunk then error('the file is not valid Lua: ' .. tostring(err)) end
    setfenv(chunk, env)
    chunk()
    local names = {}
    for k, v in pairs(env) do
        if type(k) ~= 'string' or type(v) ~= 'table' then error('unexpected value in the file: ' .. tostring(k)) end
        names[#names + 1] = k
    end
    return env, names
end
'''

SERIALIZE = r'''
local function key(k)
    if type(k) == 'string' then return string.format('[%q]', k) end
    if type(k) == 'number' then
        if k == math.floor(k) and k > -1e15 and k < 1e15 then return string.format('[%d]', k) end
        return string.format('[%.17g]', k)
    end
    if type(k) == 'boolean' then return '[' .. tostring(k) .. ']' end
    error('key of type ' .. type(k))
end
local function value(v, out, indent)
    local t = type(v)
    if t == 'string' then out[#out + 1] = string.format('%q', v)
    elseif t == 'number' then
        if v ~= v or v == math.huge or v == -math.huge then error('not a finite number') end
        if v == math.floor(v) and v > -1e15 and v < 1e15 then out[#out + 1] = string.format('%d', v)
        else out[#out + 1] = string.format('%.17g', v) end
    elseif t == 'boolean' then out[#out + 1] = tostring(v)
    elseif t == 'table' then
        out[#out + 1] = '{\n'
        local n = #v
        for i = 1, n do
            out[#out + 1] = indent .. '\t'
            value(v[i], out, indent .. '\t')
            out[#out + 1] = ', -- [' .. i .. ']\n'
        end
        local keys = {}
        for k in pairs(v) do
            if not (type(k) == 'number' and k >= 1 and k <= n and k == math.floor(k)) then keys[#keys + 1] = k end
        end
        table.sort(keys, function(a, b)
            if type(a) ~= type(b) then return type(a) < type(b) end
            if type(a) == 'boolean' then return tostring(a) < tostring(b) end
            return a < b
        end)
        for _, k in ipairs(keys) do
            out[#out + 1] = indent .. '\t' .. key(k) .. ' = '
            value(v[k], out, indent .. '\t')
            out[#out + 1] = ',\n'
        end
        out[#out + 1] = indent .. '}'
    else error('value of type ' .. t) end
end
return function(env, names)
    local out = {'\n'}
    for _, name in ipairs(names) do
        out[#out + 1] = name .. ' = '
        value(env[name], out, '')
        out[#out + 1] = '\n'
    end
    return table.concat(out)
end
'''

EQUAL = r'''
local function equal(a, b, path)
    if type(a) ~= type(b) then return false, path .. ': type ' .. type(a) .. ' ~= ' .. type(b) end
    if type(a) ~= 'table' then
        if a == b then return true, '' end
        if type(a) == 'number' and math.abs(a - b) <= 1e-9 * math.max(1, math.abs(a)) then return true, '' end
        return false, path .. ': ' .. tostring(a) .. ' ~= ' .. tostring(b)
    end
    for k, v in pairs(a) do
        local ok, why = equal(v, b[k], path .. '.' .. tostring(k))
        if not ok then return false, why end
    end
    for k in pairs(b) do if a[k] == nil then return false, path .. '.' .. tostring(k) .. ': extra' end end
    return true, ''
end
return equal
'''

SUMMARY = r'''
return function(db, prices)
    local R = ns.Recorder
    local out = {}
    local saved = NgcFarmDB
    NgcFarmDB = {priceSource = 'blackthornes'}       -- the report values use the shipped price snapshot
    for i, f in ipairs(type(db.customFarms) == 'table' and db.customFarms or {}) do
        local pieces = 0
        for _, n in pairs(type(f.items) == 'table' and f.items or {}) do pieces = pieces + n end
        local u = R.UncertainOf and R.UncertainOf(f) or nil
        local npcs = {}
        for _, n in ipairs(type(f.npcs) == 'table' and f.npcs or {}) do npcs[#npcs + 1] = tostring(n.name) .. ' ' .. tostring(n.count) end
        local row = prices and R.Evaluate(f, {fee = .05}) or nil
        out[i] = {id = f.id, name = f.name, schema = f.schema, kills = f.killCount, seconds = f.seconds, pieces = pieces,
            kinds = (function() local k = 0 for _ in pairs(f.items or {}) do k = k + 1 end return k end)(),
            coins = f.coins or 0, xp = f.xp or 0, npcs = table.concat(npcs, ', '),
            removed = (function() local k = 0 for _ in ipairs(type(f.removedMobs) == 'table' and f.removedMobs or {}) do k = k + 1 end return k end)(),
            removedNames = type(f.removedNPCs) == 'table' and #f.removedNPCs or 0,
            uncertainPieces = u and u.pieces or 0, uncertainCoins = u and u.coins or 0, uncertainXP = u and u.xp or 0,
            lootValue = row and row.lootValue or nil, total = row and row.total or nil, perHour = row and row.perHour or nil,
            grade = row and row.grade.name or nil, missing = row and row.missing or nil}
    end
    NgcFarmDB = saved
    return out
end
'''


def as_list(d):
    return [d[k] for k in sorted(d)] if isinstance(d, dict) else list(d or [])


def lua_table_to_py(v):
    if hasattr(v, 'items') and not isinstance(v, (str, bytes)):
        return {(k if isinstance(k, (int, float, bool)) else str(k)): lua_table_to_py(x) for k, x in v.items()}
    return v


def runtime(at):
    lua = LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    g = lua.globals()
    import time as _t
    g.MIGRATE_TIME = at
    g.REPORT_REALM, g.REPORT_FACTION = 'CAMWOW EU5 Realm 6 PvP', 'Horde'
    g.os_date = lambda fmt, t=None: _t.strftime(str(fmt), _t.localtime(t if t is not None else at))
    lua.execute(STUBS)
    lua.execute('ns = {}')
    for rel in ('Data/ImportedPrices.lua', 'Core/Prices.lua', 'Data/NpcNames.lua', 'Core/Recorder.lua', 'Core/Migrate.lua'):
        src = (ROOT / rel).read_text(encoding='utf-8')
        lua.execute("local src, name = ...; assert(loadstring(src, '@' .. name))('NgcFarm', ns)", src, rel)
    return lua


def load(lua, path):
    src = Path(path).read_text(encoding='utf-8')
    fn = lua.execute(LOAD_DATA)
    env, names = fn(src)
    return env, [names[i] for i in range(1, len(names) + 1)]


def migrate(path_in, path_out=None, report_path=None, at=None):
    import time as _t
    at = int(at or _t.time())
    lua = runtime(at)
    env, names = load(lua, path_in)
    if 'NgcFarmDB' not in names:
        raise SystemExit('NgcFarmDB is not in this file: not the account SavedVariables of NgcFarm')
    # Keep the order of the file (NgcFarmDB first, then SkinningGoldDB ...).
    order = []
    text = Path(path_in).read_text(encoding='utf-8')
    for name in sorted(names, key=lambda n: text.find('\n' + n + ' = ') if text.find('\n' + n + ' = ') >= 0 else 1e12):
        order.append(name)
    original_env, _ = load(lua, path_in)               # an untouched copy to compare with
    db = env['NgcFarmDB']
    summary = lua.execute(SUMMARY)
    before = as_list(lua_table_to_py(summary(db, True)))
    schema_before = db['customSchema']
    lua.globals().NgcFarmDB = db
    lua.execute('ns.Recorder.Store()')                 # the addon's own upgrade (R.Upgrade -> R.MigrateLedger)
    after = as_list(lua_table_to_py(summary(db, True)))
    equal = lua.execute(EQUAL)
    # Everything but the farm list and its schema marker is unchanged.
    for name in order:
        a, b = original_env[name], env[name]
        if name == 'NgcFarmDB':
            for k, v in a.items():
                if k in ('customFarms', 'customSchema'):
                    continue
                ok, why = equal(v, b[k], 'NgcFarmDB.' + str(k))
                if not ok:
                    raise SystemExit('migration changed a part it must not change: ' + str(why))
            for k in b.keys():
                if a[k] is None and k not in ('customFarms', 'customSchema'):
                    raise SystemExit('migration added an unexpected key: ' + str(k))
        else:
            ok, why = equal(a, b, name)
            if not ok:
                raise SystemExit('migration changed ' + name + ': ' + str(why))
    names_tbl = lua.table_from({i + 1: n for i, n in enumerate(order)})
    serialized = lua.execute(SERIALIZE)(env, names_tbl)
    # Parse the result again and compare it with the migrated data.
    check_env, _ = lua.execute(LOAD_DATA)(serialized)
    for name in order:
        ok, why = equal(env[name], check_env[name], name)
        if not ok:
            raise SystemExit('the written file does not read back the same: ' + str(why))
    # Invariants of every farm: items, coins and XP are the sums of their sources.
    check = lua.execute(r'''
    return function(db)
        for _, f in ipairs(db.customFarms or {}) do
            local copy = {}
            for k, v in pairs(f) do copy[k] = v end
            local items, coins, xp = f.items, f.coins, f.xp
            ns.Recorder.Recompute(copy)
            for id, n in pairs(copy.items) do if math.abs((items[id] or 0) - n) > 1e-9 then return false, f.name .. ': item ' .. id end end
            for id, n in pairs(items) do if math.abs((copy.items[id] or 0) - n) > 1e-9 then return false, f.name .. ': item ' .. id end end
            if math.abs(copy.coins - coins) > 1e-9 or math.abs(copy.xp - xp) > 1e-9 then return false, f.name .. ': coins / XP' end
            if f.removedMobs ~= nil or f.removedNPCs ~= nil then return false, f.name .. ': Restore data left' end
            if type(f.pool) ~= 'table' or f.schema ~= ns.Recorder.SCHEMA then return false, f.name .. ': not migrated' end
        end
        return true, ''
    end''')
    ok, why = check(db)
    if not ok:
        raise SystemExit('a migrated farm is inconsistent: ' + str(why))
    report = {'input': str(path_in), 'at': at, 'schemaBefore': schema_before, 'schemaAfter': db['customSchema'],
              'globals': order, 'before': before, 'after': after, 'changed': schema_before != db['customSchema']}
    if path_out:
        out = Path(path_out)
        tmp = out.with_name(out.name + '.tmp')
        tmp.write_text(serialized, encoding='utf-8', newline='\r\n' if b'\r\n' in Path(path_in).read_bytes()[:4096] else '\n')
        reread_env, _ = load(lua, tmp)
        for name in order:
            ok, why = equal(env[name], reread_env[name], name)
            if not ok:
                tmp.unlink()
                raise SystemExit('the temporary file does not read back the same: ' + str(why))
        os.replace(tmp, out)
        report['output'] = str(out)
    if report_path:
        Path(report_path).write_text(json.dumps(report, indent=1, ensure_ascii=False, default=str), encoding='utf-8')
    return report


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--in', dest='src', required=True)
    ap.add_argument('--out')
    ap.add_argument('--report')
    ap.add_argument('--check', action='store_true', help='report only, write nothing')
    ap.add_argument('--time', type=int, help='timestamp used for the migration marks (default: now)')
    a = ap.parse_args()
    if not a.check and not a.out:
        ap.error('--out is required unless --check')
    if a.out and Path(a.out).resolve() == Path(a.src).resolve():
        ap.error('--out must be another file (the input is never overwritten here)')
    r = migrate(a.src, None if a.check else a.out, a.report, a.time)
    print(json.dumps({k: r[k] for k in ('schemaBefore', 'schemaAfter', 'changed', 'globals')}, ensure_ascii=False))
    for b, c in zip(r['before'], r['after']):
        print('%-28s kills %s->%s  items %.2f->%.2f  coins %s->%s  xp %s->%s  set aside: %.2f items, %s coins, %s XP' % (
            str(c['name'])[:28], b['kills'], c['kills'], b['pieces'], c['pieces'], b['coins'], c['coins'], b['xp'], c['xp'],
            c['uncertainPieces'], c['uncertainCoins'], c['uncertainXP']))


if __name__ == '__main__':
    main()
