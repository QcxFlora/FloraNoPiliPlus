import 'dart:async';

import 'package:PiliPlus/utils/storage.dart';

/// Stable IDs rather than tab indices, which can change when tabs are reordered
/// or when the live API returns a different list of categories.
abstract final class TvBrowseMemory {
  static const _key = 'flora.tvBrowse.v1';
  static const history = 'history';
  static const subscriptions = 'subscriptions';
  static const later = 'later';
  static const favorites = 'favorites';

  static Map<dynamic, dynamic> get _current {
    final value = GStorage.localCache.get(_key);
    return value is Map ? value : const {};
  }

  static String? get section => switch (_current['section']) {
    final String id => id,
    _ => null,
  };

  static Map<dynamic, dynamic> get _tabs => switch (_current['tabs']) {
    final Map tabs => tabs,
    _ => const {},
  };

  static String? readTab(String section) => switch (_tabs[section]) {
    final String id => id,
    _ => null,
  };

  static void selectSection(String id) {
    if (section == id) return;
    _save({'section': id, 'tabs': _tabs});
  }

  static void selectTab(String section, String id) {
    if (readTab(section) == id) return;
    _save({
      'section': TvBrowseMemory.section ?? section,
      'tabs': {..._tabs, section: id},
    });
  }

  static void _save(Map<String, Object?> state) {
    // Hive updates the in-process value immediately, even while writing to disk.
    // Failure to save a bookmark must not interrupt TV navigation.
    unawaited(GStorage.localCache.put(_key, state).catchError((Object _) {}));
  }
}
