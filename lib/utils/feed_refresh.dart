import 'package:flutter/foundation.dart';

/// Bumped after an event is published, so a mounted public feed reloads.
/// The feed loads once; `publicEvents` is filled by a trigger a moment after
/// the write, so callers bump it after a short delay.
final ValueNotifier<int> feedRefresh = ValueNotifier<int>(0);
