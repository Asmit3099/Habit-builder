import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/native_bridge.dart';

/// Names and icons of the phone's apps, asked from Android when first shown.
class LockedApps {
  LockedApps._();

  /// Package to name, A to Z. Empty until [load] is done.
  static final names = ValueNotifier<Map<String, String>>(const {});

  /// Whether Android answered at least once.
  static bool loaded = false;

  static final Map<String, Future<Uint8List?>> _icons = {};

  /// Call when a page opens: apps come and go.
  static Future<void> load() async {
    final found = await NativeBridge.lockableApps();
    loaded = true;
    // A new map each time, so listeners also hear about an empty answer.
    names.value = found;
  }

  static Future<Uint8List?> icon(String package) => _icons[package] ??= NativeBridge.appIcon(package);

  @visibleForTesting
  static void reset() {
    names.value = const {};
    loaded = false;
    _icons.clear();
  }
}

class AppIcon extends StatelessWidget {
  const AppIcon(this.package, {super.key, this.size = 36});

  final String package;
  final double size;

  @override
  Widget build(BuildContext context) {
    final blank = Icon(Icons.android, size: size * 0.7, color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SizedBox.square(
      dimension: size,
      child: ExcludeSemantics(
        child: FutureBuilder(
          future: LockedApps.icon(package),
          builder: (_, icon) =>
              icon.data == null ? blank : Image.memory(icon.data!, gaplessPlayback: true, errorBuilder: (_, _, _) => blank),
        ),
      ),
    );
  }
}

/// "Instagram, YouTube and 2 more". Apps that are gone are counted, not named.
String appNames(List<String> packages, Map<String, String> names, {int show = 2}) {
  if (packages.isEmpty) return 'None yet';
  final known = [for (final p in packages) ?names[p]]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  if (known.isEmpty) return packages.length == 1 ? '1 app' : '${packages.length} apps';
  final shown = known.take(show).toList();
  final more = packages.length - shown.length;
  if (more > 0) return '${shown.join(', ')} and $more more';
  return shown.length == 1 ? shown.single : '${shown.take(shown.length - 1).join(', ')} and ${shown.last}';
}
