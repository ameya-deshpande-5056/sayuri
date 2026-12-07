import 'package:flutter/material.dart';
import 'package:flutter_chrome_cast/entities.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/cast_controller.dart';

/// The cast entry point in the now-playing screen.
///
/// Tapping it opens the receiver picker, or the remote controls while connected,
/// and every remote command is sent through [castControllerProvider].
class CastButton extends ConsumerWidget {
  const CastButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cast = ref.watch(castControllerProvider);
    if (!ref.read(castControllerProvider.notifier).isSupported) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: cast.connected == null ? 'Cast' : 'Casting',
      icon: Icon(
        cast.connected == null
            ? Icons.cast_rounded
            : Icons.cast_connected_rounded,
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => const _CastSheet(),
      ),
    );
  }
}

class _CastSheet extends ConsumerWidget {
  const _CastSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cast = ref.watch(castControllerProvider);
    final controller = ref.read(castControllerProvider.notifier);
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            cast.connected == null ? 'Cast to a device' : 'Casting',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (cast.connected != null) ...[
            ListTile(
              leading: const Icon(Icons.cast_connected_rounded),
              title: Text(cast.connected!.friendlyName),
              subtitle: Text(cast.remotePlaying ? 'Playing' : 'Paused'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: cast.remotePlaying ? 'Pause' : 'Play',
                    onPressed: controller.toggle,
                    icon: Icon(
                      cast.remotePlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Disconnect',
                    onPressed: controller.disconnect,
                    icon: const Icon(Icons.cast_rounded),
                  ),
                ],
              ),
            ),
            const Divider(),
          ],
          if (cast.devices.isEmpty)
            const ListTile(
              leading: Icon(Icons.search_rounded),
              title: Text('No Cast devices found'),
              subtitle: Text('Connect both devices to the same Wi-Fi network.'),
            ),
          for (final GoogleCastDevice device in cast.devices)
            ListTile(
              leading: const Icon(Icons.tv_rounded),
              title: Text(device.friendlyName),
              subtitle: Text(device.modelName ?? device.category),
              onTap: () => controller.connect(device),
            ),
          if (cast.error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                cast.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
        ],
        ),
      ),
    );
  }
}
