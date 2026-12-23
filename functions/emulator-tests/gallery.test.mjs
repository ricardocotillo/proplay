// Emulator test: gallery album summaries (syncAlbum) and the setAlbumCover callable.
// Run: npm run test:emulator (from functions/).
import {createRequire} from 'node:module';
import assert from 'node:assert/strict';
import {fileURLToPath} from 'node:url';

const FN = fileURLToPath(new URL('..', import.meta.url)).replace(/\/$/, '');
const req = createRequire(FN + '/package.json');
const {initializeApp} = req('firebase-admin/app');
const {getFirestore, Timestamp} = req('firebase-admin/firestore');
initializeApp({projectId: 'demo-proplay'});
const db = getFirestore();
const {syncAlbum, setAlbumCover} = req(FN + '/lib/gallery.js');

const T0 = Date.now() - 24 * 3600e3;
let n = 0;
const results = [];

/** A fresh group with an owner, an admin and a plain member. */
async function seedGroup() {
  const g = `gal${++n}`;
  await db.doc(`groups/${g}`).set({name: 'G'});
  await db.doc(`groups/${g}/members/owner`).set({role: 'owner'});
  await db.doc(`groups/${g}/members/admin`).set({role: 'admin'});
  await db.doc(`groups/${g}/members/mem`).set({role: 'member'});
  return g;
}
const seedEvent = (id, g, over = {}) => db.doc(`liveSessions/${id}`).set({
  groupId: g, title: 'Pichanga', eventDate: Timestamp.fromMillis(T0), ...over,
});
/** `ms` orders photos: a bigger value is newer. */
const addPhoto = (g, id, eventId, ms) => db.doc(`groups/${g}/photos/${id}`).set({
  url: `http://x/${id}.jpg`, storagePath: `group_gallery/${g}/${id}.jpg`, uploadedBy: 'mem',
  eventId, createdAt: Timestamp.fromMillis(T0 + ms),
});
const album = async (g, a) => { const s = await db.doc(`groups/${g}/albums/${a}`).get(); return s.exists ? s.data() : null; };
const call = (uid, data) => setAlbumCover.run({
  auth: uid ? {uid, token: {}} : undefined, data, rawRequest: {}, acceptsStreaming: false,
});
const rejects = async (p, code) => {
  try { await p; } catch (e) { assert.equal(e.code, code, `code ${e.code}: ${e.message}`); return; }
  assert.fail('expected rejection ' + code);
};

async function t(name, fn) {
  try { await fn(); results.push([name, true]); console.log('PASS', name); }
  catch (e) { results.push([name, false]); console.log('FAIL', name, '\n   ', e.message); }
}

await t('first photo creates the album: title and date from the event, itself as cover, count 1', async () => {
  const g = await seedGroup();
  await seedEvent('ev1', g);
  await addPhoto(g, 'p1', 'ev1', 1);
  await syncAlbum(db, g, 'ev1');
  const a = await album(g, 'ev1');
  assert.equal(a.eventId, 'ev1');
  assert.equal(a.title, 'Pichanga');
  assert.equal(a.eventDate.toMillis(), T0);
  assert.equal(a.photoCount, 1);
  assert.equal(a.coverPhotoId, 'p1');
  assert.equal(a.coverUrl, 'http://x/p1.jpg');
});

await t('a second photo raises the count and keeps the cover', async () => {
  const g = await seedGroup();
  await seedEvent('ev1', g);
  await addPhoto(g, 'p1', 'ev1', 1);
  await syncAlbum(db, g, 'ev1');
  await addPhoto(g, 'p2', 'ev1', 2);
  await syncAlbum(db, g, 'ev1');
  const a = await album(g, 'ev1');
  assert.equal(a.photoCount, 2);
  assert.equal(a.coverPhotoId, 'p1');
});

await t('a repeated delivery leaves the album unchanged', async () => {
  const g = await seedGroup();
  await addPhoto(g, 'p1', null, 1);
  await addPhoto(g, 'p2', null, 2);
  await syncAlbum(db, g, 'loose');
  await syncAlbum(db, g, 'loose');
  await syncAlbum(db, g, 'loose');
  assert.equal((await album(g, 'loose')).photoCount, 2);
});

