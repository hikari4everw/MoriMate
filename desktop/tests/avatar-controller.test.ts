import { test } from 'node:test';
import assert from 'node:assert/strict';
import { PresentationState, LatestSelection } from '../src/renderer/src/companion/avatar-controller.ts';
const manifest = { actions: [], expressions: [{id:'red',label:'red',parameters:{cheek:1},group:'red'}, {id:'eyes',label:'eyes',parameters:{eyes:1},group:'eyes'}], appearances:[{id:'big',label:'big',parameters:{size:1},group:'size'},{id:'small',label:'small',parameters:{size:0.4},group:'size'}], poses:[] };
test('clearing expressions preserves appearance and resets every expression parameter', () => {
 const state = new PresentationState(manifest, {cheek:0,eyes:0,size:0});
 state.setAppearance('big',true); state.setExpression('red'); state.setExpression('eyes');
 assert.deepEqual(state.values(),{cheek:0,eyes:1,size:1});
 state.setExpression(null); assert.deepEqual(state.values(),{cheek:0,eyes:0,size:1});
 state.setAppearance('small',true); assert.equal(state.values().size,.4);
 state.reset(); assert.deepEqual(state.values(),{cheek:0,eyes:0,size:0});
});
test('older asynchronous selection cannot win and is disposed', async () => {
 const selection = new LatestSelection(); let resolve!: (value: string) => void;
 const first = selection.run(()=>new Promise<string>(r=>{resolve=r;}));
 const second = await selection.run(async()=>'new'); resolve('old');
 assert.equal(second,'new'); assert.equal(await first,null);
});
test('snapshot restores appearance without retaining temporary expression', () => {
 const state = new PresentationState(manifest,{cheek:0,eyes:0,size:0}); state.setAppearance('big',true);
 const snapshot=state.snapshot(); state.setExpression('red');state.setAppearance('small',true);state.restore(snapshot);
 assert.deepEqual(state.values(),{cheek:0,eyes:0,size:1});
});
test('relative clothing switches are applied to the real model defaults', () => {
 const state=new PresentationState({...manifest,appearances:[{id:'tail',label:'tail',group:'tail',parameters:{tail:-1},relative:true}]},{tail:1,cheek:0,eyes:0});
 state.setAppearance('tail',true);assert.equal(state.values().tail,0);state.setAppearance('tail',false);assert.equal(state.values().tail,1);
});
test('stale load rejection does not replace a newer successful choice',async()=>{
 const s=new LatestSelection();let reject!: (e:Error)=>void;const a=s.run(()=>new Promise((_,r)=>{reject=r;}));await s.run(async()=>'new');reject(new Error('old'));assert.equal(await a,null);
});
