import 'dart:async';

import 'package:flutter/widgets.dart';

enum TvBrowseLevel { rail, header, content }

/// The selected tab/item and the currently focused item are different things:
/// arrows move focus; only OK commits a selection and advances this flow.
class TvBrowseFlow extends ChangeNotifier {
  TvBrowseLevel _level = TvBrowseLevel.rail;
  TvBrowseLevel get level => _level;
  final _scopes = <TvBrowseLevel, FocusScopeNode>{};
  int _request = 0;
  bool _needsFocus = false;
  Timer? _loadingRetry;
  bool _disposed = false;

  void attach(TvBrowseLevel level, FocusScopeNode node) {
    _scopes[level] = node;
    // For example, signing in replaces the logged-out favorites pane.
    // Only retry an outstanding/removed region, never steal focus from a
    // just-opened route or rerun selection after an incidental list rebuild.
    if (_needsFocus && _level == level) _scheduleFocus();
  }

  void detach(TvBrowseLevel level, FocusScopeNode node) {
    if (!identical(_scopes[level], node)) return;
    _scopes.remove(level);
    if (_level == level) _needsFocus = true;
  }

  void moveTo(TvBrowseLevel level) {
    _level = level;
    _needsFocus = true;
    notifyListeners();
    _scheduleFocus();
  }

  void _scheduleFocus() {
    final level = _level;
    _loadingRetry?.cancel();
    final request = ++_request;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isCurrent(request)) return;
      _needsFocus = _scopes[level] == null;
      if (!_focus(level) && level == .content) {
        // Network feeds may have no focusable content in the first frame.
        _loadingRetry = Timer.periodic(const Duration(milliseconds: 125), (
          timer,
        ) {
          final scope = _scopes[level];
          if (!_isCurrent(request) ||
              scope == null ||
              !scope.hasPrimaryFocus ||
              timer.tick >= 120 ||
              _focus(level)) {
            timer.cancel();
          }
        });
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _isCurrent(int request) => !_disposed && request == _request;

  bool _focus(TvBrowseLevel level) {
    final scope = _scopes[level];
    if (scope == null || scope.context == null || !scope.canRequestFocus) {
      return false;
    }
    if (ModalRoute.of(scope.context!)?.isCurrent == false) return false;
    FocusNode? target;
    for (final node in scope.traversalDescendants) {
      if (node is FocusScopeNode || node.context == null) continue;
      target ??= node;
      if (node is TvBrowseChoiceNode && node.selected) {
        target = node;
        break;
      }
    }
    if (target == null) {
      scope.requestScopeFocus();
      return false;
    }
    target.requestFocus();
    return true;
  }

  bool back() => switch (_level) {
    .content => _backTo(.header),
    .header => _backTo(.rail),
    .rail => false,
  };

  bool _backTo(TvBrowseLevel level) {
    moveTo(level);
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _loadingRetry?.cancel();
    super.dispose();
  }
}

/// The starting item when a region gets focus, not a directional shortcut.
class TvBrowseChoiceNode extends FocusNode {
  bool selected = false;
}

class TvBrowseRegion extends StatefulWidget {
  const TvBrowseRegion({
    super.key,
    required this.flow,
    required this.level,
    required this.child,
    this.active = true,
  });

  final TvBrowseFlow flow;
  final TvBrowseLevel level;
  final Widget child;
  final bool active;

  @override
  State<TvBrowseRegion> createState() => _TvBrowseRegionState();
}

class _TvBrowseRegionState extends State<TvBrowseRegion> {
  late final _focus = FocusScopeNode(debugLabel: 'TV ${widget.level.name}');

  @override
  void initState() {
    super.initState();
    if (widget.active) widget.flow.attach(widget.level, _focus);
  }

  @override
  void didUpdateWidget(TvBrowseRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active &&
        identical(oldWidget.flow, widget.flow) &&
        oldWidget.level == widget.level) {
      return;
    }
    oldWidget.flow.detach(oldWidget.level, _focus);
    if (widget.active) widget.flow.attach(widget.level, _focus);
  }

  @override
  void dispose() {
    widget.flow.detach(widget.level, _focus);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.flow,
    child: widget.child,
    builder: (context, child) => FocusScope(
      node: _focus,
      canRequestFocus: widget.active && widget.flow.level == widget.level,
      descendantsAreFocusable: widget.active && widget.flow.level == widget.level,
      child: child!,
    ),
  );
}
