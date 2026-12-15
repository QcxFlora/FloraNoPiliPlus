import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:PiliPlus/common/widgets/tv/tv_press_wrapper.dart';
import 'package:material_ui/material_ui.dart';

/// Shares the real search route with tabs inside the TV browse shell only.
class TvBrowseScope extends InheritedWidget {
  const TvBrowseScope({
    super.key,
    required super.child,
    this.onSearch,
    this.flow,
    this.active = true,
    this.savedTabId,
    this.onTabSelected,
  });

  final VoidCallback? onSearch;
  final TvBrowseFlow? flow;
  final bool active;
  final String? savedTabId;
  final ValueChanged<String>? onTabSelected;

  int initialTabIndex(List<String> ids, {int fallback = 0}) {
    final index = savedTabId == null ? -1 : ids.indexOf(savedTabId!);
    if (index >= 0) return index;
    return ids.isEmpty ? 0 : fallback.clamp(0, ids.length - 1).toInt();
  }

  static TvBrowseScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TvBrowseScope>();

  @override
  bool updateShouldNotify(TvBrowseScope oldWidget) =>
      oldWidget.onSearch != onSearch ||
      oldWidget.flow != flow ||
      oldWidget.active != active ||
      oldWidget.savedTabId != savedTabId ||
      oldWidget.onTabSelected != onTabSelected;
}

/// Separate traversal scopes for a page's header and its actual content.
class TvBrowsePane extends StatelessWidget {
  const TvBrowsePane({super.key, required this.header, required this.child});

  final Widget header;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      header,
      Expanded(child: TvBrowseContent(child: child)),
    ],
  );
}

/// Use this instead of [TvBrowsePane] inside a page that owns its Scaffold.
class TvBrowseContent extends StatelessWidget {
  const TvBrowseContent({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = TvBrowseScope.maybeOf(context);
    final flow = scope?.flow;
    if (flow == null) return child;
    return TvBrowseRegion(
      flow: flow,
      level: .content,
      active: scope!.active,
      child: child,
    );
  }
}

class TvBrowseBar extends StatefulWidget {
  const TvBrowseBar({
    super.key,
    this.title,
    this.tabs = const [],
    this.tabIds,
    this.selectedIndex = 0,
    this.onSelected,
    this.onReselected,
    this.canSelect,
    this.leading,
    this.actions,
  });

  static const double height = 56;
  static const double _searchWidth = 300;
  static const double _searchHeight = 34;
  static const double _searchLabelBreakpoint = 580;

  final String? title;
  final List<String> tabs;
  final List<String>? tabIds;
  // A negative index means the current selection is not in the visible list.
  final int selectedIndex;
  final ValueChanged<int>? onSelected;

  /// Long-pressing (OK held / touch / mouse / virtual long OK) the tab that is
  /// already confirmed. Supplies a refresh for the current page; a long press
  /// never descends into content or confirms another tab. Short presses only
  /// confirm and persist the stable ID and enter the content.
  final ValueChanged<int>? onReselected;

  final bool Function(int)? canSelect;
  final Widget? leading;
  final Widget? actions;

  @override
  State<TvBrowseBar> createState() => _TvBrowseBarState();
}

class _TvBrowseBarState extends State<TvBrowseBar> {
  /// Last confirmed tab. Focus movement previews a tab without confirming it;
  /// only OK / a click updates this and persists the stable ID.
  int? _confirmedIndex;
  int? _previewIndex;

  @override
  void initState() {
    super.initState();
    _confirmedIndex = widget.selectedIndex;
  }

