"""Build release/NgcFarm-<version>.zip from NgcFarm.toc (version, load list) and the textures.

Usage: python tools/build_release.py
The zip holds an NgcFarm/ folder ready to unpack into Interface/AddOns, with the same layout as
the repository: Core/, Data/, UI/ (Lua files in the order of NgcFarm.toc) and Media/ (textures).
"""
import pathlib
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent


def main():
    toc = (ROOT / 'NgcFarm.toc').read_text(encoding='utf-8')
    version = next(line.split(':', 1)[1].strip() for line in toc.splitlines() if line.startswith('## Version'))
    # TOC paths use backslashes (Core\Core.lua); zip entries always use forward slashes.
    files = [line.strip().replace('\\', '/') for line in toc.splitlines() if line.strip().endswith('.lua')]
    missing = [name for name in files if not (ROOT / name).is_file()]
    if missing:
        raise SystemExit(f'listed in NgcFarm.toc but missing: {", ".join(missing)}')
    textures = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / 'Media').glob('*.tga'))   # every texture the addon ships
    out = ROOT / 'release' / f'NgcFarm-{version}.zip'
    out.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
        z.write(ROOT / 'NgcFarm.toc', 'NgcFarm/NgcFarm.toc')
        for name in textures + files:
            z.write(ROOT / name, 'NgcFarm/' + name)
        z.write(ROOT / 'LICENSE', 'NgcFarm/LICENSE')
    print(f'{out.relative_to(ROOT)}: {len(files)} Lua files, {len(textures)} textures')


if __name__ == '__main__':
    main()
