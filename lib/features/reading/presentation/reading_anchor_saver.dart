import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Registre du lecteur actif, pour flusher son ancre de lecture avant une
/// navigation déclenchée hors de l'écran (tap sur notification).
final readingAnchorSaverProvider = Provider<ReadingAnchorSaver>(
  (ref) => ReadingAnchorSaver(),
);

class ReadingAnchorSaver {
  VoidCallback? _save;

  void register(VoidCallback save) => _save = save;

  void unregister(VoidCallback save) {
    if (identical(_save, save)) _save = null;
  }

  void saveNow() => _save?.call();
}