  @override
  void didUpdateWidget(TvBrowseBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex == oldWidget.selectedIndex) return;
    if (_previewIndex == widget.selectedIndex) return;
    _confirmedIndex = widget.selectedIndex;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final scope = TvBrowseScope.maybeOf(context);
    final flow = scope?.flow;
    final search = scope?.onSearch;
    final title = widget.title;
    final tabs = widget.tabs;
    final selectedIndex = widget.selectedIndex;
    final onSelected = widget.onSelected;
    final onReselected = widget.onReselected;
    final canSelect = widget.canSelect;
    final leading = widget.leading;
    final actions = widget.actions;
    final showOverview = flow != null && tabs.isEmpty;
    final labels = showOverview ? [title ?? '总览'] : tabs;
    final selected = showOverview ? 0 : selectedIndex;
    final bar = Material(
      color: scheme.surface,
      child: SizedBox(
        height: TvBrowseBar.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: FloraTokens.line(scheme))),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showSearchLabel =
                  constraints.maxWidth >= TvBrowseBar._searchLabelBreakpoint;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: FloraTokens.sp3,
                ),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      leading,
                      const SizedBox(width: FloraTokens.sp1),
                    ],
                    Expanded(
                      child: labels.isEmpty
                          ? Text(
                              title ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: FloraTokens.fontContent,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            )
                          : _TabStrip(
                              key: ValueKey(title),
                              tabs: labels,
                              selectedIndex: selected,
                              onSelected: flow != null
                                  ? (index) {
                                      if (scope?.active != true ||
                                          canSelect?.call(index) == false) {
                                        return;
                                      }
                                      _activate(scope!, index);
                                    }
                                  : onSelected == null && onReselected == null
                                  ? null
                                  : (index) => _activate(scope, index),
                              onFocused:
                                  flow?.collapseMenus == true && tabs.isNotEmpty
                                  ? (index) {
                                      if (scope?.active != true ||
                                          canSelect?.call(index) == false) {
                                        return;
                                      }
                                      if (index == selectedIndex) return;
                                      _previewIndex = index;
                                      onSelected?.call(index);
                                    }
                                  : null,
                              onLongPress: (index) {
                                if (flow != null &&
                                    (scope?.active != true ||
                                        canSelect?.call(index) == false)) {
                                  return;
                                }
                                _longPress(index);
                              },
                            ),
                    ),
                    if (actions != null) ...[
                      const SizedBox(width: FloraTokens.sp1),
                      actions,
                    ],
                    if (search != null) ...[
                      const SizedBox(width: FloraTokens.sp2),
                      Tooltip(
                        message: '搜索',
                        excludeFromSemantics: true,
                        child: Semantics(
                          button: true,
                          label: '搜索',
                          child: SizedBox(
                            width: showSearchLabel
                                ? TvBrowseBar._searchWidth
                                : TvBrowseBar._searchHeight,
                            height: TvBrowseBar._searchHeight,
                            child: Ink(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: FloraTokens.line(scheme),
                                  width: FloraTokens.hairline,
                                ),
                              ),
                              child: InkWell(
                                key: const ValueKey('tv-search'),
                                onTap: search,
                                child: showSearchLabel
                                    ? Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: FloraTokens.sp3,
                                        ),
                                        child: Row(
                                          spacing: FloraTokens.sp2,
                                          children: [
                                            Icon(
                                              Icons.search,
                                              size: FloraTokens.iconSizeLarge,
                                              color: FloraTokens.muted(scheme),
                                            ),
                                            Expanded(
                                              child: ExcludeSemantics(
                                                child: Text(
                                                  '搜索视频、UP 主',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: FloraTokens
                                                        .fontContentSmall,
                                                    color: FloraTokens.muted(
                                                      scheme,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : Icon(
                                        Icons.search,
                                        size: FloraTokens.iconSizeLarge,
                                        color: FloraTokens.muted(scheme),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    return flow == null
        ? bar
        : TvBrowseRegion(
            flow: flow,
            level: .header,
            active: scope!.active,
            child: bar,
          );
  }

  /// Confirm a tab with a short OK or the mouse. Focus movement previews
  /// through [onSelected] without coming through here, so previews never
  /// persist a stable ID or trigger a refresh. Confirming the already-selected
  /// tab still descends and keeps the content's scroll state, but never
  /// refreshes: refreshing is reserved for long press.
  void _activate(TvBrowseScope? scope, int index) {
    final flow = scope?.flow;
    final tabs = widget.tabs;
    // The overview has no real tabs; it must not fall back to a generic
    // refresh and keeps its old "enter content" behaviour.
    if (flow != null && tabs.isEmpty) {
      flow.moveTo(.content);
      return;
    }
    final wasPreviewed =
        _previewIndex == index && widget.selectedIndex == index;
    final isConfirmed = index == _confirmedIndex;
    if (!isConfirmed && !wasPreviewed) widget.onSelected?.call(index);
    _rememberStableId(scope, index);
    _confirmedIndex = index;
    _previewIndex = null;
    flow?.moveTo(.content);
  }

  /// Long-pressing the already-confirmed tab refreshes that page once. It
  /// never confirms a previewed tab, writes its stable ID, descends into
  /// content or moves menu focus; items without a refresh callback do nothing.
  void _longPress(int index) {
    if (widget.tabs.isEmpty || index != _confirmedIndex) return;
    widget.onReselected?.call(index);
  }

  /// Persist the selected real tab by stable ID, never by list index.
  ///
  /// `tabIds == null` means the live area list is still loading: its visible
  /// "推荐" row is a placeholder and must not overwrite saved Hive state.
  /// A shorter/empty ID list is also ignored rather than saved empty.
  void _rememberStableId(TvBrowseScope? scope, int index) {
    final ids = widget.tabIds;
    if (ids == null || index < 0 || index >= ids.length) return;
    final id = ids[index];
    if (id.isEmpty) return;
    scope?.onTabSelected?.call(id);
  }
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    this.onSelected,
    this.onFocused,
    this.onLongPress,
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int>? onSelected;
  final ValueChanged<int>? onFocused;
  final ValueChanged<int>? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final onSelected = this.onSelected;
    final onFocused = this.onFocused;
    final onLongPress = this.onLongPress;
    // Mount every tab so DPAD can reach tabs just outside the viewport.
    return SingleChildScrollView(
      primary: false,
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (index, label) in tabs.indexed)
            Semantics(
              key: ValueKey((index, label)),
              selected: index == selectedIndex,
              button: onSelected != null,
              child: _Choice(
                selected: index == selectedIndex,
                onTap: onSelected == null ? null : () => onSelected(index),
                onLongPress: onLongPress == null
                    ? null
                    : () => onLongPress(index),
                onFocused: onFocused == null ? null : () => onFocused(index),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: FloraTokens.sp2,
                  ),
                  child: Align(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: index == selectedIndex
                                ? scheme.primary
                                : Colors.transparent,
                            width: FloraTokens.tabUnderline,
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: FloraTokens.sp2),
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: FloraTokens.fontContent,
                            fontWeight: index == selectedIndex
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: index == selectedIndex
                                ? scheme.onSurface
                                : FloraTokens.muted(scheme),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Choice extends StatefulWidget {
  const _Choice({
    required this.selected,
    required this.onTap,
    required this.child,
    this.autofocus = false,
    this.onFocused,
    this.onLongPress,
  });

  final bool selected;
  final VoidCallback? onTap;
  final Widget child;
  final bool autofocus;

  /// Focus movement previews the item; it never confirms or persists it.
  final VoidCallback? onFocused;

  /// Long press confirmation (hardware OK via [TvPressWrapper], touch/mouse
  /// via the InkWell gesture, and virtual long OK via [TvLongActivateIntent]).
  final VoidCallback? onLongPress;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  final _node = TvBrowseChoiceNode();

  @override
  void initState() {
    super.initState();
    _node.addListener(_handleFocus);
  }

  void _handleFocus() {
    if (_node.hasFocus) widget.onFocused?.call();
  }

  @override
  Widget build(BuildContext context) {
    _node.selected = widget.selected;
    final onTap = widget.onTap;
    // Always intercept a long press (even when there is no long-press action)
    // so holding OK never degrades into the short-press confirm/descend path.
    final onLongPress = widget.onLongPress ?? _noop;
    return TvPressWrapper(
      onShortPress: onTap ?? _noop,
      onLongPress: onLongPress,
      child: InkWell(
        focusNode: _node,
        autofocus: widget.autofocus,
        onTap: onTap,
        onLongPress: onLongPress,
        child: widget.child,
      ),
    );
  }

  @override
  void dispose() {
    _node.removeListener(_handleFocus);
    _node.dispose();
    super.dispose();
  }
}

void _noop() {}

/// Mounts a feed only after first use, then keeps its scroll and controller.
/// Unlike a PageView, it switches immediately: the next OK always targets the
/// confirmed page, never a neighbour still visible during an animation.
class TvBrowseStack extends StatefulWidget {
  const TvBrowseStack({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  State<TvBrowseStack> createState() => _TvBrowseStackState();
}

class _TvBrowseStackState extends State<TvBrowseStack> {
  final _visited = <int>{};

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    return IndexedStack(
      index: widget.index,
      sizing: StackFit.expand,
      children: [
        for (final (index, child) in widget.children.indexed)
          _visited.contains(index)
              ? ExcludeFocus(
                  excluding: index != widget.index,
                  child: TickerMode(
                    enabled: index == widget.index,
                    child: child,
                  ),
                )
              : const SizedBox.shrink(),
      ],
    );
  }
}

class TvRailDestination {
  const TvRailDestination({
    required this.id,
    required this.label,
    required this.icon,
  });

  final Object id;
  final String label;
  final Widget icon;
}

class TvBrowseRail extends StatelessWidget {
  const TvBrowseRail({
    super.key,
    required this.destinations,
    required this.selectedId,
    required this.onSelected,
    this.account,
    this.accountSelected = false,
    this.onAccount,
    this.accountLabel = '账号',
    this.accountDestinations = const [],
    this.safeInsets = EdgeInsets.zero,
    this.flow,
    this.onPreview,
  });

  final TvBrowseFlow? flow;
  static const double width = 88;
  static const double _accountSize = 52;

  final List<TvRailDestination> destinations;
  final Object? selectedId;
  final ValueChanged<Object> onSelected;

  /// Focus movement previews a destination's content without confirming it.
  /// The account entry is deliberately excluded so focusing it never opens
  /// the account area.
  final ValueChanged<Object>? onPreview;
  final Widget? account;
  final String accountLabel;
  final bool accountSelected;
  final VoidCallback? onAccount;
  final List<TvRailDestination> accountDestinations;
  final EdgeInsets safeInsets;

  Widget _item(TvRailDestination entry) => _RailItem(
    key: ValueKey(entry.id),
    icon: entry.icon,
    label: entry.label,
    selected: entry.id == selectedId,
    autofocus: flow == null && entry.id == selectedId,
    onTap: () => onSelected(entry.id),
    onFocused: onPreview == null ? null : () => onPreview!(entry.id),
    height: FloraTokens.rowHeight,
  );

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final side = Material(
      color: FloraTokens.panel(scheme),
      child: SizedBox(
        width: width + safeInsets.left,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: FloraTokens.line(scheme))),
          ),
          child: Padding(
            padding: EdgeInsets.only(
              left: safeInsets.left,
              top: safeInsets.top + FloraTokens.sp3,
              bottom: safeInsets.bottom + FloraTokens.sp2,
            ),
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                children: [
                  ...destinations.map(_item),
                  if (destinations.isNotEmpty &&
                      (account != null || accountDestinations.isNotEmpty))
                    const FloraDivider(),
                  if (account case final avatar?)
                    if (onAccount case final open?)
                      _RailItem(
                        key: const ValueKey('tv-account'),
                        icon: SizedBox.square(
                          dimension: _accountSize,
                          child: avatar,
                        ),
                        label: accountLabel,
                        showLabel: false,
                        height: _accountSize + FloraTokens.sp4,
                        selected: accountSelected,
                        autofocus: flow == null && accountSelected,
                        onTap: open,
                      )
                    else
                      ExcludeFocus(
                        child: Center(
                          child: SizedBox.square(
                            dimension: _accountSize,
                            child: avatar,
                          ),
                        ),
                      ),
                  ...accountDestinations.map(_item),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return flow == null
        ? side
        : TvBrowseRegion(flow: flow!, level: .rail, child: side);
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.height,
    this.showLabel = true,
    this.autofocus = false,
    this.onFocused,
  });

  final Widget icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double height;
  final bool showLabel;
  final bool autofocus;
  final VoidCallback? onFocused;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final fg = selected ? scheme.primary : FloraTokens.muted(scheme);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? scheme.primary.withValues(alpha: 0.08) : null,
            border: Border(
              left: BorderSide(
                color: selected ? scheme.primary : Colors.transparent,
                width: FloraTokens.tabUnderline,
              ),
            ),
          ),
          child: _Choice(
            selected: selected,
            autofocus: autofocus,
            onTap: onTap,
            onFocused: onFocused,
            child: SizedBox(
              width: double.infinity,
              height: height,
              child: ExcludeSemantics(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 2,
                  children: [
                    IconTheme.merge(
                      data: IconThemeData(
                        color: fg,
                        size: FloraTokens.iconSizeLarge,
                      ),
                      child: icon,
                    ),
                    if (showLabel)
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: FloraTokens.fontLabel,
                          color: fg,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
