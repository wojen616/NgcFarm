"""Generate extra farming spots (SpotsExtra.lua) for every skinnable mob and every
cloth-dropping mob that is worth a farm, from public Classic-baseline data.
Development tool only.

  python tools/generate_spots.py --addons "D:/World of Warcraft/_forever_/Interface/AddOns"
  python tools/generate_spots.py --offline      (cache only)

Inputs: .route-cache/npcs.json + items.json (levels, skinning templates, which
items an NPC can drop), npc-data/<npc>.json (world spawns, downloaded and cached),
item-data/<item>.json (loot and Skinning chances, downloaded and cached) and the
installed QuestieDB/Questie addons (spawns per zone and zone names), read only.
A spot needs: Normal rank, level 1-60, Skinning loot or cloth drops (10%+ total
cloth chance), 12+ spawns, 80%+ of them in one zone and 15+ spawns inside one
300-yard cluster. Cloth spots are written with cloth=true (the addon's farm type). The 10 hand-picked
farms (generate_route_data.HAND_ANCHORS) are always included, without those thresholds; Spots.lua
only keeps their map point, zone, faction and note (ns.SpotOverrides, applied at load time).
Afterwards run tools/generate_route_data.py.
"""
import argparse
import base64
import json
import math
import re
import struct
import sys
from pathlib import Path

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS))
import generate_route_data as gen  # noqa: E402
import update_data as up  # noqa: E402

ROOT = TOOLS.parent
OUT_JSON = TOOLS / 'spots_generated.json'
OUT_LUA = ROOT / 'SpotsExtra.lua'
DEFAULT_ADDONS = Path('D:/World of Warcraft/_forever_/Interface/AddOns')
MIN_SPAWNS, MIN_SHARE, MIN_CLUSTER = 12, 0.8, 15
# Cloth for tailoring/AH: Linen, Wool, Silk, Mageweave, Runecloth, Felcloth.
CLOTH = (2589, 2592, 4306, 4338, 14047, 14256)
MIN_CLOTH = 0.10
TYPES = {'Beast', 'Humanoid', 'Dragonkin', 'Demon', 'Elemental', 'Undead', 'Giant', 'Unspecified'}
ALLIANCE = {'Elwynn Forest', 'Dun Morogh', 'Teldrassil', 'Darkshore', 'Westfall', 'Loch Modan', 'Redridge Mountains', 'Duskwood', 'Wetlands'}
HORDE = {'Durotar', 'Mulgore', 'Tirisfal Glades', 'Silverpine Forest', 'The Barrens'}


class Cbor:
    """Definite-length CBOR as baked into QuestieDB's toc metadata."""
    def __init__(self, raw):
        self.raw, self.pos = raw, 0

    def read(self, n):
        value = self.raw[self.pos:self.pos + n]
        if len(value) != n:
            raise ValueError('truncated CBOR')
        self.pos += n
        return value

    def decode(self, depth=0):
        if depth > 64:
            raise ValueError('CBOR too deep')
        first = self.read(1)[0]
        major, add = first >> 5, first & 31
        if major == 7:
            if add in (20, 21, 22, 23):
                return {20: False, 21: True, 22: None, 23: None}[add]
            fmt, size = {25: ('>e', 2), 26: ('>f', 4), 27: ('>d', 8)}[add]
            return struct.unpack(fmt, self.read(size))[0]
        n = add if add < 24 else int.from_bytes(self.read({24: 1, 25: 2, 26: 4, 27: 8}[add]), 'big')
        if major == 0:
            return n
        if major == 1:
            return -1 - n
        if major in (2, 3):
            return self.read(n).decode('utf-8', 'replace')
        if major == 4:
            return [self.decode(depth + 1) for _ in range(n)]
        if major == 5:
            return {self.decode(depth + 1): self.decode(depth + 1) for _ in range(n)}
        raise ValueError('unsupported CBOR')


def questie_spawns(addons, npc_ids):
    """npc -> {zoneId: [[x%, y%], ...]} from QuestieDB_Forever.toc."""
    wanted = {f'X-Npc-{n}-7' for n in npc_ids}
    meta = {}
    with open(Path(addons) / 'QuestieDB' / 'QuestieDB_Forever.toc', encoding='utf-8-sig') as f:
        for line in f:
            if line.startswith('## X-Npc-'):
                key, _, value = line[3:].rstrip('\n').partition(': ')
                base = key if key.count('-') == 3 else key.rsplit('-', 1)[0]   # X-Npc-<id>-7[-<part>]
                if base in wanted:
                    meta[key] = value
    out = {}
    for n in npc_ids:
        key = f'X-Npc-{n}-7'
        value = meta.get(key)
        if value is None:
            continue
        if value.startswith('~'):
            value = ''.join(meta.get(f'{key}-{i}', '') for i in range(1, int(value.strip('~')) + 1))
        try:
            data = Cbor(base64.b64decode(value)).decode()
        except Exception:                          # noqa: BLE001 - skip unreadable rows
            continue
        if isinstance(data, dict):
            out[n] = {int(z): [p for p in pts if isinstance(p, list) and len(p) >= 2 and p[0] >= 0]
                      for z, pts in data.items() if isinstance(pts, list)}
    return out