await t('loose photos: title "Sin evento", no date, newest photo is the first cover', async () => {
  const g = await seedGroup();
  await addPhoto(g, 'p1', null, 1);
  await addPhoto(g, 'p2', null, 2);
  await syncAlbum(db, g, 'loose');
  const a = await album(g, 'loose');
  assert.equal(a.title, 'Sin evento');
  assert.equal(a.eventDate, null);
  assert.equal(a.eventId, null);
  assert.equal(a.coverPhotoId, 'p2');
});

await t('photos of other albums are not counted', async () => {
  const g = await seedGroup();
  await seedEvent('ev1', g);
  await addPhoto(g, 'p1', 'ev1', 1);
  await addPhoto(g, 'p2', null, 2);
  await syncAlbum(db, g, 'ev1');
  await syncAlbum(db, g, 'loose');
  assert.equal((await album(g, 'ev1')).photoCount, 1);
  assert.equal((await album(g, 'loose')).photoCount, 1);
});

await t('deleting the cover photo moves the cover to the newest remaining', async () => {
  const g = await seedGroup();
  await addPhoto(g, 'p1', null, 1);
  await syncAlbum(db, g, 'loose');
  await addPhoto(g, 'p2', null, 2);
  await addPhoto(g, 'p3', null, 3);
  await syncAlbum(db, g, 'loose');
  assert.equal((await album(g, 'loose')).coverPhotoId, 'p1');
  await db.doc(`groups/${g}/photos/p1`).delete();
  await syncAlbum(db, g, 'loose');
  const a = await album(g, 'loose');
  assert.equal(a.photoCount, 2);
  assert.equal(a.coverPhotoId, 'p3');
  assert.equal(a.coverUrl, 'http://x/p3.jpg');
});

await t('deleting the last photo deletes the album', async () => {
  const g = await seedGroup();
  await addPhoto(g, 'p1', null, 1);
  await syncAlbum(db, g, 'loose');
  await db.doc(`groups/${g}/photos/p1`).delete();
  await syncAlbum(db, g, 'loose');
  assert.equal(await album(g, 'loose'), null);
});

await t('syncAlbum on an album with no photos is a no-op', async () => {
  const g = await seedGroup();
  await syncAlbum(db, g, 'ghost');
  assert.equal(await album(g, 'ghost'), null);
});

await t('an event that no longer exists falls back to the title "Evento"', async () => {
  const g = await seedGroup();
  await addPhoto(g, 'p1', 'gone', 1);
  await syncAlbum(db, g, 'gone');
  const a = await album(g, 'gone');
  assert.equal(a.title, 'Evento');
  assert.equal(a.eventDate, null);
});

await t('a renamed event refreshes the album title and date', async () => {
  const g = await seedGroup();
  await seedEvent('ev1', g);
  await addPhoto(g, 'p1', 'ev1', 1);
  await syncAlbum(db, g, 'ev1');
  await db.doc('liveSessions/ev1').update({title: 'Pichanga del jueves', eventDate: Timestamp.fromMillis(T0 + 3600e3)});
  await addPhoto(g, 'p2', 'ev1', 2);
  await syncAlbum(db, g, 'ev1');
  const a = await album(g, 'ev1');
  assert.equal(a.title, 'Pichanga del jueves');
  assert.equal(a.eventDate.toMillis(), T0 + 3600e3);
});

await t('a deleted event leaves the album with the title and date it had', async () => {
  const g = await seedGroup();
  await seedEvent('ev1', g);
  await addPhoto(g, 'p1', 'ev1', 1);
  await syncAlbum(db, g, 'ev1');
  await db.doc('liveSessions/ev1').delete();
  await addPhoto(g, 'p2', 'ev1', 2);
  await syncAlbum(db, g, 'ev1');
  const a = await album(g, 'ev1');
  assert.equal(a.photoCount, 2);
  assert.equal(a.title, 'Pichanga');
  assert.equal(a.eventDate.toMillis(), T0);
});

