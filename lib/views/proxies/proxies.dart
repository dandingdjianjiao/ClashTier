import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tab.dart';

enum ProxiesSegment { nodes, profiles }

class ProxiesView extends ConsumerStatefulWidget {
  const ProxiesView({super.key, this.picker = false, this.initialSegment});

  /// Leaves the bar only its search and delay test, for picking a proxy from a
  /// sheet.
  final bool picker;
  final ProxiesSegment? initialSegment;

  @override
  ConsumerState<ProxiesView> createState() => _ProxiesViewState();
}

class _ProxiesViewState extends ConsumerState<ProxiesView> {
  final GlobalKey<ProxiesTabViewState> _proxiesTabKey = GlobalKey();

  // The same instance on every build, so the bar changing with the current
  // group or its delay test leaves the page alone.
  late final _tabView = ProxiesTabView(key: _proxiesTabKey);
  bool _isTab = false;
  bool _isUpdatingProfiles = false;
  ProxiesSegment? _selectedSegment;

  void _updateStyle(
    ProxiesStyleProps Function(ProxiesStyleProps state) update,
  ) {
    ref.read(proxiesStyleSettingProvider.notifier).update(update);
  }

  Future<void> _updateProfiles(List<Profile> profiles) async {
    if (_isUpdatingProfiles) {
      return;
    }
    _isUpdatingProfiles = true;
    try {
      await updateSubscriptionProfiles(context, ref, profiles);
    } finally {
      _isUpdatingProfiles = false;
    }
  }

  void _selectSegment(ProxiesSegment segment) {
    if (_selectedSegment == segment) {
      return;
    }
    setState(() {
      _selectedSegment = segment;
    });
    if (segment == ProxiesSegment.nodes &&
        ref.read(currentPageLabelProvider) == PageLabel.profiles) {
      ref.read(currentPageLabelProvider.notifier).toPage(PageLabel.proxies);
    }
  }

  List<PopupMenuItem> _buildMenuItems(
    BuildContext context,
    ProxiesStyleProps style,
  ) {
    final appLocalizations = context.appLocalizations;
    return [
      _optionsMenuItem(
        glyph: AppGlyphs.appsList,
        label: appLocalizations.style,
        section: const PopupMenuSection(),
        options: ProxiesType.values,
        value: style.type,
        textOf: (type) => type.label,
        onSelected: (type) =>
            _updateStyle((state) => state.copyWith(type: type)),
      ),
      _optionsMenuItem(
        glyph: AppGlyphs.sort,
        label: appLocalizations.sort,
        options: ProxiesSortType.values,
        value: style.sortType,
        textOf: (type) => switch (type) {
          ProxiesSortType.none => appLocalizations.defaultText,
          ProxiesSortType.delay => appLocalizations.delay,
          ProxiesSortType.name => appLocalizations.name,
        },
        onSelected: (type) =>
            _updateStyle((state) => state.copyWith(sortType: type)),
      ),
      _optionsMenuItem(
        glyph: AppGlyphs.dashboard,
        label: appLocalizations.layout,
        options: ProxiesLayout.values,
        value: style.layout,
        textOf: (layout) => switch (layout) {
          ProxiesLayout.tight => appLocalizations.tight,
          ProxiesLayout.standard => appLocalizations.standard,
          ProxiesLayout.loose => appLocalizations.loose,
        },
        onSelected: (layout) =>
            _updateStyle((state) => state.copyWith(layout: layout)),
      ),
      _optionsMenuItem(
        glyph: AppGlyphs.textSize,
        label: appLocalizations.size,
        options: ProxyCardType.values,
        value: style.cardType,
        textOf: (type) => type.label,
        onSelected: (type) =>
            _updateStyle((state) => state.copyWith(cardType: type)),
      ),
      if (style.type == ProxiesType.list)
        _optionsMenuItem(
          glyph: AppGlyphs.iconTile,
          label: appLocalizations.iconStyle,
          options: ProxiesIconStyle.values,
          value: style.iconStyle,
          textOf: (iconStyle) => switch (iconStyle) {
            ProxiesIconStyle.filled => appLocalizations.iconStyleFilled,
            ProxiesIconStyle.plain => appLocalizations.iconStylePlain,
            ProxiesIconStyle.hidden => appLocalizations.iconStyleHidden,
          },
          onSelected: (iconStyle) =>
              _updateStyle((state) => state.copyWith(iconStyle: iconStyle)),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.eyeOff,
        label: appLocalizations.hideTimeoutProxies,
        checked: style.hideTimeoutProxies,
        section: const PopupMenuSection(),
        onPressed: () => _updateStyle(
          (state) =>
              state.copyWith(hideTimeoutProxies: !state.hideTimeoutProxies),
        ),
      ),
    ];
  }

  IconButtonData? _buildPrimaryAction() {
    if (!_isTab) {
      return null;
    }
    final isDelayTesting = ref.watch(currentGroupDelayTestingProvider);
    return IconButtonData(
      glyph: AppGlyphs.bolt,
      onPressed: () {
        _proxiesTabKey.currentState?.delayTestCurrentGroup();
      },
      tooltip: context.appLocalizations.delayTest,
      isLoading: isDelayTesting,
    );
  }

  void _onSearch(String value) {
    ref.read(queryProvider(QueryTag.proxies).notifier).value = value;
  }

  @override
  void initState() {
    super.initState();
    _selectedSegment = widget.initialSegment;
    ref.listenManual(
      proxiesStyleSettingProvider.select(
        (state) => state.type == ProxiesType.tab,
      ),
      (prev, next) {
        if (prev != next) {
          setState(() {
            _isTab = next;
          });
        }
      },
      fireImmediately: true,
    );
    ref.listenManual(currentPageLabelProvider, (prev, next) {
      if (next == PageLabel.profiles &&
          _selectedSegment != ProxiesSegment.profiles) {
        setState(() {
          _selectedSegment = ProxiesSegment.profiles;
        });
      }
    });
  }

