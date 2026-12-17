/// In-app URLs, so every screen links to the same path (deep links, shares,
/// `?from=` return targets).
String eventPath(String eventId) => '/events/$eventId';

/// A ticket id is `{sessionId}_{userId}`.
String ticketPath(String ticketId) => '/tickets/$ticketId';

/// Without a group (or an empty one): the open-event form.
String createEventPath([String? groupId]) =>
    (groupId == null || groupId.isEmpty)
    ? '/create-event'
    : '/group/$groupId/create-event';

String groupPath(String groupId) => '/group/$groupId';
