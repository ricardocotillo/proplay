import {onDocumentWritten} from 'firebase-functions/v2/firestore';
import {onCall, HttpsError} from 'firebase-functions/v2/https';
import {getFirestore, FieldValue, Firestore} from 'firebase-admin/firestore';
import {
  albumIdOf, chooseCover, coverRequestError, eventIdOf, LOOSE_ALBUM,
} from './galleryPolicy';
import {isId} from './ids';

/**
 * Rebuilds the summary of one album (`groups/{g}/albums/{a}`) from its photos:
 * count, cover, title and date. It recounts instead of incrementing, so a
 * retried trigger cannot double count, and the album is deleted when its last
 * photo goes. A cover chosen by an organizer survives until that photo is
 * deleted. Title and date follow the event while it exists; if it is gone the
 * album keeps what it had. The reads and the write run in one transaction, so
 * two syncs of the same album are serialized and the last one sees every photo.
 */
export async function syncAlbum(db: Firestore, groupId: string, albumId: string): Promise<void> {
  const photos = db.collection(`groups/${groupId}/photos`);
  const eventId = eventIdOf(albumId);
  const inAlbum = photos.where('eventId', '==', eventId);
  const albumRef = db.doc(`groups/${groupId}/albums/${albumId}`);
  const event = eventId ? await db.doc(`liveSessions/${eventId}`).get() : null;

  await db.runTransaction(async (tx) => {
    const count = (await tx.get(inAlbum.count())).data().count;
    if (count === 0) {
      tx.delete(albumRef);
      return;
    }

    const album = await tx.get(albumRef);
    const newest = await tx.get(inAlbum.orderBy('createdAt', 'desc').limit(1));
    const currentId: string | null = album.get('coverPhotoId') ?? null;
    const current = currentId ? await tx.get(photos.doc(currentId)) : null;
    const newestDoc = newest.docs[0];
    const coverId = chooseCover(currentId, current?.exists === true, newestDoc?.id ?? null);
    const coverUrl = coverId !== null && coverId === currentId && current?.exists
      ? current.get('url')
      : newestDoc?.get('url');

    const summary: Record<string, unknown> = {
      eventId,
      photoCount: count,
      coverPhotoId: coverId,
      coverUrl: coverUrl ?? null,
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (!eventId) {
      summary.title = 'Sin evento';
      summary.eventDate = null;
    } else if (event?.exists) {
      summary.title = event.get('title') ?? 'Evento';
      summary.eventDate = event.get('eventDate') ?? null;
    } else if (!album.exists) {
      summary.title = 'Evento';
      summary.eventDate = null;
    }
    tx.set(albumRef, summary, {merge: true});
  });
}

// Trigger region must match the Firestore database location.
export const onGalleryPhotoWritten = onDocumentWritten(
  {document: 'groups/{groupId}/photos/{photoId}', region: 'southamerica-east1'},
  async (event) => {
    // Photos are immutable (rules forbid update), so before and after agree on the album.
    const data = (event.data?.after?.exists ? event.data.after : event.data?.before)?.data();
    if (!data) return;
    await syncAlbum(getFirestore(), event.params.groupId, albumIdOf(data.eventId));
  },
);

/**
 * An owner or admin picks which photo of an album is its cover. The photo must
 * belong to that album. Clients cannot write `albums`, so this is the only way.
 */
export const setAlbumCover = onCall(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Debes iniciar sesión.');
  const {groupId, albumId, photoId} = request.data ?? {};
  const validIds = isId(groupId) && isId(albumId) && isId(photoId);

  const db = getFirestore();
  let role: unknown;
  let albumExists = false;
  let photo: Record<string, unknown> | undefined;
  if (validIds) {
    const [member, album, photoSnap] = await Promise.all([
      db.doc(`groups/${groupId}/members/${request.auth.uid}`).get(),
      db.doc(`groups/${groupId}/albums/${albumId}`).get(),
      db.doc(`groups/${groupId}/photos/${photoId}`).get(),
    ]);
    role = member.get('role');
    albumExists = album.exists;
    photo = photoSnap.data();
  }

  const error = coverRequestError({validIds, role, albumExists, photo, albumId: albumId ?? LOOSE_ALBUM});
  if (error) throw new HttpsError(error.code, error.message);

  await db.doc(`groups/${groupId}/albums/${albumId}`).update({
    coverPhotoId: photoId,
    coverUrl: photo!.url ?? null,
    updatedAt: FieldValue.serverTimestamp(),
  });
  return {};
});
