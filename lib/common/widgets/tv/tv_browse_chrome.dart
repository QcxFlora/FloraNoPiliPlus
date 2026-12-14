import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:PiliPlus/common/widgets/tv/tv_browse_flow.dart';
import 'package:material_ui/material_ui.dart';

/// Shares the real search route with tabs inside the TV browse shell only.
class TvBrowseScope extends InheritedWidget {
  const TvBrowseScope({
    super.key,
    required this.onSearch,
    required super.child,
    this.flow,
    this.active = true,
    this.savedTabId,
    this.onTabSelected,
  });

  final VoidCallback onSearch;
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

class TvBrowseBar extends StatelessWidget {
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

  /// Confirming (OK / click) the tab that is already selected. Supplies a
  /// refresh for the current page instead of selecting it again; the flow
  /// still enters the content and keeps the usual focus restoration.
  final ValueChanged<int>? onReselected;

  final bool Function(int)? canSelect;
  final Widget? leading;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final scope = TvBrowseScope.maybeOf(context);
    final flow = scope?.flow;
    final search = scope?.onSearch;
    final showOverview = flow != null && tabs.isEmpty;
    final labels = showOverview ? [title ?? '总览'] : tabs;
    final selected = showOverview ? 0 : selectedIndex;
    final bar = Material(
      color: scheme.surface,
      child: SizedBox(
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: FloraTokens.line(scheme))),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showSearchLabel =
                  constraints.maxWidth >= _searchLabelBreakpoint;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: FloraTokens.sp3,
                ),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      leading!,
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
                            ),
                    ),
                    if (actions != null) ...[
                      const SizedBox(width: FloraTokens.sp1),
                      actions!,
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
                                ? _searchWidth
                                : _searchHeight,
                            height: _searchHeight,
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

  /// Confirming a tab with OK or the mouse. Arrows never come through here:
  /// they only move focus, so they cannot refresh or change the selection.
  void _activate(TvBrowseScope? scope, int index) {
    final flow = scope?.flow;
    // The overview has no real tabs; it must not fall back to a generic
    // refresh and keeps its old "enter content" behaviour.
    if (flow != null && tabs.isEmpty) {
      flow.moveTo(.content);
      return;
    }
    if (index == selectedIndex) {
      final onReselected = this.onReselected;
      if (onReselected != null) {
        onReselected(index);
        // Refreshing a tab that came from the default/fallback because its
        // saved ID was missing or deleted must pin the tab that actually
        // refreshed. Without this the next launch falls back again.
        _rememberStableId(scope, index);
        flow?.moveTo(.content);
        return;
      }
      // Without the new callback, reselecting keeps the old select path.
    }
    onSelected?.call(index);
    _rememberStableId(scope, index);
    flow?.moveTo(.content);
  }

  /// Persist the selected real tab by stable ID, never by list index.
  ///
  /// `tabIds == null` means the live area list is still loading: its visible
  /// "推荐" row is a placeholder and must not overwrite saved Hive state.
  /// A shorter/empty ID list is also ignored rather than saved empty.
  void _rememberStableId(TvBrowseScope? scope, int index) {
    final ids = tabIds;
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
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final onSelected = this.onSelected;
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
  });

  final bool selected;
  final VoidCallback? onTap;
  final Widget child;
  final bool autofocus;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  final _node = TvBrowseChoiceNode();

  @override
  Widget build(BuildContext context) {
    _node.selected = widget.selected;
    return InkWell(
      focusNode: _node,
      autofocus: widget.autofocus,
      onTap: widget.onTap,
      child: widget.child,
    );
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }
}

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
    required this.account,
    required this.accountSelected,
    required this.onAccount,
    this.safeInsets = EdgeInsets.zero,
    this.flow,
  });

  final TvBrowseFlow? flow;
  static const double width = 88;
  static const double _accountSize = 52;

  final List<TvRailDestination> destinations;
  final Object? selectedId;
  final ValueChanged<Object> onSelected;
  final Widget account;
  final bool accountSelected;
  final VoidCallback onAccount;
  final EdgeInsets safeInsets;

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
            child: Column(
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(
                      children: [
                        for (final entry in destinations)
                          _RailItem(
                            key: ValueKey(entry.id),
                            icon: entry.icon,
                            label: entry.label,
                            selected: entry.id == selectedId,
                            autofocus: flow == null && entry.id == selectedId,
                            onTap: () => onSelected(entry.id),
                            height: FloraTokens.rowHeight,
                          ),
                      ],
                    ),
                  ),
                ),
                const FloraDivider(),
                _RailItem(
                  key: const ValueKey('tv-account'),
                  icon: SizedBox.square(
                    dimension: _accountSize,
                    child: account,
                  ),
                  // The avatar is the entry; do not render a second "我的" item.
                  label: '我的',
                  showLabel: false,
                  height: _accountSize + FloraTokens.sp4,
                  selected: accountSelected,
                  autofocus: flow == null && accountSelected,
                  onTap: onAccount,
                ),
              ],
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
  });

  final Widget icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double height;
  final bool showLabel;
  final bool autofocus;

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