await t('concurrent photo writes and syncs end with the right count', async () => {
  const g = await seedGroup();
  await seedEvent('ev1', g);
  await Promise.all(Array.from({length: 8}, async (_, i) => {
    await addPhoto(g, `c${i}`, 'ev1', i + 1);
    await syncAlbum(db, g, 'ev1');
  }));
  await syncAlbum(db, g, 'ev1');
  assert.equal((await album(g, 'ev1')).photoCount, 8);
});

await t('setAlbumCover: owner and admin can pick a photo of the album', async () => {
  const g = await seedGroup();
  await seedEvent('ev1', g);
  await addPhoto(g, 'p1', 'ev1', 1);
  await addPhoto(g, 'p2', 'ev1', 2);
  await syncAlbum(db, g, 'ev1');
  await call('owner', {groupId: g, albumId: 'ev1', photoId: 'p2'});
  assert.equal((await album(g, 'ev1')).coverPhotoId, 'p2');
  assert.equal((await album(g, 'ev1')).coverUrl, 'http://x/p2.jpg');
  await call('admin', {groupId: g, albumId: 'ev1', photoId: 'p1'});
  assert.equal((await album(g, 'ev1')).coverPhotoId, 'p1');
});

await t('setAlbumCover works for the loose album', async () => {
  const g = await seedGroup();
  await addPhoto(g, 'p1', null, 1);
  await addPhoto(g, 'p2', null, 2);
  await syncAlbum(db, g, 'loose');
  await call('owner', {groupId: g, albumId: 'loose', photoId: 'p1'});
  assert.equal((await album(g, 'loose')).coverPhotoId, 'p1');
});

await t('setAlbumCover: a plain member, a stranger and a guest are refused', async () => {
  const g = await seedGroup();
  await addPhoto(g, 'p1', null, 1);
  await syncAlbum(db, g, 'loose');
  const data = {groupId: g, albumId: 'loose', photoId: 'p1'};
  await rejects(call('mem', data), 'permission-denied');
  await rejects(call('stranger', data), 'permission-denied');
  await rejects(call(null, data), 'unauthenticated');
});

await t('setAlbumCover: a photo of another album, a missing photo and a missing album are refused', async () => {
  const g = await seedGroup();
  await seedEvent('ev1', g);
  await addPhoto(g, 'p1', 'ev1', 1);
  await addPhoto(g, 'p2', null, 2);
  await syncAlbum(db, g, 'ev1');
  await syncAlbum(db, g, 'loose');
  await rejects(call('owner', {groupId: g, albumId: 'ev1', photoId: 'p2'}), 'failed-precondition');
  await rejects(call('owner', {groupId: g, albumId: 'ev1', photoId: 'nope'}), 'failed-precondition');
  await rejects(call('owner', {groupId: g, albumId: 'nope', photoId: 'p1'}), 'not-found');
});

await t('setAlbumCover: invalid arguments', async () => {
  const g = await seedGroup();
  await rejects(call('owner', {groupId: g, albumId: 'loose'}), 'invalid-argument');
  await rejects(call('owner', {groupId: 'a/b', albumId: 'loose', photoId: 'p1'}), 'invalid-argument');
  await rejects(call('owner', undefined), 'invalid-argument');
});

await t('a manual cover survives a later upload, and moves only when its photo is deleted', async () => {
  const g = await seedGroup();
  await addPhoto(g, 'p1', null, 1);
  await addPhoto(g, 'p2', null, 2);
  await syncAlbum(db, g, 'loose');
  await call('owner', {groupId: g, albumId: 'loose', photoId: 'p1'});
  await addPhoto(g, 'p3', null, 3);
  await syncAlbum(db, g, 'loose');
  assert.equal((await album(g, 'loose')).coverPhotoId, 'p1');
  await db.doc(`groups/${g}/photos/p1`).delete();
  await syncAlbum(db, g, 'loose');
  assert.equal((await album(g, 'loose')).coverPhotoId, 'p3');
});

const failed = results.filter((r) => !r[1]).length;
console.log(`\ngallery: ${results.length - failed}/${results.length} passed`);
process.exit(failed ? 1 : 0);