  Widget _buildNodesView(
    BuildContext context, {
    required ProxiesType type,
    required bool hasGroups,
    required bool isMobileIntegrated,
  }) {
    final nodes = switch (type) {
      ProxiesType.tab => _tabView,
      ProxiesType.list => const ProxiesListView(),
    };
    if (!isMobileIntegrated) {
      return nodes;
    }
    final appLocalizations = context.appLocalizations;
    return NullStatusSwitcher(
      isEmpty: !hasGroups,
      nullStatus: NullStatus(
        label: appLocalizations.nullTip(appLocalizations.proxies),
        description: appLocalizations.nullProfileDesc,
        illustration: NullStatusIllustration.proxies,
        action: TonalButton(
          size: TonalButtonSize.bar,
          glyph: AppGlyphs.profiles,
          label: appLocalizations.profiles,
          onPressed: () => _selectSegment(ProxiesSegment.profiles),
        ),
      ),
      child: nodes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = ref.watch(proxiesStyleSettingProvider);
    final picker = widget.picker;
    final isMobile = ref.watch(isMobileViewProvider);
    final integrated = isMobile && !picker;
    if (!integrated) {
      final isLoading = ref.watch(loadingProvider(LoadingTag.proxies));
      final primaryAction = _buildPrimaryAction();
      return Scaffold(
        isLoading: isLoading,
        resizeToAvoidBottomInset: false,
        primaryAction: primaryAction,
        searchActions: [?primaryAction],
        iconActions: [
          if (_isTab && !picker)
            IconButtonData(
              glyph: AppGlyphs.locate,
              onPressed: () {
                _proxiesTabKey.currentState?.scrollToGroupSelected();
              },
              tooltip: context.appLocalizations.scrollToSelected,
            ),
        ],
        menuItems: picker ? const [] : _buildMenuItems(context, style),
        title: context.appLocalizations.proxies,
        searchState: AppBarSearchState(onSearch: _onSearch),
        body: _buildNodesView(
          context,
          type: style.type,
          hasGroups: true,
          isMobileIntegrated: false,
        ),
      );
    }

    final appLocalizations = context.appLocalizations;
    final hasGroups = ref.watch(
      currentGroupsStateProvider.select((state) => state.value.isNotEmpty),
    );
    final profilesState = ref.watch(profilesStateProvider);
    final currentPage = ref.watch(currentPageLabelProvider);
    final spacing = cardSpacingOf(context, ref.watch(viewModeProvider));
    final segment =
        _selectedSegment ??
        (currentPage == PageLabel.profiles ||
                (!hasGroups && profilesState.profiles.isEmpty)
            ? ProxiesSegment.profiles
            : ProxiesSegment.nodes);
    final showingNodes = segment == ProxiesSegment.nodes;
    final nodesActive = showingNodes && hasGroups;
    final primaryAction = nodesActive ? _buildPrimaryAction() : null;
    final isLoading = ref.watch(
      loadingProvider(showingNodes ? LoadingTag.proxies : LoadingTag.profiles),
    );
    return Scaffold(
      isLoading: isLoading,
      resizeToAvoidBottomInset: false,
      titleWidget: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 184),
        child: ConnectedButtonBar<ProxiesSegment>(
          segments: [
            (ProxiesSegment.nodes, appLocalizations.proxyNodes),
            (ProxiesSegment.profiles, appLocalizations.profiles),
          ],
          value: segment,
          onChanged: _selectSegment,
        ),
      ),
      primaryAction: primaryAction,
      searchActions: [?primaryAction],
      iconActions: showingNodes
          ? [
              if (_isTab && nodesActive)
                IconButtonData(
                  glyph: AppGlyphs.locate,
                  onPressed: () {
                    _proxiesTabKey.currentState?.scrollToGroupSelected();
                  },
                  tooltip: appLocalizations.scrollToSelected,
                ),
            ]
          : buildProfilesIconActions(
              context,
              profilesState.profiles,
              onUpdate: () => _updateProfiles(profilesState.profiles),
            ),
      actions: showingNodes
          ? null
          : buildProfilesBarActions(context, profilesState.profiles),
      menuItems: nodesActive ? _buildMenuItems(context, style) : const [],
      searchState: nodesActive ? AppBarSearchState(onSearch: _onSearch) : null,
      body: Stack(
        fit: StackFit.passthrough,
        children: [
          Offstage(
            offstage: !showingNodes,
            child: ExcludeFocus(
              excluding: !showingNodes,
              child: TickerMode(
                enabled: showingNodes,
                child: _buildNodesView(
                  context,
                  type: style.type,
                  hasGroups: hasGroups,
                  isMobileIntegrated: true,
                ),
              ),
            ),
          ),
          Offstage(
            offstage: showingNodes,
            child: ExcludeFocus(
              excluding: showingNodes,
              child: TickerMode(
                enabled: !showingNodes,
                child: ProfilesContent(
                  profiles: profilesState.profiles,
                  currentProfileId: profilesState.currentProfileId,
                  spacing: spacing,
                  revealsSelected: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

PopupMenuItem _optionsMenuItem<T>({
  required Glyph glyph,
  required String label,
  required List<T> options,
  required T value,
  required String Function(T option) textOf,
  required ValueSetter<T> onSelected,
  PopupMenuSection? section,
}) {
  return PopupMenuItem(
    glyph: glyph,
    label: label,
    section: section,
    subItems: [
      for (final option in options)
        PopupMenuItem(
          label: textOf(option),
          checked: option == value,
          onPressed: () => onSelected(option),
        ),
    ],
  );
}
