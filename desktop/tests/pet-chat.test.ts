import { test } from 'node:test';
import assert from 'node:assert/strict';
import { initialPetChat, petChatReducer, watchPetChatEvents } from '../src/renderer/src/companion/pet-chat.ts';

test('pet is initially character-only; closing and reopening preserves draft', () => {
  assert.equal(initialPetChat.open, false);
  let state = petChatReducer(initialPetChat, { type: 'open' });
  state = petChatReducer(state, { type: 'edit', value: '未发送的中文' });
  state = petChatReducer(state, { type: 'close' });
  assert.equal(state.open, false);
  assert.equal(petChatReducer(state, { type: 'open' }).draft, '未发送的中文');
});

test('Escape closes chat except while composing Chinese text', () => {
  const state = { open: true, draft: '你好' };
  assert.equal(petChatReducer(state, { type: 'key', key: 'Escape', composing: true }).open, true);
  assert.deepEqual(petChatReducer(state, { type: 'key', key: 'Escape', composing: false }), { open: false, draft: '你好' });
});

test('character click toggles; outside focus dismisses without losing draft; cleanup detaches listeners', () => {
  const surface = new EventTarget();
  let state = { open: false, draft: '尚未发送' };
  const stop = watchPetChatEvents(surface, action => { state = petChatReducer(state, action); });
  surface.dispatchEvent(new Event('companion-toggle-chat'));
  assert.equal(state.open, true);
  surface.dispatchEvent(new Event('blur'));
  assert.deepEqual(state, { open: false, draft: '尚未发送' });
  surface.dispatchEvent(new Event('companion-toggle-chat'));
  surface.dispatchEvent(new Event('companion-toggle-chat'));
  assert.equal(state.open, false);
  surface.dispatchEvent(new Event('companion-toggle-chat'));
  surface.dispatchEvent(new Event('companion-close-chat'));
  assert.deepEqual(state, { open: false, draft: '尚未发送' });
  stop();
  surface.dispatchEvent(new Event('companion-toggle-chat'));
  assert.equal(state.open, false);
});

test('transparent surface click can close but never open chat', () => {
  const closed = { open: false, draft: '保留草稿' };
  assert.deepEqual(petChatReducer(closed, { type: 'surface-click', hit: false }), closed);
  const opened = petChatReducer(closed, { type: 'surface-click', hit: true });
  assert.equal(opened.open, true);
  assert.deepEqual(petChatReducer(opened, { type: 'surface-click', hit: false }), closed);
  assert.deepEqual(petChatReducer(opened, { type: 'surface-click', hit: true }), closed);
});
