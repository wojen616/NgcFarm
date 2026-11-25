"""Build RouteData.lua: a bounded Classic-baseline route snapshot.

Inputs (development only; the WoW client never runs this):
  .route-cache/npcs.json      NPC levels, names and skinning templates
  .route-cache/items.json     item names and qualities
  .route-cache/npc-<id>.json  spawn positions and respawn timers
  route_loot.json             curated loot tables for non-anchor NPCs
Farm loot is in SpotsExtra.lua (all farms, generated) and is not duplicated here.

Missing npc-<id>.json files are fetched from the public WoW Forever Friends
endpoint unless --offline is given. Output is deterministic for the same input.
"""
import argparse
import hashlib
import json
import math
import urllib.request
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
CACHE = TOOLS / '.route-cache'
LOOT = TOOLS / 'route_loot.json'
OUTPUT = ROOT / 'Data' / 'RouteData.lua'
ENDPOINT = 'https://www.wowforeverfriends.org/assets/library/npc-data/{}.json'
HAND_ANCHORS = (113, 3099, 547, 3256, 3824, 2408, 767, 5425, 2505, 7458)
GENERATED = TOOLS / 'spots_generated.json'


def generated_anchors():
    if not GENERATED.exists():
        return ()
    return tuple(s['id'] for s in json.loads(GENERATED.read_text(encoding='utf-8'))['spots'])


ANCHORS = tuple(dict.fromkeys(HAND_ANCHORS + generated_anchors()))   # the hand-picked ones are generated too
CORE_RADIUS = 300.0
CANDIDATE_RADIUS = 800.0


def fetch_npc(npc_id, offline=False):
    target = CACHE / f'npc-{npc_id}.json'
    if target.exists():
        raw = target.read_bytes()
    elif offline:
        raise FileNotFoundError(f'{target} is missing (run without --offline to fetch it)')
    else:
        CACHE.mkdir(parents=True, exist_ok=True)
        request = urllib.request.Request(ENDPOINT.format(npc_id), headers={'User-Agent': 'NgcFarm-data-import/1.0'})
        with urllib.request.urlopen(request, timeout=30) as response:
            raw = response.read()
        if json.loads(raw).get('id') != npc_id:
            raise ValueError(f'Incorrect NPC response: {npc_id}')
        target.write_bytes(raw)
    data = json.loads(raw)
    if data.get('id') != npc_id or data.get('verificationStatus') != 'classic-baseline':
        raise ValueError(f'Unexpected NPC identity or provenance: {npc_id}')
    return data, raw


def spawns(data):
    result = []
    for row in data.get('locations') or []:
        x, y = row.get('position_x'), row.get('position_y')
        low, high = row.get('spawntimesecsmin'), row.get('spawntimesecsmax')
        values = (x, y, low, high)
        if not all(isinstance(v, (int, float)) and math.isfinite(v) for v in values):
            continue
        if low <= 0 or high < low or high > 86400:
            continue
        result.append({'map': row.get('map'), 'x': float(x), 'y': float(y), 'respawn': round((low + high) / 2)})
    return result


def densest_center(points):
    """Spawn with the most same-map neighbours inside the core radius (first wins ties)."""
    best, best_count = None, -1
    for p in points:
        count = sum(1 for q in points if q['map'] == p['map'] and math.hypot(p['x'] - q['x'], p['y'] - q['y']) <= CORE_RADIUS)
        if count > best_count:
            best, best_count = p, count
    return best, best_count


def lua_string(text):
    out = []
    for ch in str(text):
        if ch in '\\\'':
            out.append('\\' + ch)
        elif ch == '\n':
            out.append('\\n')
        elif ord(ch) < 32:
            out.append('\\%03d' % ord(ch))
        else:
            out.append(ch)
    return "'" + ''.join(out) + "'"


def number(value):
    text = ('%.6f' % value).rstrip('0').rstrip('.')
    return text if text not in ('', '-0') else '0'


def item_rows(rows, items, section, npc_id):
    result, total = [], 0.0
    for entry in rows:
        if len(entry) != 3:
            raise ValueError(f'NPC {npc_id} {section}: malformed entry {entry}')
        item_id, chance, quantity = entry
        record = items.get(item_id)
        if record is None:
            raise ValueError(f'NPC {npc_id}: unknown item {item_id}')
        if not (0 < chance <= 1) or not (1 <= quantity <= 20):
            raise ValueError(f'NPC {npc_id}: invalid chance/quantity for item {item_id}')
        quality = record.get('qualityId')
        if record.get('category') in ('Armor', 'Weapon') and quality != 0:
            continue  # rare equipment is excluded, as for anchor spots
        total += chance
        result.append((item_id, record['name'], quality, chance, quantity))
    if section == 'skin' and total > 1.0001:
        raise ValueError(f'NPC {npc_id}: exclusive skinning group sums to {total:.4f}')
    return result


