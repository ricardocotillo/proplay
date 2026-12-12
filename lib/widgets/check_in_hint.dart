import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:proplay/theme/app_colors.dart';
import 'package:proplay/utils/check_in_window.dart';

/// Hint (not a lock: the server decides) shown while the check-in window is
/// closed by this device's clock. Rebuilds itself when the window opens.
class CheckInHint extends StatefulWidget {
  final DateTime eventDate;

  /// Clock source; tests inject their own.
  final DateTime Function() now;

  const CheckInHint({
    super.key,
    required this.eventDate,
    this.now = DateTime.now,
  });

  @override
  State<CheckInHint> createState() => _CheckInHintState();
}

class _CheckInHintState extends State<CheckInHint> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final wait = checkInOpensAt(widget.eventDate).difference(widget.now());
    if (!wait.isNegative) {
      _timer = Timer(wait, () {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (canCheckInNow(widget.eventDate, widget.now())) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(checkInClosedMessage(widget.eventDate))),
        ],
      ),
    );
  }
}
