import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:proplay/utils/ticket_url_builder.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// App bar action: share a public event by WhatsApp, Facebook, the system sheet or a copied link.
class ShareEventButton extends StatelessWidget {
  final String eventId;
  final String title;

  const ShareEventButton({
    super.key,
    required this.eventId,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Compartir',
      icon: const Icon(Icons.share_outlined),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.chat_outlined),
                title: const Text('Compartir por WhatsApp'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  launchUrl(
                    whatsappShareUri(title, eventId),
                    mode: LaunchMode.externalApplication,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.facebook),
                title: const Text('Compartir en Facebook'),
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(sheetContext);
                  try {
                    await launchUrl(
                      facebookShareUri(eventId),
                      mode: LaunchMode.externalApplication,
                    );
                  } catch (_) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('No se pudo abrir Facebook'),
                      ),
                    );
                  }
                },
              ),
              if (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)
                ListTile(
                  leading: const Icon(Icons.ios_share),
                  title: const Text('Más opciones…'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    SharePlus.instance.share(
                      ShareParams(text: '$title\n${eventShareUrl(eventId)}'),
                    );
                  },
                ),
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Copiar enlace'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Clipboard.setData(
                    ClipboardData(text: eventShareUrl(eventId)),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Enlace copiado')),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
