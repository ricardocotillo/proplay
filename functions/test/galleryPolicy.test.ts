import {test} from 'node:test';
import assert from 'node:assert/strict';
import {
  albumIdOf, canSetCover, chooseCover, coverRequestError, eventIdOf, LOOSE_ALBUM,
} from '../src/galleryPolicy';

test('albumIdOf: event id, or loose when there is none', () => {
  assert.equal(albumIdOf('e1'), 'e1');
  assert.equal(albumIdOf(null), LOOSE_ALBUM);
  assert.equal(albumIdOf(undefined), LOOSE_ALBUM);
  assert.equal(albumIdOf(''), LOOSE_ALBUM);
  assert.equal(albumIdOf(42), LOOSE_ALBUM);
});

test('eventIdOf is the inverse of albumIdOf', () => {
  assert.equal(eventIdOf(LOOSE_ALBUM), null);
  assert.equal(eventIdOf('e1'), 'e1');
});

test('canSetCover: only owner and admin', () => {
  assert.equal(canSetCover('owner'), true);
  assert.equal(canSetCover('admin'), true);
  assert.equal(canSetCover('member'), false);
  assert.equal(canSetCover(undefined), false);
});

test('chooseCover keeps a cover whose photo still exists', () => {
  assert.equal(chooseCover('p1', true, 'p9'), 'p1');
});

test('chooseCover falls back to the newest photo when the cover is gone or unset', () => {
  assert.equal(chooseCover('p1', false, 'p9'), 'p9');
  assert.equal(chooseCover(null, false, 'p9'), 'p9');
  assert.equal(chooseCover(null, true, 'p9'), 'p9');
});

test('chooseCover is null when there are no photos', () => {
  assert.equal(chooseCover(null, false, null), null);
  assert.equal(chooseCover('p1', false, null), null);
});

const ok = {validIds: true, role: 'admin', albumExists: true, photo: {eventId: 'e1'}, albumId: 'e1'};

test('coverRequestError: valid request passes', () => {
  assert.equal(coverRequestError(ok), null);
  assert.equal(coverRequestError({...ok, photo: {eventId: null}, albumId: LOOSE_ALBUM}), null);
});

test('coverRequestError: bad ids', () => {
  assert.equal(coverRequestError({...ok, validIds: false})?.code, 'invalid-argument');
});

test('coverRequestError: a plain member is refused', () => {
  assert.equal(coverRequestError({...ok, role: 'member'})?.code, 'permission-denied');
  assert.equal(coverRequestError({...ok, role: undefined})?.code, 'permission-denied');
});

test('coverRequestError: missing album', () => {
  assert.equal(coverRequestError({...ok, albumExists: false})?.code, 'not-found');
});

test('coverRequestError: missing photo or photo of another album', () => {
  assert.equal(coverRequestError({...ok, photo: undefined})?.code, 'failed-precondition');
  assert.equal(coverRequestError({...ok, photo: {eventId: 'e2'}})?.code, 'failed-precondition');
  assert.equal(coverRequestError({...ok, photo: {eventId: null}})?.code, 'failed-precondition');
});
