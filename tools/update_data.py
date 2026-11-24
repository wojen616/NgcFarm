"""Refresh NgcFarm's spawn data and loot tables, then rebuild RouteData.lua.

  python tools/update_data.py                 refresh spawns + loot tables, rebuild RouteData.lua
  python tools/update_data.py --dry-run       download and compare only; write nothing
  python tools/update_data.py --offline       rebuild from the local cache only (no network)
  python tools/update_data.py --only spawns   (or: loot) refresh one part
  python tools/update_data.py --add-npc 2927  also track another nearby NPC (repeatable)
  python tools/update_data.py --refresh       download cached item data again (default: reuse it)

Sources (public, Classic baseline - not verified Forever data):
  spawns: https://www.wowforeverfriends.org/assets/library/npc-data/<npc>.json
  loot:   https://www.wowforeverfriends.org/assets/library/item-data/<item>.json
          (sources.creature = corpse loot, sources.skinning = Skinning)
Which items an NPC can drop comes from .route-cache/items.json (dropNpcIds /
skinningNpcIds). Anchor loot stays hand-maintained in Spots.lua; this script
only reports differences for it. Development tool: the WoW client never runs it.
"""
import argparse
import datetime
import hashlib
import json
import re
import shutil
import sys
import time
import urllib.request
from pathlib import Path

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
sys.path.insert(0, str(TOOLS))
import generate_route_data as gen  # noqa: E402

CACHE = gen.CACHE
ITEM_CACHE = CACHE / 'item-data'
NPC_URL = 'https://www.wowforeverfriends.org/assets/library/npc-data/{}.json'
ITEM_URL = 'https://www.wowforeverfriends.org/assets/library/item-data/{}.json'
USER_AGENT = 'NgcFarm-data-update/1.0'
MIN_LOOT_CHANCE = 0.01          # corpse rows below 1% are left out (as before)
QUEST_CLASS = 12                # item class "Quest": quest items and quest starters


# ---------------------------------------------------------------- downloading
def download(url, attempts=3, pause=0.25):
    last = None
    for attempt in range(attempts):
        try:
            request = urllib.request.Request(url, headers={'User-Agent': USER_AGENT})
            with urllib.request.urlopen(request, timeout=30) as response:
                data = response.read()
            time.sleep(pause)                     # be gentle with the public site
            return data
        except Exception as error:                # noqa: BLE001 - reported below
            last = error
            time.sleep(1 + attempt)
    raise RuntimeError(f'{url}: {last}')


# ---------------------------------------------------------------- pure helpers
def parse_quantity(text):
    """'1–2' / '1-2' / '3' -> mean quantity."""
    numbers = [float(n) for n in re.findall(r'\d+(?:\.\d+)?', str(text or ''))]
    if not numbers:
        return 1.0
    return (min(numbers) + max(numbers)) / 2 if len(numbers) > 1 else numbers[0]


def npc_from_url(url):
    match = re.search(r'/npcs/(\d+)', str(url or ''))
    return int(match[1]) if match else None


def entry_chance(entry):
    value = entry.get('recordedChance')
    if not isinstance(value, (int, float)):
        match = re.search(r'-?\d+(?:\.\d+)?', str(entry.get('chance', '')))
        value = float(match[0]) if match else None
    return None if value is None else value / 100


def excluded(entry, item, section):
    """Why a loot row is left out, or None to keep it."""
    rules = str(entry.get('rules', '')).lower()
    chance = entry_chance(entry)
    if chance is None or chance <= 0:
        return 'quest-only or no chance'          # quest drops are stored with a negative chance
    if entry.get('conditionId') not in (None, 0):
        return 'conditional drop'
    if 'quest' in rules or 'pool' in rules or 'reference' in rules:
        return 'quest/shared pool'
    if item.get('classId') == QUEST_CLASS:
        return 'quest item'
    if item.get('category') in ('Armor', 'Weapon') and item.get('qualityId') != 0:
        return 'equipment'
    if section == 'loot' and chance < MIN_LOOT_CHANCE:
        return 'below 1%'
    return None


