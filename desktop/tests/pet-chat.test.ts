import { test } from 'node:test';
import assert from 'node:assert/strict';
import { initialPetChat, petChatReducer } from '../src/renderer/src/companion/pet-chat.ts';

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
