#!/usr/bin/env python3
"""Pack editable loose PNGs into deterministic, lossless runtime atlases.
Run after replacing/adding PNGs under art/medieval; no Unity metadata is needed.
"""
import hashlib
import json
import re
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'art/medieval'
DEST = ROOT / 'assets/medieval'
PAGE_SIZE = 1024
GUTTER = 1
# Category order is the creator order; variants within each category use English color order.
OUTFITS = {
    'tunic_beige': '베이지 튜닉', 'tunic_black': '검정 튜닉', 'tunic_blue': '파란 튜닉',
    'tunic_green': '초록 튜닉', 'tunic_red': '빨간 튜닉', 'tunic_white': '흰색 튜닉',
    'leather vest_black': '검정 가죽 조끼', 'leather vest_brown': '갈색 가죽 조끼',
    'gambeson_blue': '파란 갬비슨', 'gambeson_green': '초록 갬비슨',
    'gambeson_red': '빨간 갬비슨', 'gambeson_white': '흰색 갬비슨', 'chain mail': '체인 메일',
}


# Stable creator identifiers keep old presets and alphabetical color order intact.
ARMOR_ART = {
    'tunic_beige': 3001, 'tunic_white': 3002, 'tunic_red': 3003, 'tunic_green': 3004,
    'tunic_blue': 3005, 'tunic_black': 3006, 'leather vest_brown': 3011,
    'leather vest_black': 3012, 'gambeson_white': 3021, 'gambeson_red': 3022,
    'gambeson_green': 3023, 'gambeson_blue': 3024, 'chain mail': 3031,
}


