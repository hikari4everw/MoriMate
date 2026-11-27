import { test } from 'node:test';
import assert from 'node:assert/strict';
import { AvatarRuntime } from '../src/renderer/src/companion/avatar-runtime.ts';
import type { PresentationManifest } from '../src/renderer/src/companion/avatar-controller.ts';

function fixture(manifest: Partial<PresentationManifest> = {}) {
  const values: Record<string, number> = { cheek: 0, eye: 0, coat: 1, Movement1: 0, pose: 0, ParamMouthOpenY: .6 };
  const defaults = { ...values };
  const ids = Object.keys(values);
  const started: string[] = [];
  const model = {
    _model: {
      getParameterCount: () => ids.length,
      getParameterId: (i: number) => ({ getString: () => ({s: ids[i]}) }),
      getParameterDefaultValue: (i: number) => defaults[ids[i]],
      setParameterValueByIndex: (i: number, value: number) => { values[ids[i]] = value; },
      saveParameters: () => {},
      getDrawableCount: () => 1,
      getDrawableId: () => ({ getString: () => ({s: 'hidden-hand'}) }),
      getDrawableOpacity: () => 0,
    },
    _motionManager: { stopAllMotions: () => {} },
    startMotion: (group: string) => { started.push(group); },
    isHit: () => true,
    presentationUpdate: null as (() => void) | null,
  };
  const runtime = new AvatarRuntime(model, {
    actions: [{ id: 'raise', label: '打开', group: 'raise', file: '', duration: 1, loop: false, hold: {Movement1: 1}, parameterIds: ['Movement1'] }],
    expressions: [{ id: 'red', label: '脸红', group: 'face', parameters: {cheek: 1} }],
    appearances: [{ id: 'coat', label: '外套', group: 'coat', parameters: {coat: 0} }],
    poses: [{ id: 'open', label: '展开', group: 'pose', parameters: {pose: 1} }], ...manifest,
  }, 'dafeyu', () => {});
  return {runtime, model, values, started};
}

test('clearing manual expression leaves clothing and independent lip sync intact', () => {
  const {runtime,model,values}=fixture();
  runtime.setAppearance('coat',true);runtime.setExpression('red');model.presentationUpdate!();
  assert.equal(values.cheek,1);
  runtime.setExpression(null);model.presentationUpdate!();
  assert.equal(values.cheek,0);assert.equal(values.coat,0);assert.equal(values.ParamMouthOpenY,.6);
});

test('stop cancels a pending gesture completion instead of reapplying its terminal pose', async t => {
  t.mock.timers.enable({apis:['setTimeout']});
  const {runtime,model,values}=fixture();
  const playing=runtime.playAction('raise');runtime.stop();
  t.mock.timers.tick(1000);await playing;model.presentationUpdate!();
  assert.deepEqual(runtime.state.hold,{});assert.equal(values.Movement1,0);
});

test('a hidden hand cannot trigger a touch reaction', async () => {
  const {runtime,started}=fixture({hitAreas:{Hands:['hidden-hand']}});
  await runtime.touch(0,0);assert.deepEqual(started,[]);
});

test('disposal prevents delayed actions from modifying the replacement model', async t => {
  t.mock.timers.enable({apis:['setTimeout']});
  const {runtime,model}=fixture();const playing=runtime.playAction('raise');runtime.dispose();
  t.mock.timers.tick(1000);await playing;
  assert.equal(model.presentationUpdate,null);assert.deepEqual(runtime.state.hold,{});
});

test('stop during pose fade cancels interpolation immediately', async t => {
  t.mock.timers.enable({apis:['setTimeout']});
  const {runtime,model,values}=fixture();
  const changing=runtime.setPose('open');runtime.stop();model.presentationUpdate!();
  assert.equal(values.pose,1);
  t.mock.timers.tick(250);await changing;
});

test('tour holds an open gesture for two seconds then plays its native closing transition', async t => {
  t.mock.timers.enable({apis:['setTimeout']});
  const {runtime,started}=fixture({expressions:[], actions:[
    {id:'raise',label:'打开',group:'raise',file:'',duration:1,loop:false,hold:{Movement1:1},closeAction:'lower'},
    {id:'other',label:'其它',group:'other',file:'',duration:1,loop:false,hold:{}},
    {id:'lower',label:'关闭',group:'lower',file:'',duration:1,loop:false,hold:{Movement1:0}},
  ]});
  const touring=runtime.tour();
  t.mock.timers.tick(1000);await Promise.resolve();await Promise.resolve();
  t.mock.timers.tick(2000);await Promise.resolve();await Promise.resolve();
  assert.deepEqual(started,['raise','lower']);
  runtime.stop();t.mock.timers.tick(10000);await touring;
});