def candidate_items(npc_ids, items):
    """item id -> set of (npc, section) it may come from, from items.json."""
    wanted = set(npc_ids)
    found = {}
    for record in items:
        for key, section in (('dropNpcIds', 'loot'), ('skinningNpcIds', 'skin')):
            for npc in record.get(key) or ():
                if npc in wanted:
                    found.setdefault(record['id'], set()).add((npc, section))
    return found


def loot_tables(npc_ids, items_by_id, fetch_item):
    """npc -> {'loot': [[item, chance, qty]...], 'skin': [...]} plus skipped rows."""
    tables = {npc: {'loot': [], 'skin': []} for npc in npc_ids}
    groups = {}                                   # (npc, skin row index) -> its loot group
    skipped = []
    candidates = candidate_items(npc_ids, items_by_id.values())
    for item_id in sorted(candidates):
        data = fetch_item(item_id)
        if not data:
            continue
        sources = data.get('sources') or {}
        for section_key, section in (('creature', 'loot'), ('skinning', 'skin')):
            for entry in sources.get(section_key) or ():
                npc = npc_from_url(entry.get('url'))
                if npc not in tables:
                    continue
                why = excluded(entry, items_by_id.get(item_id, {}), section)
                if why:
                    skipped.append((npc, item_id, section, why))
                    continue
                rows = tables[npc][section]
                rows.append([item_id, round(entry_chance(entry), 6), parse_quantity(entry.get('quantity'))])
                if section == 'skin':
                    groups[id(rows[-1])] = (entry.get('lootId'), entry.get('groupId'), str(entry.get('rules', '')))
    for table in tables.values():
        # Rounding drift inside one exclusive group is scaled back to 100%; separate
        # groups (e.g. leather plus an independent Turtle Scale roll) are left alone.
        by_group = {}
        for row in table['skin']:
            key = groups.get(id(row))
            if key and 'exclusive' in key[2].lower():
                by_group.setdefault(key, []).append(row)
        for rows in by_group.values():
            total = sum(r[1] for r in rows)
            if 1 < total <= 1.02:
                for r in rows:
                    r[1] = round(r[1] / total, 6)
        for rows in table.values():
            rows.sort(key=lambda r: (-r[1], r[0]))
    return tables, skipped


def diff_tables(old, new, names=None, threshold=0.005):
    """Readable differences between two {npc: {loot, skin}} mappings."""
    names = names or {}
    lines = []
    for npc in sorted(set(old) | set(new)):
        label = f'{names.get(npc, npc)} ({npc})'
        if npc not in old:
            lines.append(f'+ {label}: new NPC')
            continue
        if npc not in new:
            lines.append(f'- {label}: no longer tracked')
            continue
        for section in ('loot', 'skin'):
            before = {r[0]: r for r in old[npc].get(section, [])}
            after = {r[0]: r for r in new[npc].get(section, [])}
            for item in sorted(set(before) | set(after)):
                if item not in before:
                    lines.append(f'  {label} {section}: + item {item} {after[item][1]:.2%}')
                elif item not in after:
                    lines.append(f'  {label} {section}: - item {item}')
                elif abs(before[item][1] - after[item][1]) >= threshold or before[item][2] != after[item][2]:
                    lines.append(f'  {label} {section}: item {item} {before[item][1]:.2%} x{before[item][2]:g}'
                                 f' -> {after[item][1]:.2%} x{after[item][2]:g}')
    return lines


def parse_spots(text):
    """Anchor tables from Spots.lua: {npc: {'loot': [[id, chance, qty]], 'skin': [...]}}."""
    tables = {}
    for block in re.finditer(r"\{id=(\d+),\s*name='[^']*'.*?skin=\{(.*?)\}\}", text, re.S):
        npc = int(block[1])
        body = block[0]
        loot_part = body[body.index('loot={'):body.index('skin={')]
        loot = [[int(i), float(c), float(q) if q else 1.0]
                for i, c, q in re.findall(r"item\((\d+),'(?:[^'\\]|\\.)*',\d,([\d.]+)(?:,([\d.]+))?\)", loot_part)]
        skin = [[int(i), float(c), float(q) if q else 1.0]
                for i, c, q in re.findall(r"leather\((\d+),([\d.]+)(?:,([\d.]+))?\)", block[2])]
        tables[npc] = {'loot': loot, 'skin': skin}
    return tables


