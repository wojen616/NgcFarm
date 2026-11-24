"""Build release/NgcFarm-<version>.zip from NgcFarm.toc (version, load list) and the textures.

Usage: python tools/build_release.py
The zip holds an NgcFarm/ folder ready to unpack into Interface/AddOns.
"""
import pathlib
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
TEXTURES = ('ring.tga', 'pill.tga', 'knob.tga', 'logo.tga', 'icon.tga', 'menu.tga', 'mark.tga', 'grade_gold.tga', 'grade_silver.tga', 'grade_bronze.tga', 'grade_poor.tga')


def main():
    toc = (ROOT / 'NgcFarm.toc').read_text(encoding='utf-8')
    version = next(line.split(':', 1)[1].strip() for line in toc.splitlines() if line.startswith('## Version'))
    files = [line.strip() for line in toc.splitlines() if line.strip().endswith('.lua')]
    out = ROOT / 'release' / f'NgcFarm-{version}.zip'
    out.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
        z.write(ROOT / 'NgcFarm.toc', 'NgcFarm/NgcFarm.toc')
        for name in TEXTURES + tuple(files):
            z.write(ROOT / name, 'NgcFarm/' + name)
    print(f'{out.relative_to(ROOT)}: {len(files)} Lua files, {len(TEXTURES)} textures')


if __name__ == '__main__':
    main()