def zone_names(addons):
    text = (Path(addons) / 'Questie' / 'Localization' / 'lookups' / 'lookupZones.lua').read_text(encoding='utf-8')
    block = text[text.index('l10n.zoneLookup'):]
    names = {}
    for zid, name in re.findall(r'^\s*\[(\d+)\]\s*=\s*"([^"]+)"', block, re.M):
        names.setdefault(int(zid), name)
    return names


def densest(points, radius, key=lambda p: (p[0], p[1])):
    best, count = None, -1
    coords = [key(p) for p in points]
    for c in coords:
        n = sum(1 for d in coords if math.hypot(c[0] - d[0], c[1] - d[1]) <= radius)
        if n > count:
            best, count = c, n
    if best is None:
        return None, 0, (0, 0)
    near = [d for d in coords if math.hypot(best[0] - d[0], best[1] - d[1]) <= radius]
    return best, count, (sum(d[0] for d in near) / len(near), sum(d[1] for d in near) / len(near))


def candidates(npcs, items, exclude):
    skinners, cloth = set(), set()
    for r in items:
        skinners.update(r.get('skinningNpcIds') or ())
        if r['id'] in CLOTH:
            cloth.update(r.get('dropNpcIds') or ())
    out = []
    for r in npcs:
        if r['id'] in exclude or (r['id'] not in skinners and r['id'] not in cloth):
            continue
        skins = r['id'] in skinners and (r.get('lootTemplateIds') or {}).get('skinning', 0) > 0
        if not (skins or r['id'] in cloth) or r.get('rank') != 'Normal' or r.get('type') not in TYPES:
            continue
        if not (1 <= r['minLevel'] <= r['maxLevel'] <= 60) or (r.get('spawnCount') or 0) < MIN_SPAWNS:
            continue
        if not set((r.get('maps') or {}).keys()) <= {'Eastern Kingdoms', 'Kalimdor'}:
            continue
        out.append(r)
    return out


def lua_item(row, items, section):
    item_id, chance, qty = row
    rec = items[item_id]
    name = rec['name'].replace('\\', '\\\\').replace("'", "\\'")
    q = rec.get('qualityId', 1)
    return f"{{id={item_id}, name='{name}', quality={q}, chance={gen.number(chance)}, quantity={gen.number(qty)}}}"


