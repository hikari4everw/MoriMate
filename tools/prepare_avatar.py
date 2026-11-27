"""Prepare a private Cubism runtime copy; never modifies the supplied model."""
import argparse
import json
import shutil
from pathlib import Path

APPEARANCE = {'体型1', '体型2', '默认体型', '兔牙', '单片眼镜', '黑框眼镜', '钢盆', '尾巴开关', '胸口衣服', '脱鞋', '裙子切换'}
CLOSE_ACTIONS = {'默认手切举手': '举手切默认手', '狗尾草切换出来': '狗尾草切回默认手', '竖手指切出来动画': '竖手指切回默认'}
LABELS = {'IDLE': '待机', '脱捕': '跟踪丢失备用待机', '默认手切举手': '抚胸手打开', '举手切默认手': '抚胸手关闭', '竖手指切出来动画': '竖食指打开', '竖手指切回默认': '竖食指关闭', '狗尾草切换出来': '狗尾草打开', '狗尾草切回默认手': '狗尾草关闭'}

def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))

def write(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')

def validate(model_path: Path) -> list[str]:
    root = model_path.parent.resolve()
    refs = read(model_path)['FileReferences']
    files = [refs.get(k) for k in ('Moc', 'Physics', 'DisplayInfo', 'Pose')]
    files += refs.get('Textures', [])
    files += [e['File'] for e in refs.get('Expressions', [])]
    files += [m['File'] for group in refs.get('Motions', {}).values() for m in group]
    return [str(f) for f in files if f and (not (root / f).resolve().is_relative_to(root) or not (root / f).is_file())]

def prepare(model_path: Path, output: Path) -> dict:
    errors = validate(model_path)
    if errors:
        raise ValueError(f'Missing or unsafe references: {errors}')
    if output.exists():
        raise FileExistsError(f'Refusing to overwrite {output}')
    shutil.copytree(model_path.parent, output)
    model = read(model_path)
    refs = model['FileReferences']
    refs['Expressions'] = []
    refs['Motions'] = {}
    manifest = {'actions': [], 'expressions': [], 'appearances': [], 'poses': [], 'angleIds': ['AngleX', 'AngleY', 'AngleZ']}
    for path in sorted((output / 'Exp3').glob('*.exp3.json')):
        name = path.name.removesuffix('.exp3.json')
        params = {p['Id']: p['Value'] for p in read(path)['Parameters']}
        group = 'body' if name.startswith('体型') or name == '默认体型' else 'glasses' if '眼镜' in name else name
        item = {'id': name, 'label': name, 'parameters': params, 'group': group, 'relative': True}
        manifest['appearances' if name in APPEARANCE else 'expressions'].append(item)
        refs['Expressions'].append({'Name': name, 'File': path.relative_to(output).as_posix()})
    for path in sorted((output / 'Animation').glob('*.motion3.json')):
        name = path.name.removesuffix('.motion3.json')
        motion = read(path)
        looping = name == 'IDLE'
        motion['Meta']['Loop'] = looping
        write(path, motion)
        group = 'Idle' if looping else name
        file = path.relative_to(output).as_posix()
        refs['Motions'][group] = [{'File': file, 'FadeInTime': .2, 'FadeOutTime': .2}]
        hold = {c['Id']: c['Segments'][-1] for c in motion['Curves'] if c['Target'] == 'Parameter' and c['Id'].startswith('Movement')}
        manifest['actions'].append({'id': name, 'label': LABELS.get(name, name), 'group': group, 'file': file, 'duration': motion['Meta']['Duration'], 'loop': looping, 'hold': hold, 'parameterIds': [c['Id'] for c in motion['Curves'] if c['Target'] == 'Parameter']})
        if name in CLOSE_ACTIONS:
            manifest['actions'][-1]['closeAction'] = CLOSE_ACTIONS[name]
    groups = [g for g in model.get('Groups', []) if g['Name'] != 'LipSync']
    groups.append({'Target': 'Parameter', 'Name': 'LipSync', 'Ids': ['ParamMouthOpenY']})
    model['Groups'] = groups
    write(output / 'avatar.model3.json', model)
    write(output / 'presentation.json', manifest)
    return manifest

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('model', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    result = prepare(args.model, args.output)
    print(f"Prepared {len(result['actions'])} motions, {len(result['expressions']) + len(result['appearances'])} expressions")
