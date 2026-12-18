/** Id of the album that holds the photos with no event. */
export const LOOSE_ALBUM = 'loose';

/** Album a photo belongs to: its event id, or the loose album. */
export const albumIdOf = (eventId: unknown): string =>
  typeof eventId === 'string' && eventId !== '' ? eventId : LOOSE_ALBUM;

/** The `eventId` stored in the photos of an album (null for the loose album). */
export const eventIdOf = (albumId: string): string | null =>
  albumId === LOOSE_ALBUM ? null : albumId;

/** Who may choose an album's cover. Keep in sync with lib/utils/gallery_permissions.dart. */
export const canSetCover = (role: unknown): boolean => role === 'owner' || role === 'admin';

/**
 * The cover after a photo changes: keep the current one while its photo still
 * exists (a manual choice survives later uploads), else the newest photo, else none.
 */
export const chooseCover = (
  currentCoverId: string | null,
  currentCoverExists: boolean,
  newestId: string | null,
): string | null => {
  if (currentCoverId && currentCoverExists) return currentCoverId;
  return newestId;
};

export type CoverError = {
  code: 'invalid-argument' | 'permission-denied' | 'not-found' | 'failed-precondition';
  message: string;
};

/** Why `setAlbumCover` must refuse, or null when it may proceed. */
export const coverRequestError = (p: {
  validIds: boolean;
  role: unknown;
  albumExists: boolean;
  photo: Record<string, unknown> | undefined;
  albumId: string;
}): CoverError | null => {
  if (!p.validIds) return {code: 'invalid-argument', message: 'Datos inválidos.'};
  if (!canSetCover(p.role)) {
    return {
      code: 'permission-denied',
      message: 'Solo el dueño o un administrador puede cambiar la portada.',
    };
  }
  if (!p.albumExists) return {code: 'not-found', message: 'No encontramos este álbum.'};
  if (!p.photo || albumIdOf(p.photo.eventId) !== p.albumId) {
    return {code: 'failed-precondition', message: 'Esa foto no pertenece a este álbum.'};
  }
  return null;
};
