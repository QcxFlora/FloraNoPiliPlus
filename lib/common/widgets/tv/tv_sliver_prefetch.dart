import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Early data paging for TV feeds that still use a regular sliver.
/// Does not inflate the viewport's image cache or change its layout.
class TvSliverPrefetch {
  TvSliverPrefetch({this.leadItems = 18});

  final int leadItems;
  Object? _lastItems;
  int _lastCount = 0;
  bool _busy = false;
  final Stopwatch _sinceRequest = Stopwatch();

  void observe(
    BuildContext context,
    List<Object?> items,
    int index, {
    required bool Function() canLoad,
    required Future<void> Function() load,
  }) {
    if (_busy || !canLoad() || !TickerMode.of(context)) return;
    final count = items.length;
    // After a failed/empty attempt, permit another visit to the tail without
    // allowing an idle, visible last card to keep retrying.
    if (index < count - leadItems) {
      if (index < count - leadItems * 2 &&
          _sinceRequest.elapsed >= const Duration(seconds: 1)) {
        _lastItems = null;
      }
      return;
    }
    if (identical(_lastItems, items) && _lastCount == count) return;
    _busy = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted ||
          !TickerMode.of(context) ||
          ModalRoute.isCurrentOf(context) == false ||
          !canLoad() ||
          items.length != count) {
        _busy = false;
        return;
      }
      unawaited(_request(items, count, load));
    });
  }

  Future<void> _request(
    Object items,
    int count,
    Future<void> Function() load,
  ) async {
    _lastItems = items;
    _lastCount = count;
    _sinceRequest
      ..reset()
      ..start();
    try {
      await load();
    } catch (error) {
      if (kDebugMode) debugPrint('TV sliver pagination: $error');
    } finally {
      _busy = false;
    }
  }
}