def build(offline=False):
    npc_meta = {r['id']: r for r in json.loads((CACHE / 'npcs.json').read_text(encoding='utf-8'))['records']}
    items = {r['id']: r for r in json.loads((CACHE / 'items.json').read_text(encoding='utf-8'))['items']}
    loot_raw = LOOT.read_bytes()
    loot = json.loads(loot_raw)
    neighbours = sorted(int(k) for k in loot['npcs'])
    digest = hashlib.sha256(loot_raw)
    positions = {}
    for npc_id in sorted(set(ANCHORS) | set(neighbours)):
        data, raw = fetch_npc(npc_id, offline)
        digest.update(raw)
        positions[npc_id] = spawns(data)

    routes, used = [], set()
    for anchor in ANCHORS:
        center, core = densest_center(positions[anchor])
        if center is None:
            raise ValueError(f'Anchor {anchor} has no usable spawns')
        cx, cy = round(center['x']), round(center['y'])
        # Count the core from the rounded centre that is written out (the addon measures from it).
        core = sum(1 for p in positions[anchor] if p['map'] == center['map']
                   and math.hypot(round(p['x']) - cx, round(p['y']) - cy) <= CORE_RADIUS)
        routes.append({'anchor': anchor, 'map': center['map'], 'x': cx, 'y': cy, 'core': core})
    # Every spawn is stored once; the addon picks the ones near a route centre at run time.
    kept = {}
    for npc_id in sorted(set(ANCHORS) | set(neighbours)):
        for p in positions[npc_id]:
            near = any(r['map'] == p['map'] and math.hypot(p['x'] - r['x'], p['y'] - r['y']) <= CANDIDATE_RADIUS for r in routes)
            if near:
                kept.setdefault(npc_id, []).append(p)
                if npc_id in neighbours and npc_id not in ANCHORS:
                    used.add(npc_id)

    lines = [
        'local _, ns = ...',
        '-- GENERATED by tools/generate_route_data.py. Do not edit by hand.',
        '-- Classic-baseline spawn coordinates and respawn timers (CMaNGOS Classic-DB via',
        '-- wowforeverfriends.org), not Forever measurements. spawns[npc] = {x, y, respawn,',
        '-- map, x, y, respawn, map, ...} in world yards; routes hold only their centre',
        '-- (densest 300 yd cluster of the spot NPC); Routes.lua picks nodes within',
        '-- candidateRadius of it.',
        'ns.RouteData = {',
        f"    checked={lua_string(loot['checked'])}, inputSha256={lua_string(digest.hexdigest())},",
        f"    spawnsChecked={lua_string(loot.get('spawnsChecked', ''))}, lootChecked={lua_string(loot.get('lootChecked', ''))},",
        f'    coreRadius={number(CORE_RADIUS)}, candidateRadius={number(CANDIDATE_RADIUS)},',
        f"    source={lua_string('Spawns: wowforeverfriends.org/assets/library/npc-data/<id>.json. Neighbour loot: ' + loot['source'])},",
        '    npcs={',
    ]
    for npc_id in sorted(used):
        meta, entry = npc_meta[npc_id], loot['npcs'][str(npc_id)]
        skin = item_rows(entry['skin'], items, 'skin', npc_id)
        skinnable = bool(skin) and (meta.get('lootTemplateIds') or {}).get('skinning', 0) > 0
        lines.append(f"        [{npc_id}]={{name={lua_string(meta['name'])}, min={meta['minLevel']}, max={meta['maxLevel']}, skinnable={'true' if skinnable else 'false'},")
        for section, rows in (('loot', item_rows(entry['loot'], items, 'loot', npc_id)), ('skin', skin if skinnable else [])):
            body = ', '.join('{id=%d, name=%s, quality=%s, chance=%s, quantity=%s}' % (
                i, lua_string(name), 'nil' if q is None else q, number(c), number(qty)) for i, name, q, c, qty in rows)
            lines.append(f'            {section}={{{body}}},')
        lines.append('        },')
    lines.append('    },')
    lines.append('    spawns={')
    for npc_id in sorted(kept):
        pts = sorted(kept[npc_id], key=lambda p: (p['map'], p['x'], p['y']))
        flat = ','.join(f"{round(p['x'])},{round(p['y'])},{p['respawn']},{p['map']}" for p in pts)
        lines.append(f"        [{npc_id}]={{{flat}}},")
    lines.append('    },')
    lines.append('    routes={')
    for r in routes:
        lines.append(f"        [{r['anchor']}]={{map={r['map']}, x={r['x']}, y={r['y']}, coreCount={r['core']}}},")
    lines.append('    },')
    lines.append('}')
    return '\n'.join(lines) + '\n'


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--offline', action='store_true', help='fail instead of downloading missing NPC files')
    parser.add_argument('--check', action='store_true', help='exit 1 if RouteData.lua is out of date')
    args = parser.parse_args()
    text = build(args.offline)
    if args.check:
        current = OUTPUT.read_text(encoding='utf-8') if OUTPUT.exists() else ''
        if current != text:
            raise SystemExit('RouteData.lua is out of date; run tools/generate_route_data.py')
        print('RouteData.lua is up to date')
        return
    OUTPUT.write_text(text, encoding='utf-8', newline='\n')
    print(f'Wrote {OUTPUT} ({len(text)} bytes)')


if __name__ == '__main__':
    main()
