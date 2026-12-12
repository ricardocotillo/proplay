import {test} from 'node:test';
import assert from 'node:assert/strict';
import {CHECK_IN_LEAD_MS, canCheckIn, checkInOpensAtMs} from '../src/checkInPolicy';

const EVENT = Date.UTC(2026, 10, 26, 20);

test('check-in opens 15 min before the start', () => {
  const opens = EVENT - 15 * 60_000; // literal on purpose: guards the constant
  assert.equal(CHECK_IN_LEAD_MS, 15 * 60_000);
  assert.equal(checkInOpensAtMs(EVENT), opens);
  assert.equal(canCheckIn(EVENT, opens), true);
  assert.equal(canCheckIn(EVENT, opens - 1), false);
});

test('check-in has no upper limit', () => {
  assert.equal(canCheckIn(EVENT, EVENT), true);
  assert.equal(canCheckIn(EVENT, EVENT + 30 * 24 * 3600_000), true);
});