# ---------------------------------------------------------------- steps
def refresh_spawns(npc_ids, fetch_npc, dry_run=False, log=print):
    """Re-download npc-data for each NPC; validate; report changes; write unless dry_run."""
    changed, failed = [], []
    for npc in sorted(npc_ids):
        target = CACHE / f'npc-{npc}.json'
        try:
            raw = fetch_npc(npc)
            data = json.loads(raw)
            if data.get('id') != npc or data.get('verificationStatus') != 'classic-baseline':
                raise ValueError('unexpected NPC id or provenance')
            locations = len(data.get('locations') or [])
        except Exception as error:                # noqa: BLE001
            failed.append(npc)
            log(f'  ! NPC {npc}: {error}')
            continue
        old = target.read_bytes() if target.exists() else None
        if old != raw:
            before = len(json.loads(old).get('locations') or []) if old else 0
            changed.append(npc)
            log(f'  ~ NPC {npc} {data.get("name")}: {before} -> {locations} spawns')
            if not dry_run:
                CACHE.mkdir(parents=True, exist_ok=True)
                target.write_bytes(raw)
    return changed, failed


def main(argv=None):
    parser = argparse.ArgumentParser(description='Refresh spawn data and loot tables, then rebuild RouteData.lua.')
    parser.add_argument('--dry-run', action='store_true', help='download and compare only; write nothing')
    parser.add_argument('--offline', action='store_true', help='use only cached files (no network)')
    parser.add_argument('--only', choices=('spawns', 'loot'), help='refresh just one part')
    parser.add_argument('--add-npc', type=int, action='append', default=[], help='also track this NPC id (repeatable)')
    parser.add_argument('--addons', type=Path, default=None, help="the game's Interface/AddOns folder (QuestieDB) for regenerating SpotsExtra.lua")
    parser.add_argument('--refresh', action='store_true', help='download item data again even if it is cached')
    args = parser.parse_args(argv)

    items = json.loads((CACHE / 'items.json').read_text(encoding='utf-8'))['items']
    items_by_id = {r['id']: r for r in items}
    npc_meta = {r['id']: r for r in json.loads((CACHE / 'npcs.json').read_text(encoding='utf-8'))['records']}
    loot_doc = json.loads(gen.LOOT.read_text(encoding='utf-8'))
    neighbours = sorted({int(k) for k in loot_doc['npcs']} | set(args.add_npc))
    anchors = list(gen.ANCHORS)
    names = {i: m.get('name') for i, m in npc_meta.items()}
    unknown = [n for n in args.add_npc if n not in npc_meta]
    if unknown:
        parser.error(f'unknown NPC id(s): {unknown}')

    def fetch_npc(npc):
        if args.offline:
            return (CACHE / f'npc-{npc}.json').read_bytes()
        return download(NPC_URL.format(npc))

    def fetch_item(item_id):
        target = ITEM_CACHE / f'{item_id}.json'
        if args.offline or (target.exists() and not args.refresh):
            return json.loads(target.read_text(encoding='utf-8')) if target.exists() else None
        raw = download(ITEM_URL.format(item_id))
        data = json.loads(raw)
        if data.get('id') != item_id:
            raise ValueError(f'item {item_id}: unexpected response')
        ITEM_CACHE.mkdir(parents=True, exist_ok=True)   # download cache only, also in a dry run
        target.write_bytes(raw)
        return data

    print(f'Tracking {len(anchors)} farming spots and {len(neighbours)} nearby NPCs.')
    # When the data was last compared with the source (shown in the addon window).
    stamps = {}
    stamp = lambda t: t.strftime('%Y-%m-%d %H:%MZ')   # UTC; the addon shows it in local time
    if args.only in (None, 'spawns'):
        print('Spawns:')
        changed, failed = refresh_spawns(set(anchors) | set(neighbours), fetch_npc, args.dry_run or args.offline)
        print(f'  {len(changed)} changed, {len(failed)} failed.' if changed or failed else '  no changes.')
        if not args.offline and not failed:
            stamps['spawnsChecked'] = stamp(datetime.datetime.now(datetime.timezone.utc))

    if args.only in (None, 'loot'):
        print('Loot tables:')
        tables, skipped = loot_tables(set(anchors) | set(neighbours), items_by_id, fetch_item)
        empty = [n for n in neighbours if not tables[n]['loot'] and not tables[n]['skin']]
        for npc in empty:
            print(f'  ! {names.get(npc, npc)} ({npc}): no loot found (offline cache missing?) - keeping the old table')
        new_neighbours = {n: tables[n] for n in neighbours if n not in empty}
        old_neighbours = {int(k): v for k, v in loot_doc['npcs'].items()}
        for n in empty:
            if n in old_neighbours:
                new_neighbours[n] = old_neighbours[n]
        lines = diff_tables(old_neighbours, new_neighbours, names)
        print('\n'.join(lines) if lines else '  nearby NPC tables: no changes.')
        spots = parse_spots((ROOT / 'Spots.lua').read_text(encoding='utf-8'))
        anchor_new = {n: tables[n] for n in anchors if n in spots and (tables[n]['loot'] or tables[n]['skin'])}
        anchor_lines = diff_tables({n: spots[n] for n in anchor_new if n in spots}, anchor_new, names)
        if anchor_lines:
            print('  Spots.lua (hand-maintained, not changed) differs from the source:')
            print('\n'.join('    ' + l for l in anchor_lines))
        print(f'  {len(skipped)} rows left out (quest items, conditional drops, pools, equipment, <1%).')
        # The loot data is as fresh as the oldest item file it was built from.
        used = [ITEM_CACHE / f'{i}.json' for i in candidate_items(set(anchors) | set(neighbours), items)]
        if not empty and used and all(p.exists() for p in used):
            stamps['lootChecked'] = stamp(datetime.datetime.fromtimestamp(min(p.stat().st_mtime for p in used), datetime.timezone.utc))
        if lines:
            loot_doc['npcs'] = {str(n): new_neighbours[n] for n in sorted(new_neighbours)}
            loot_doc['source'] = 'https://www.wowforeverfriends.org/assets/library/item-data/<item>.json (Classic baseline, Forever verification pending)'

    if stamps and not args.dry_run:
        loot_doc.update(stamps)
        loot_doc['checked'] = max(loot_doc.get('spawnsChecked', ''), loot_doc.get('lootChecked', ''))[:10] or loot_doc.get('checked')
    previous = gen.LOOT.read_text(encoding='utf-8')
    updated = json.dumps(loot_doc, indent=2) + '\n'
    if not args.dry_run and updated != previous:
        backup = gen.LOOT.with_suffix('.json.bak')
        shutil.copyfile(gen.LOOT, backup)
        gen.LOOT.write_text(updated, encoding='utf-8')
        print(f'Wrote {gen.LOOT.name}' + (f" (checked: spawns {loot_doc.get('spawnsChecked', '-')}, loot {loot_doc.get('lootChecked', '-')})")
              + f'; previous copy: {backup.name}')

    if args.only is None and not args.dry_run:
        print('SpotsExtra.lua (generated farms):')
        import generate_spots
        before = generate_spots.OUT_LUA.read_text(encoding='utf-8') if generate_spots.OUT_LUA.exists() else ''
        extra = ['--offline'] + (['--addons', str(args.addons)] if args.addons else [])
        try:
            generate_spots.main(extra)
        except (OSError, SystemExit) as err:
            print(f'  skipped ({err}); pass --addons with the game AddOns folder to regenerate it.')
        else:
            after = generate_spots.OUT_LUA.read_text(encoding='utf-8')
            print('  rebuilt.' if after != before else '  already up to date.')
            gen.ANCHORS = gen.HAND_ANCHORS + gen.generated_anchors()

    print('RouteData.lua:')
    text = gen.build(offline=True)
    current = gen.OUTPUT.read_text(encoding='utf-8') if gen.OUTPUT.exists() else ''
    if text == current:
        print('  already up to date.')
    elif args.dry_run:
        print('  would change (dry run: not written).')
    else:
        gen.OUTPUT.write_text(text, encoding='utf-8', newline='\n')
        print(f'  rebuilt ({hashlib.sha256(text.encode()).hexdigest()[:12]}). Copy it into the installed addon to use it in game.')


if __name__ == '__main__':
    main()
