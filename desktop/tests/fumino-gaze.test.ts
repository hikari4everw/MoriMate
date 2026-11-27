import assert from 'node:assert/strict';
import { test } from 'node:test';
import { easeGaze, gazeTarget, viewportMapping } from '../src/renderer/src/companion/fumino-gaze.ts';

test('eyes follow a nearby pointer and settle to neutral beyond the radius', () => {
  const eyes = { x: -200, y: 100 };
  const near = gazeTarget({ x: -130, y: 60 }, eyes, 180);
  assert.ok(near.x > 0 && near.x <= .45 && near.y > 0 && near.y <= .30);
  const far = gazeTarget({ x: 100, y: 100 }, eyes, 180);
  const settled = easeGaze(near, far, 500);
  assert.ok(Math.hypot(settled.x, settled.y) < .01);
  assert.ok(Math.abs(easeGaze(easeGaze(near, far, 250), far, 250).x - settled.x) < 1e-12);
});

test('calibrated zoom and toolbar follow a window onto a negative-origin display', () => {
  const frame = {screenX: 30, screenY: 50, outerWidth: 1000, innerWidth: 800, outerHeight: 700, innerHeight: 480};
  const map = viewportMapping(frame, {screenX: 155, screenY: 200, clientX: 100, clientY: 40} as MouseEvent);
  assert.deepEqual(map({x: -1125, y: 200}, {...frame, screenX: -1250}), {x: 100, y: 40});
});
