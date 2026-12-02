#!/usr/bin/env python3
"""Replace the complete source tree with a validated ZIP; never merge stale files.
For a single image edit, replace its PNG directly and run build_medieval_atlas.py.
"""
import json
import shutil
import stat
import sys
import tempfile
import zipfile
from pathlib import Path, PurePosixPath
from build_medieval_atlas import build, SOURCE, DEST


def main():
    scopes = {'--melee': 'sprites/Weapons/Melee', '--weapons': 'sprites/Weapons', '--sprites': 'sprites'}
    flags = sys.argv[2:]
    if flags and (len(flags) != 1 or flags[0] not in scopes):
        raise ValueError('Choose one import scope: --sprites, --weapons or --melee')
    subtree = scopes[flags[0]] if flags else ''
    weapons_only = subtree == 'sprites/Weapons'
    melee_only = subtree == 'sprites/Weapons/Melee'
    sheet_items = json.loads((Path(__file__).resolve().parents[1] / 'data/weapon_ids.json').read_text())['items']
    with tempfile.TemporaryDirectory(prefix='medieval-import-', dir=SOURCE.parent) as temp:
        staging = Path(temp)/'source'
        generated = Path(temp)/'runtime'
        if subtree:
            shutil.copytree(SOURCE, staging)
            shutil.rmtree(staging/subtree)
            imported = staging/subtree
            imported.mkdir()
        else:
            staging.mkdir()
            imported = staging
        names = {}
        with zipfile.ZipFile(sys.argv[1]) as archive:
            for info in archive.infolist():
                if info.is_dir():
                    continue
                path = PurePosixPath(info.filename)
                if (path.is_absolute() or '..' in path.parts or '\\' in info.filename or ':' in info.filename
                        or stat.S_ISLNK(info.external_attr >> 16)
                        or path.suffix.lower() not in {'.png', '.gif', '.rtf'}):
                    raise ValueError(f'Invalid asset entry: {info.filename}')
                if weapons_only and path.parts[0].lower() == 'weapons':
                    path = PurePosixPath(*path.parts[1:])
                if weapons_only and path.parts[0] in {'melee weapons', 'ranged weapons'}:
                    path = PurePosixPath(path.parts[0].removesuffix(' weapons'), *path.parts[1:])
                if weapons_only:
                    path = PurePosixPath(path.parts[0].capitalize(), *path.parts[1:])
                full_path = PurePosixPath(subtree) / path
                if (len(full_path.parts) == 5 and full_path.parts[:3] in (
                        ('sprites', 'Weapons', 'Melee'), ('sprites', 'Weapons', 'Ranged'))):
                    row = sheet_items.get(f'{full_path.parent.name}/{full_path.stem}')
                    if row:
                        path = path.with_name(f"{row['item_id']}.png")
                if str(path) in names:
                    raise ValueError(f'Duplicate asset entry: {path}')
                if weapons_only and (path.parts[0] not in {'Melee', 'Ranged', 'Projectiles'} or path.suffix.lower() != '.png'):
                    raise ValueError(f'Invalid weapon entry: {info.filename}')
                if melee_only and (len(path.parts) != 2 or path.parts[0] not in {
                        'one_axe', 'one_blunt', 'one_sword', 'one_shield', 'two_axe',
                        'two_blunt', 'two_sword', 'two_polearm', 'two_spear'}
                        or path.suffix != '.png' or not path.stem.isdecimal()):
                    raise ValueError(f'Invalid melee entry: {info.filename}')
                target = imported/str(path)
                target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(archive.read(info))
                names[str(path)] = info.filename
        if melee_only and {n.split('/')[0] for n in names} != {
                'one_axe', 'one_blunt', 'one_sword', 'one_shield', 'two_axe',
                'two_blunt', 'two_sword', 'two_polearm', 'two_spear'}:
            raise ValueError('Melee replacement must contain all nine folders')
        (staging/'.gdignore').write_text('')
        # Resolve all renamed active parts, parse the guide and verify atlas pixels
        # before touching the existing project source or runtime output.
        try:
            build(staging, generated)
        except FileNotFoundError as error:
            raise ValueError(f'Incomplete asset archive: {error.filename}') from error
        actual = {p.relative_to(imported).as_posix() for p in imported.rglob('*') if p.is_file() and p.name != '.gdignore'}
        if actual != set(names):
            raise AssertionError('Imported tree differs from ZIP file list')
        with zipfile.ZipFile(sys.argv[1]) as archive:
            if any((imported/name).read_bytes() != archive.read(entry) for name, entry in names.items()):
                raise AssertionError('Imported bytes differ from ZIP')
        for page in generated.glob('*.png'):
            metadata = DEST/(page.name+'.import')
            if metadata.is_file():
                shutil.copy2(metadata, generated/metadata.name)
        target = SOURCE / subtree
        backups, installed = [], []
        try:
            for directory, prepared in [(target, imported), (DEST, generated)]:
                directory.parent.mkdir(parents=True, exist_ok=True)
                if directory.exists():
                    backup = Path(temp)/f'previous-{len(backups)}'
                    directory.rename(backup)
                    backups.append((directory, backup))
                prepared.rename(directory)
                installed.append(directory)
        except OSError:
            for directory in reversed(installed):
                shutil.rmtree(directory)
            for directory, backup in reversed(backups):
                backup.rename(directory)
            raise
        print(f'Replaced {subtree or "source"} with exactly {len(names)} ZIP files; no previous files retained in that subtree.')

if __name__ == '__main__':
    main()
