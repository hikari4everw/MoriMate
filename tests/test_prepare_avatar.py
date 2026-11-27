import json
from pathlib import Path
import importlib.util

spec = importlib.util.spec_from_file_location('prepare_avatar', Path(__file__).parents[1] / 'tools/prepare_avatar.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

def test_registers_unicode_assets_and_one_shot_transitions(tmp_path):
    source = tmp_path / 'source'
    source.mkdir()
    (source / '鱼.moc3').write_bytes(b'fixture')
    (source / '鱼.model3.json').write_text(json.dumps({'Version': 3, 'FileReferences': {'Moc': '鱼.moc3', 'Textures': []}}))
    (source / 'Exp3').mkdir()
    (source / 'Exp3/脸红.exp3.json').write_text(json.dumps({'Parameters': [{'Id': 'key7', 'Value': 1, 'Blend': 'Add'}]}))
    (source / 'Animation').mkdir()
    for name in ['IDLE', '默认手切举手']:
        (source / f'Animation/{name}.motion3.json').write_text(json.dumps({'Meta': {'Duration': 1, 'Loop': True}, 'Curves': [{'Id': 'Movement2', 'Target': 'Parameter', 'Segments': [0, 0, 0, 1, 1]}]}))
    output = tmp_path / 'output'
    manifest = m.prepare(source / '鱼.model3.json', output)
    model = json.loads((output / 'avatar.model3.json').read_text())
    assert len(model['FileReferences']['Expressions']) == 1
    assert len(manifest['actions']) == 2
    transition = next(x for x in manifest['actions'] if x['id'] != 'IDLE')
    assert transition['hold'] == {'Movement2': 1}
    assert transition['closeAction'] == '举手切默认手'
    assert not json.loads((output / transition['file']).read_text())['Meta']['Loop']
    assert json.loads((source / 'Animation/默认手切举手.motion3.json').read_text())['Meta']['Loop']
    assert m.validate(output / 'avatar.model3.json') == []
    (output / '鱼.moc3').unlink()
    assert any('鱼.moc3' in error for error in m.validate(output / 'avatar.model3.json'))

def test_rejects_reference_escape(tmp_path):
    model = tmp_path / 'avatar.model3.json'
    model.write_text(json.dumps({'FileReferences': {'Moc': '../outside.moc3', 'Textures': []}}))
    assert any('outside' in error for error in m.validate(model))