def weapon_grip(family, name, image):
    """Attach to opaque handle pixels at native resolution, including resized art.

    Sword grips sit above the pommel; poles use the lower shaft, leaving a butt
    behind the hand. Explicit anchors preserve the existing starter attachments.
    """
    fixed = {'axe_01': [15,21], 'blunt_01': [16,23], 'sword_01': [15,26],
             'sling_01': [34,31], 'stick_sling_01': [38,41]}
    if name in fixed:
        return fixed[name]
    bounds = image.getbbox()
    if bounds is None:
        raise ValueError(f'Empty weapon: {name}')
    left, top, right, bottom = bounds
    if family in ['spear', 'polearm']:
        y = top + round((bottom - top - 1) * 0.72)
    elif family in ['shield', 'bow', 'crossbow']:
        y = (top + bottom - 1) // 2
    else:
        y = bottom - (4 if family.startswith('sword') else 5)
    xs = [x for x in range(left,right) if image.getpixel((x,y))[3] > 0]
    if not xs:
        raise ValueError(f'No handle pixels for {name} at row {y}')
    return [xs[len(xs)//2], y]


def load_weapon_offsets(path=ROOT / 'data/weapon_offsets.json'):
    """Use a reviewed Sheets snapshot; positive Y means upward in the game."""
    rows = json.loads(path.read_text(encoding='utf-8'))['rows']
    if rows[0] != ['이름(한글)', '종류', 'Y']:
        raise ValueError('Unexpected weapon sheet headers')
    families = {'한손검':'one_sword', '한손도끼':'one_axe', '한손둔기':'one_blunt',
                '양손검':'two_sword', '양손도끼':'two_axe', '양손둔기':'two_blunt',
                '활':'bow', '장병기':'two_polearm', '창':'two_spear', '양손장병기':'two_polearm', '양손창':'two_spear'}
    offsets = {}
    for row in rows[1:]:
        if not row or not any(str(v).strip() for v in row):
            continue
        if 2 <= len(row) <= 3 and row[1] == '양손도끼' and (len(row) == 2 or row[2] is None or row[2] == ''):
            continue  # Planned axes have no reviewed Y yet; zero is a valid offset.
        if len(row) != 3:
            raise ValueError(f'Incomplete weapon row: {row}')
        name, kind, y = row
        kind = str(kind).replace(' ', '')
        match = re.fullmatch(re.escape(kind) + r'([1-9][0-9]*)', str(name).replace(' ', ''))
        if kind not in families or not match or type(y) not in (int, float) or not float(y).is_integer():
            raise ValueError(f'Invalid weapon offset: {row}')
        key = f'{families[kind]}/{int(match[1])}'
        if key in offsets:
            raise ValueError(f'Duplicate weapon offset: {key}')
        offsets[key] = int(y)
    return offsets


def build(source=SOURCE, dest=DEST):
    catalog = {'schema': 6, 'source_root': 'art/medieval/', 'sheets': {}, 'atlases': [], 'races': {}, 'bodies': [], 'primary_types': [], 'secondary_types': [], 'melee_groups': {}, 'ranged_groups': {}, 'weapon_items': {}}
    offsets = load_weapon_offsets()
    pending = []
    def add(group, filename_prefix=None, only_file=None, only_files=None, numeric=False, series=None):
        key = f'{group}/{only_file}' if only_file else (f'{group}/{series}' if series else group) + '.png'
        if key in catalog['sheets']:
            return key
        folder = source / group
        files = [folder/name for name in only_files] if only_files is not None else ([folder/only_file] if only_file else list(folder.glob('*.png')))
        if not files:
            raise ValueError(f'No loose PNGs in {folder}')
        slots = []
        def number(path):
            prefix = series if series else ('' if numeric else (filename_prefix or (folder.name + '_')))
            match = re.fullmatch(re.escape(prefix) + r'(\d+)', path.stem)
            if not match:
                raise ValueError(f'Invalid numbered PNG: {path}')
            return int(match[1])
        files.sort(key=number)
        ids = [number(path) for path in files]
        if len(ids) != len(set(ids)) or any(i < 1 for i in ids):
            raise ValueError(f'Duplicate or invalid part numbers: {folder}')
        if numeric and only_files is None and only_file is None and ids != list(range(1, len(ids) + 1)):
            raise ValueError(f'Melee numbering must be sequential from 1: {folder}')
        for path in files:
            raw = path.read_bytes()
            with Image.open(path) as image:
                image = image.convert('RGBA')
                if image.width + 2*GUTTER > PAGE_SIZE or image.height + 2*GUTTER > PAGE_SIZE:
                    raise ValueError(f'Part is larger than atlas page: {path}')
                slot = {'name':path.stem, 'source':path.relative_to(source).as_posix(),
                        'sha256':hashlib.sha256(raw).hexdigest(), 'size':list(image.size),
                        'id':number(path)}
                slots.append(slot)
                pending.append((slot, image.copy()))
        catalog['sheets'][key] = {'slots':slots}
        return key

    characters = 'sprites/Characters'
    hair_colors = sorted(p.name for p in (source / characters / 'hair').iterdir() if p.is_dir())
    hair = []
    for series in ('m', 'f'):
        color_sheets = []
        for color in hair_colors:
            group = f'{characters}/hair/{color}'
            names = [p.name for p in (source / group).glob(f'{series}*.png')]
            if not names or set(names) != {f'{series}{i}.png' for i in range(1, len(names) + 1)}:
                raise ValueError(f'Expected consecutive {series} hair styles in {group}')
            if color_sheets and len(names) != len(catalog['sheets'][color_sheets[0]]['slots']):
                raise ValueError(f'Inconsistent {series} hair style count in {group}')
            color_sheets.append(add(group, only_files=names, series=series))
        hair.append(color_sheets)
    catalog['races']['human'] = {
        'heads':[add(f'{characters}/head', only_files=[f'{series}{i}.png' for i in range(1,8)], series=series)
                 for series in ['m','f']],
        'eye':add(f'{characters}/eye', numeric=True),
        'hair':hair,
        'hand':add(f'{characters}/hand', numeric=True,
                   only_files=[f'{i}.png' for i in [*range(1, 8), *range(11, 18)]])}
    catalog['gloves'] = add('sprites/Gloves', numeric=True,
                            only_files=[f'{i}.png' for i in [1, 2, 3, 4, 11, 12, 13, 14]])
    catalog['body_ids'] = list(OUTFITS)
    catalog['body_labels'] = list(OUTFITS.values())
    # Equipment rows describe families. The ZIP identifies each color/style by its resource ID.
    equipment = json.loads((ROOT / 'data/equipment.json').read_text())['items']
    catalog['equipment'] = {str(row['item_id']): {**row, 'resources': {}} for row in equipment}
    def register_gear(resource_id, sheet, kind):
        family_id = resource_id - (resource_id % 10) + 1
        entry = catalog['equipment'][str(family_id)]
        if entry['kind'] != kind:
            raise ValueError(f'Wrong equipment family for {resource_id}')
        entry['resources'][str(resource_id)] = sheet

    for outfit in OUTFITS:
        resource_id = ARMOR_ART[outfit]
        sheet = add(f'sprites/Armor/{resource_id}', numeric=True)
        if len(catalog['sheets'][sheet]['slots']) != 8:
            raise ValueError(f'Expected eight outfit frames: {resource_id}')
        catalog['bodies'].append(sheet)
        register_gear(resource_id, sheet, '갑옷')
    for helmet in sorted((source / 'sprites/Helmet').glob('*.png')):
        sheet = add('sprites/Helmet', only_file=helmet.name, numeric=True)
        register_gear(int(helmet.stem), sheet, '투구')
    catalog['infantry_helmet'] = catalog['equipment']['4051']['resources']['4051']

    # External IDs name the files. The independent selector numbers keep old presets valid.
    sheet_items = json.loads((ROOT / 'data/weapon_ids.json').read_text())['items']
    for key, row in sheet_items.items():
        if (type(row['item_id']) is not int or row['item_id'] <= 0
                or type(row['equip_type']) is not int or row['equip_type'] not in range(4)
                or type(row['is_unique']) is not bool):
            raise ValueError(f'Invalid weapon sheet data: {key}')
    key_by_id = {row['item_id']: key for key, row in sheet_items.items()}
    if len(key_by_id) != len(sheet_items):
        raise ValueError('Duplicate weapon sheet ID')
    for category in ('Melee', 'Ranged'):
        for folder in sorted((source / 'sprites/Weapons' / category).iterdir()):
            family = folder.name
            if not folder.is_dir() or (category == 'Ranged' and family != 'bow'):
                continue
            key = add(folder.relative_to(source).as_posix(), numeric=True,
                      only_files=[p.name for p in folder.glob('*.png')])
            group = []
            if category == 'Melee':
                hands, kind = family.split('_', 1)
                catalog['melee_groups'][family] = group
                if kind != 'shield':
                    catalog['primary_types'].append(family)
                if hands == 'one':
                    catalog['secondary_types'].append(family)
            else:
                kind = family
                catalog['primary_types'].append(family)
                catalog['ranged_groups'][family] = group
            for index, slot in enumerate(catalog['sheets'][key]['slots']):
                item_key = key_by_id[slot['id']]
                expected_family, number = item_key.split('/')
                if expected_family != family:
                    raise ValueError(f'{item_key} does not belong in {folder}')
                row = sheet_items[item_key]
                width, height = slot['size']
                if family == 'one_shield':
                    grip = [width // 2, height // 2]
                elif family == 'one_axe':
                    grip = [width // 2, height // 2 + offsets[item_key]]
                else:
                    with Image.open(source / slot['source']) as image:
                        grip = weapon_grip(kind, slot['name'], image.convert('RGBA'))
                group.append(item_key)
                catalog['weapon_items'][item_key] = {
                    **row, 'id': item_key, 'family': family, 'sheet': key, 'slot': index,
                    'number': int(number), 'price': 100, 'grip': grip,
                    'two_handed': row['equip_type'] != 0, 'y_up': offsets.get(item_key, 0),
                    'attack': 'bow_shot' if kind == 'bow' else ('thrust_attack' if kind == 'spear' else 'chop_attack')}
            group.sort(key=lambda item: catalog['weapon_items'][item]['number'])
    if set(catalog['weapon_items']) != set(sheet_items):
        raise ValueError('Sheet weapons and equipped art differ')
    catalog['attack_effect'] = add('sprites/VFX/weapon/weaponfx03')
    catalog['thrust_effect'] = add('sprites/VFX/weapon/weaponfx02')
    catalog['attack_references'] = {}
    for attack in ['chop_attack', 'thrust_attack']:
        guide = source / f'Animation Guide/{attack}_sample.gif'
        with Image.open(guide) as gif:
            durations = []
            for frame in range(gif.n_frames):
                gif.seek(frame)
                durations.append(gif.info['duration'])
        if len(durations) != 6:
            raise ValueError(f'Expected six reference poses: {guide}')
        catalog['attack_references'][attack] = {'source':guide.relative_to(source).as_posix(),
            'sha256':hashlib.sha256(guide.read_bytes()).hexdigest(),
            'frames':len(durations), 'durations_ms':durations}

    # Each numbered bow has twelve consecutive native shooting frames.
    shot_count = 12 * len(catalog['ranged_groups']['bow'])
    catalog['bow_shot'] = add('Animations/bow_shot',
                              only_files=[f'bow_shot_{i:02d}.png' for i in range(1, shot_count + 1)])
    catalog['arrow'] = add('sprites/Weapons/Projectiles/arrow', filename_prefix='arrow', only_file='arrow1.png')
    catalog['attack_references']['bow_shot'] = {'frames':12, 'durations_ms':[100]*12,
        'source':'Animations/bow_shot', 'release_frame':7}

    pages = [Image.new('RGBA', (PAGE_SIZE,PAGE_SIZE))]
    x = y = GUTTER
    row_height = 0
    for slot, image in pending:
        w,h = image.size
        if x+w+GUTTER > PAGE_SIZE:
            x = GUTTER
            y += row_height + 2*GUTTER
            row_height = 0
        if y+h+GUTTER > PAGE_SIZE:
            pages.append(Image.new('RGBA', (PAGE_SIZE,PAGE_SIZE)))
            x = y = GUTTER
            row_height = 0
        name = f'atlas_{len(pages)-1:02d}.png'
        # No alpha mask: preserve every RGBA byte, including transparent RGB.
        pages[-1].paste(image, (x,y))
        slot.update(atlas=name, rect=[x,y,w,h])
        x += w+2*GUTTER
        row_height = max(row_height,h)
    dest.mkdir(parents=True,exist_ok=True)
    for i,page in enumerate(pages):
        path = dest/f'atlas_{i:02d}.png'
        page.save(path)
        catalog['atlases'].append(path.name)
    for path in dest.glob('atlas_*.png'):
        if path.name not in catalog['atlases']:
            path.unlink()
            Path(str(path)+'.import').unlink(missing_ok=True)
    (dest/'catalog.json').write_text(json.dumps(catalog,ensure_ascii=False,indent=2)+'\n', encoding='utf-8', newline='\n')
    # Verify packing, including gutters/rectangles, against editable source pixels.
    for slot,source_image in pending:
        page=pages[catalog['atlases'].index(slot['atlas'])]
        x,y,w,h=slot['rect']
        if page.crop((x,y,x+w,y+h)).tobytes()!=source_image.tobytes():
            raise AssertionError(f'Atlas changed source pixels: {slot["source"]}')
    print(f'Packed {len(pending)} unchanged parts into {len(pages)} runtime atlas pages.')

if __name__ == '__main__':
    build()
