import {setGlobalOptions} from 'firebase-functions/v2';
import {initializeApp} from 'firebase-admin/app';

initializeApp();
setGlobalOptions({region: 'southamerica-east1', maxInstances: 10});

export {cancelParticipation} from './cancelParticipation';
export {changeDocument} from './changeDocument';
export {joinSession} from './joinSession';
export {mirrorPublicEvent} from './publicEvents';
export {eventPage} from './eventPage';
export {cancelEvent, checkInPlayer, removePlayer} from './organizer';
export {reviewCreditPurchase} from './reviewCreditPurchase';
export {claimDeviceToken, notifyCreditApproved, sendReminders} from './reminders';
export {expireWaitlistOffers, joinWaitlist, leaveWaitlist} from './waitlistCallables';
export {autoCancelUnderfilled} from './minPlayers';
export {forgiveOnScan, recordAttendance} from './attendance';
export {onGalleryPhotoWritten, setAlbumCover} from './gallery';
