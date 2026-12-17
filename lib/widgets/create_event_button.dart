import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:proplay/utils/app_paths.dart';
import 'package:proplay/utils/auth_helper.dart';
import 'package:proplay/utils/feed_refresh.dart';
import 'package:proplay/utils/manage_event.dart';

/// "Crear evento" entry point, visible only to who may create an open event
/// ([canCreateOpenEvent]). Asks whether the event is open or in a group.
class CreateEventButton extends StatelessWidget {
  const CreateEventButton({super.key, this.compact = false});

  /// Icon only (mobile app bars).
  final bool compact;

  Future<void> _choose(BuildContext context) async {
    final router = GoRouter.of(context);
    final open = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.public),
              title: const Text('Evento abierto'),
              subtitle: const Text('Público, sin grupo'),
              onTap: () => Navigator.of(sheet).pop(true),
            ),
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: const Text('En uno de mis grupos'),
              onTap: () => Navigator.of(sheet).pop(false),
            ),
          ],
        ),
      ),
    );
    if (open == null) return;
    if (open) {
      final created = await router.push<bool>(createEventPath());
      if (created == true) {
        // mirrorPublicEvent projects the new event a moment after the write:
        // reload twice, in case the first try is early.
        for (final seconds in const [2, 6]) {
          Future.delayed(
            Duration(seconds: seconds),
            () => feedRefresh.value++,
          );
        }
      }
    } else {
      router.go('/groups');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!canCreateOpenEvent(superUser: context.watchUser?.superUser == true)) {
      return const SizedBox.shrink();
    }
    return compact
        ? IconButton(
            tooltip: 'Crear evento',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => _choose(context),
          )
        : FilledButton.icon(
            onPressed: () => _choose(context),
            icon: const Icon(Icons.add),
            label: const Text('Crear evento'),
          );
  }
}
