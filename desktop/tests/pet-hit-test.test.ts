import { test } from 'node:test';
import assert from 'node:assert/strict';
import { alphaHit, rectHit } from '../src/renderer/src/companion/pet-hit-test.ts';

test('only visible character pixels intercept; transparent holes and outside pass through', () => {
  const pixels = new Uint8ClampedArray(4 * 4);
  pixels[3] = 255;
  pixels[15] = 128;
  const mask = { width: 2, height: 2, pixels };
  const rect = { left: 100, top: 200, width: 80, height: 160 };
  assert.equal(alphaHit(mask, rect, 110, 210), true);
  assert.equal(alphaHit(mask, rect, 170, 210), false);
  assert.equal(alphaHit(mask, rect, 110, 340), false);
  assert.equal(alphaHit(mask, rect, 170, 340), true);
  assert.equal(alphaHit(mask, rect, 180, 340), false);
  assert.equal(alphaHit(mask, rect, 110, 360), false);
  assert.equal(alphaHit(mask, rect, 99, 210), false);
  assert.equal(alphaHit(null, rect, 110, 210), false);
  assert.equal(alphaHit(mask, rect, NaN, 210), false);
});

test('expanded chat rectangle remains interactive; zero-sized hidden panel does not', () => {
  assert.equal(rectHit({ left: 8, top: 400, width: 364, height: 200 }, 10, 450), true);
  assert.equal(rectHit({ left: 8, top: 400, width: 364, height: 200 }, 10, 100), false);
  assert.equal(rectHit({ left: 0, top: 0, width: 0, height: 0 }, 0, 0), false);
});
