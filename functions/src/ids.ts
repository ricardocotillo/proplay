/** A Firestore document id taken from a request: a non-empty string with no path separator. */
export const isId = (v: unknown): v is string =>
  typeof v === 'string' && v.length > 0 && !v.includes('/');
