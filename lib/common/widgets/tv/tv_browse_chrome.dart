import 'package:PiliPlus/common/widgets/flora/flora_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Shares the real search route with tabs inside the TV browse shell only.
class TvBrowseScope extends InheritedWidget {
  const TvBrowseScope({
    super.key,
    required this.onSearch,
    required super.child,
  });

  final VoidCallback onSearch;

  static TvBrowseScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TvBrowseScope>();

  @override
  bool updateShouldNotify(TvBrowseScope oldWidget) =>
      oldWidget.onSearch != onSearch;
}

class TvBrowseBar extends StatelessWidget {
  const TvBrowseBar({
    super.key,
    this.title,
    this.tabs = const [],
    this.selectedIndex = 0,
    this.onSelected,
    this.leading,
    this.actions,
  });

  static const double height = 56;
  static const double _searchWidth = 300;
  static const double _searchHeight = 34;
  static const double _searchLabelBreakpoint = 580;

  final String? title;
  final List<String> tabs;
  // A negative index means the current selection is not in the visible list.
  final int selectedIndex;
  final ValueChanged<int>? onSelected;
  final Widget? leading;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final search = TvBrowseScope.maybeOf(context)?.onSearch;
    return Material(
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
                      child: tabs.isEmpty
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
                              tabs: tabs,
                              selectedIndex: selectedIndex,
                              onSelected: onSelected,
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
              child: InkWell(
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
  });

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
    return Material(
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
                  onTap: onAccount,
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
  });

  final Widget icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double height;
  final bool showLabel;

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
          child: InkWell(
            autofocus: selected,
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
