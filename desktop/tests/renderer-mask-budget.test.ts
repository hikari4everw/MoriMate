import { test } from 'node:test';
import assert from 'node:assert/strict';
import { maskBufferCount } from '../src/renderer/WebSDK/src/renderer-mask-budget.ts';

test('49 independent clipping groups fit without overlapping mask slots', () => {
  const masks = Array.from({ length: 49 }, (_, i) => new Int32Array([i]));
  assert.equal(maskBufferCount(masks), 2);
});

test('shared masks use one slot regardless of drawable order', () => {
  const masks = Array.from({ length: 100 }, (_, i) => new Int32Array(i % 2 ? [1, 2] : [2, 1]));
  assert.equal(maskBufferCount(masks), 1);
});

test('respects SDK capacities of 36 for one buffer and 32 per multiple buffers', () => {
  const masks = Array.from({ length: 65 }, (_, i) => new Int32Array([i]));
  assert.equal(maskBufferCount([]), 1);
  assert.equal(maskBufferCount(masks.slice(0, 36)), 1);
  assert.equal(maskBufferCount(masks.slice(0, 37)), 2);
  assert.equal(maskBufferCount(masks.slice(0, 64)), 2);
  assert.equal(maskBufferCount(masks), 3);
});