def main(argv=None):
    parser = argparse.ArgumentParser(description='Generate SpotsExtra.lua from public data and Questie.')
    parser.add_argument('--addons', type=Path, default=DEFAULT_ADDONS, help='the game\'s Interface/AddOns folder (for QuestieDB/Questie)')
    parser.add_argument('--offline', action='store_true', help='use cached npc/item data only')
    args = parser.parse_args(argv)

    npcs = json.loads((gen.CACHE / 'npcs.json').read_text(encoding='utf-8'))['records']
    items_list = json.loads((gen.CACHE / 'items.json').read_text(encoding='utf-8'))['items']
    items = {r['id']: r for r in items_list}
    forced = set(gen.HAND_ANCHORS)
    cands = candidates(npcs, items_list, set())
    have = {r['id'] for r in cands}
    cands += [r for r in npcs if r['id'] in forced and r['id'] not in have]
    print(f'{len(cands)} skinnable or cloth candidates')
    zones = zone_names(args.addons)
    spawns_by_zone = questie_spawns(args.addons, [r['id'] for r in cands])

    picked = []
    for r in cands:
        z = spawns_by_zone.get(r['id']) or {}
        total = sum(len(v) for v in z.values())
        if not total:
            continue
        zone_id, pts = max(z.items(), key=lambda kv: len(kv[1]))
        if zone_id not in zones:
            continue
        if r['id'] not in forced and (len(pts) < MIN_SPAWNS or len(pts) / total < MIN_SHARE):
            continue
        picked.append((r, zone_id, pts))
    print(f'{len(picked)} have 80%+ of {MIN_SPAWNS}+ spawns in one named zone')

    spots, missing = [], 0
    for r, zone_id, pts in picked:
        try:
            data, _ = gen.fetch_npc(r['id'], args.offline)
        except Exception as error:                 # noqa: BLE001
            missing += 1
            if not args.offline:
                print(f'  ! NPC {r["id"]}: {error}')
            continue
        world = gen.spawns(data)
        _, cluster = gen.densest_center(world)
        if cluster < MIN_CLUSTER and r['id'] not in forced:
            continue
        _, _, (zx, zy) = densest(pts, 6.0)
        spots.append({'id': r['id'], 'name': r['name'], 'zone': zones[zone_id], 'min': r['minLevel'], 'max': r['maxLevel'],
                      'x': round(zx, 1), 'y': round(zy, 1), 'spawns': len(pts), 'cluster': cluster})
    print(f'{len(spots)} dense enough (15+ spawns within 300 yd){f", {missing} without spawn data" if missing else ""}')

    def fetch_item(item_id):
        target = up.ITEM_CACHE / f'{item_id}.json'
        if target.exists() or args.offline:
            return json.loads(target.read_text(encoding='utf-8')) if target.exists() else None
        raw = up.download(up.ITEM_URL.format(item_id))
        up.ITEM_CACHE.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
        return json.loads(raw)

    tables, _ = up.loot_tables({s['id'] for s in spots}, items, fetch_item)
    final = []
    for s in spots:
        t = tables[s['id']]
        cloth = sum(r[1] for r in t['loot'] if r[0] in CLOTH)
        if s['id'] in forced:
            if not t['loot'] and not t['skin']:
                continue
        elif not t['loot'] or (not t['skin'] and cloth < MIN_CLOTH):
            continue
        s['loot'], s['skin'], s['cloth'] = t['loot'], t['skin'], round(cloth, 4)
        final.append(s)
    final.sort(key=lambda s: (s['max'], s['min'], s['name']))
    print(f"{len(final)} spots: {sum(1 for s in final if s['skin'])} with Skinning, {sum(1 for s in final if s['cloth'] >= MIN_CLOTH)} with cloth")

    OUT_JSON.write_text(json.dumps({'generated': len(final), 'spots': final}, indent=1) + '\n', encoding='utf-8')
    lines = ['local _, ns = ...',
             '-- GENERATED by tools/generate_spots.py. Do not edit by hand.',
             '-- Extra farming spots from Classic-baseline data (wowforeverfriends.org loot and',
             '-- spawns, Questie zones). Appended after the hand-made spots in Spots.lua.',
             'local extra = {']
    for s in final:
        side = 'Alliance' if s['zone'] in ALLIANCE else 'Horde' if s['zone'] in HORDE else None
        loot = ', '.join(lua_item(r, items, 'loot') for r in s['loot'])
        skin = ', '.join(lua_item(r, items, 'skin') for r in s['skin'])
        zone = s['zone'].replace("'", "\\'")
        name = s['name'].replace("'", "\\'")
        lines.append(f"    {{id={s['id']}, name='{name}', zone='{zone}', min={s['min']}, max={s['max']}, x={s['x']}, y={s['y']},"
                     + (f" side='{side}'," if side else '') + f" spawnCount={s['spawns']}, generated=true,"
                     + (" cloth=true," if s['cloth'] >= MIN_CLOTH else ''))
        lines.append(f"        note='Generated from Classic-baseline data: {s['spawns']} spawns in {zone}, {s['cluster']} within 300 yards.',")
        lines.append(f'        loot={{{loot}}},')
        lines.append(f'        skin={{{skin}}}}},')
    lines += ['}',
              '-- Hand-picked farms: map point, zone, faction and note from Spots.lua (ns.SpotOverrides).',
              '-- A spot Spots.lua already defines (an addon older than 2.9.1) is not added twice.',
              'local overrides, have = ns.SpotOverrides or {}, {}',
              'for _, spot in ipairs(ns.Spots) do have[spot.id] = true end',
              'for _, spot in ipairs(extra) do',
              '    if not have[spot.id] then',
              '        local o = overrides[spot.id]',
              '        if o then for k, v in pairs(o) do spot[k] = v end; spot.handPicked = true end',
              '        ns.Spots[#ns.Spots + 1] = spot',
              '    end',
              'end', '']
    OUT_LUA.write_text('\n'.join(lines), encoding='utf-8', newline='\n')
    print(f'Wrote {OUT_LUA.name} and {OUT_JSON.name}. Next: python tools/generate_route_data.py')


if __name__ == '__main__':
    main()
