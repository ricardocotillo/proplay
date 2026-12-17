import 'package:material_ui/material_ui.dart';
import 'package:proplay/theme/app_colors.dart';
import 'package:proplay/utils/auth_helper.dart';
import 'package:proplay/utils/manage_event.dart';
import 'package:proplay/widgets/create_event_button.dart';

/// Closed for the rest of the app session (no storage: it comes back on the
/// next launch).
final ValueNotifier<bool> _dismissed = ValueNotifier<bool>(false);

/// Shows the card again (tests share this state across the whole file).
@visibleForTesting
void resetOrganizerCtaCard() => _dismissed.value = false;

/// Card on Explorar telling a verified organizer they can publish an event
/// without a group. Hidden for everyone else.
class OrganizerCtaCard extends StatelessWidget {
  const OrganizerCtaCard({super.key});

  @override
  Widget build(BuildContext context) {
    if (!canCreateOpenEvent(superUser: context.watchUser?.superUser == true)) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<bool>(
      valueListenable: _dismissed,
      builder: (context, dismissed, _) {
        if (dismissed) return const SizedBox.shrink();
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.add_circle_outline,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '¿Organizas partidos?',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Crea tu evento en un minuto, sin necesidad de un grupo.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: () => showCreateEventChooser(context),
                        child: const Text('Crear evento'),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  icon: const Icon(Icons.close),
                  onPressed: () => _dismissed.value = true,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
