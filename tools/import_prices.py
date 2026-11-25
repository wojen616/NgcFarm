"""Read WoW's data-only SavedVariables syntax; never execute the input as Lua."""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path

TOKEN = re.compile(r'\s+|--[^\n]*|"(?:[^"\\]|\\[\s\S])*"|\'(?:[^\'\\]|\\[\s\S])*\'|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|[A-Za-z_][A-Za-z_0-9]*|[{}\[\]=,;]')

def string_value(raw):
    text = raw[1:-1]
    escapes = {'a': '\a', 'b': '\b', 'f': '\f', 'n': '\n', 'r': '\r', 't': '\t', 'v': '\v'}
    return re.sub(r'\\(\d{1,3}|[\s\S])', lambda m: chr(int(m[1])) if m[1].isdigit() else escapes.get(m[1], m[1]), text)

def parse_saved(text):
    pos, token = 0, None
    def advance():
        nonlocal pos, token
        while pos < len(text):
            match = TOKEN.match(text, pos)
            if not match:
                raise ValueError(f'Unsupported Lua syntax at offset {pos}')
            pos = match.end()
            token = match[0]
            if token.isspace() or token.startswith('--'):
                continue
            return
        token = None
    def expect(wanted):
        if token != wanted:
            raise ValueError(f'Expected {wanted}, got {token!r} at {pos}')
        advance()
    def value(depth=0):
        if depth > 100:
            raise ValueError('Table nesting limit exceeded')
        current = token
        if current == '{':
            advance()
            result, index = {}, 1
            while token != '}':
                if token == '[':
                    advance()
                    key = value(depth + 1)
                    if not isinstance(key, (str, int, float)) or isinstance(key, bool):
                        raise ValueError('Unsupported table key')
                    expect(']')
                    expect('=')
                    result[key] = value(depth + 1)
                else:
                    result[index] = value(depth + 1)
                    index += 1
                if token in (',', ';'):
                    advance()
                elif token != '}':
                    raise ValueError('Expected table separator')
            advance()
            return result
        advance()
        if current and current[0] in ('"', "'"):
            return string_value(current)
        if current in ('true', 'false', 'nil'):
            return {'true': True, 'false': False, 'nil': None}[current]
        if current and re.fullmatch(r'-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?', current):
            number = float(current)
            if not math.isfinite(number):
                raise ValueError('Non-finite number')
            return int(number) if number.is_integer() else number
        raise ValueError(f'Executable or unsupported Lua value: {current!r}')
    advance()
    globals_ = {}
    while token is not None:
        name = token
        if name not in ('BlackthornesTSDB', 'BlackthornesTSCharDB'):
            raise ValueError(f'Unexpected global: {name}')
        advance()
        expect('=')
        globals_[name] = value()
        if token == ';':
            advance()
    return globals_['BlackthornesTSDB']

def valid_price(value):
    return type(value) in (int, float) and math.isfinite(value) and 0 <= value <= 2147483647

def extract(db):
    """Keep only what the addon reads: one price (market, else min), its scan time
    and vendor prices. Unresolved 'UnknownRealm-*' keys can never match a client."""
    prices, vendor, scanned = {}, {}, {}
    for realm, items in db.get('prices', {}).items():
        if not isinstance(realm, str) or not isinstance(items, dict) or realm.startswith('UnknownRealm-'):
            continue
        result = {}
        for item_id, row in items.items():
            if type(item_id) is not int or not 0 < item_id < 10000000 or not isinstance(row, dict):
                continue
            if valid_price(row.get('market')) and row['market'] > 0:
                record = {'market': row['market']}
            elif valid_price(row.get('min')) and row['min'] > 0:
                record = {'min': row['min']}
            else:
                continue
            seen = row.get('seen')
            if type(seen) in (int, float) and math.isfinite(seen) and seen >= 0:
                record['seen'] = int(seen)
                scanned[realm] = max(scanned.get(realm, 0), int(seen))
            result[item_id] = record
        if result:
            prices[realm] = result
    for item_id, row in db.get('vendorPaid', {}).items():
        if type(item_id) is int and 0 < item_id < 10000000 and isinstance(row, dict) and valid_price(row.get('pay')):
            vendor[item_id] = {'pay': row['pay']}
            if type(row.get('at')) in (int, float) and math.isfinite(row['at']) and row['at'] >= 0:
                vendor[item_id]['at'] = int(row['at'])
    return {'prices': prices, 'vendorPaid': vendor, 'scanned': scanned}


def lua_string(value):
    return '"' + ''.join('\\' + c if c in '\\"' else f'\\{ord(c):03d}' if ord(c) < 32 else c for c in value) + '"'


def render(data):
    """Compact, deterministic Lua: one line per item."""
    def row(record):
        return '{' + ','.join(f'{k}={record[k]}' for k in ('market', 'min', 'pay', 'seen', 'at') if k in record) + '}'
    out = ['-- Generated by tools/import_prices.py from Blackthornes_TS SavedVariables; prices only.',
           'local _, ns = ...', 'ns.ImportedPrices = {', 'prices={']
    for realm in sorted(data['prices']):
        out.append(f'[{lua_string(realm)}]={{')
        out.extend(f'[{i}]={row(r)},' for i, r in sorted(data['prices'][realm].items()))
        out.append('},')
    out.append('},')
    out.append('vendorPaid={')
    out.extend(f'[{i}]={row(r)},' for i, r in sorted(data['vendorPaid'].items()))
    out.append('},')
    out.append('scanned={' + ''.join(f'[{lua_string(k)}]={v},' for k, v in sorted(data['scanned'].items())) + '},')
    out.append(f'sourceSHA256={lua_string(data["sourceSHA256"])},')
    out.append('}')
    return '\n'.join(out) + '\n'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('input', type=Path)
    parser.add_argument('--output', type=Path, default=Path(__file__).resolve().parents[1] / 'Data' / 'ImportedPrices.lua')
    args = parser.parse_args()
    raw = args.input.read_bytes()
    data = extract(parse_saved(raw.decode('utf-8-sig')))
    data['sourceSHA256'] = hashlib.sha256(raw).hexdigest()
    args.output.write_text(render(data), encoding='utf-8', newline='\n')
    report = {'realms': {k: len(v) for k, v in data['prices'].items()}, 'scanned': data['scanned'],
              'vendorItems': len(data['vendorPaid']), 'sourceSHA256': data['sourceSHA256'],
              'leather': {k: {str(i): v.get(i) for i in (2318, 2319, 4234, 4304, 8170)} for k, v in data['prices'].items()}}
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
