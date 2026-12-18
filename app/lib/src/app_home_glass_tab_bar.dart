import 'dart:async';

import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lfd_account/lfd_account.dart' show Avatars;

import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/common_widgets/avatar_png.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/rounded_flag_png.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The home bar on iPhone: Apple's own tab bar (Liquid Glass on iOS 26; below it the package's
/// Cupertino bar). First the learning language's flag, an action that opens the picker and is
/// never selected, then the tabs Cards, Learn, Profile.
///
/// Apple's bar draws its own items, so the keys the tour and the picker need lie on invisible
/// boxes over them: where the bar reports its items (a capsule narrower than the bar), else an
/// even split of its width.
class AppHomeGlassTabBar extends StatefulWidget {
  const AppHomeGlassTabBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.languageCode,
    required this.languageLabel,
    this.languageTooltip,
    required this.onLanguageTap,
    required this.l10n,
    this.itemKeys,
    this.flagAnchor,
    this.avatarId,
    this.avatarSeed,
  });

  /// Whether the home bar is this one: on iPhone with iOS 26, where Apple draws it in Liquid
  /// Glass. It floats, so the home's content runs under it. Below iOS 26 the home keeps the
  /// Cupertino bar, where the app draws the flag itself.
  static bool get isUsed =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.iOS &&
      (debugNativeGlass ?? PlatformVersion.shouldUseNativeGlass);

  /// Stands in for the iOS version in tests: whether Apple's glass bar is there.
  @visibleForTesting
  static bool? debugNativeGlass;

  /// The selected tab ([AppHomeTabIndex]).
  final int currentIndex;

  /// A tab was tapped ([AppHomeTabIndex]).
  final ValueChanged<int> onTap;
  final String? languageCode;
  final String languageLabel;
  final String? languageTooltip;
  final VoidCallback onLanguageTap;
  final AppLocalizations l10n;

  /// As [AppHomeBottomNav.itemKeys]: the tabs', then the language's, each over its item.
  final List<GlobalKey>? itemKeys;

  /// Exactly over the flag, so the picker opens from it.
  final GlobalKey? flagAnchor;

  /// The signed-in user's avatar (lfd_account), drawn on Profile; null [avatarSeed]: signed out.
  final String? avatarId;
  final Object? avatarSeed;

  /// The Profile item: [avatar] (a round PNG of avatar [avatarId]) once it is drawn, else the
  /// person symbol. The image's name tells the bar a new avatar is a new image.
  static CNTabBarItem profileItem({
    required String label,
    required Uint8List? avatar,
    required String? avatarId,
  }) {
    if (avatar == null || avatarId == null) return _symbolTab(label, 'person');
    return CNTabBarItem(
      label: label,
      imageAsset: CNImageAsset('avatar/$avatarId.png',
          imageData: avatar, imageFormat: 'png', size: 26),
    );
  }

  static CNTabBarItem _symbolTab(String label, String symbol) => CNTabBarItem(
        label: label,
        icon: CNSymbol(symbol, size: _symbolSize),
        activeIcon: CNSymbol('$symbol.fill', size: _symbolSize),
      );

  /// No size: UIKit sizes tab symbols as in native apps (24 pt drew them over their labels).
  static const double _symbolSize = 0;

  @override
  State<AppHomeGlassTabBar> createState() => _AppHomeGlassTabBarState();
}

class _AppHomeGlassTabBarState extends State<AppHomeGlassTabBar> {
  /// Each item's icon in this widget, in bar order, as the bar reported them.
  List<Rect>? _icons;

  /// The flag with rounded corners, for [_flagCode].
  Uint8List? _flagPng;
  String? _flagCode;

  /// The avatar drawn for Profile, for avatar [_avatarFor].
  Uint8List? _avatarPng;
  String? _avatarFor;

  /// The avatar Profile shows now (the user's pick or their fallback), null signed out.
  String? get _avatarKey {
    final seed = widget.avatarSeed;
    return seed == null ? null : Avatars.resolve(widget.avatarId, seed: seed);
  }

  @override
  void initState() {
    super.initState();
    _loadFlag();
    _loadAvatar();
  }

  @override
  void didUpdateWidget(AppHomeGlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.languageCode != widget.languageCode) _loadFlag();
    if (oldWidget.avatarId != widget.avatarId ||
        oldWidget.avatarSeed != widget.avatarSeed) {
      _loadAvatar();
    }
  }

  Future<void> _loadAvatar() async {
    final id = _avatarKey;
    final seed = widget.avatarSeed;
    if (id == null || seed == null) return;
    // Three pixels per point: sharp on every iPhone.
    final png = await avatarPng(id, seed: seed, pixels: 78);
    if (!mounted || _avatarKey != id || png.isEmpty) return;
    setState(() {
      _avatarPng = png;
      _avatarFor = id;
    });
  }

  Future<void> _loadFlag() async {
    final code = widget.languageCode;
    final asset = languageFlagAsset(code);
    if (asset == null) return;
    try {
      final source = (await rootBundle.load(asset)).buffer.asUint8List();
      final png = await roundedFlagPng(source, cacheKey: asset);
      if (!mounted || widget.languageCode != code || png.isEmpty) return;
      setState(() {
        _flagPng = png;
        _flagCode = code;
      });
    } catch (_) {
      // The square flag stays.
    }
  }

  void _onItemFrames(List<Rect>? frames) {
    final box = context.findRenderObject();
    final icons = frames == null || box is! RenderBox || !box.hasSize
        ? null
        : [
            for (final frame in frames)
              box.globalToLocal(frame.topLeft) & frame.size,
          ];
    if (!mounted || listEquals(icons, _icons)) return;
    setState(() => _icons = icons);
  }

  CNTabBarItem _languageItem() {
    final asset = languageFlagAsset(widget.languageCode);
    final rounded = _flagCode == widget.languageCode ? _flagPng : null;
    return CNTabBarItem(
      label: widget.languageLabel,
      semanticLabel:
          widget.languageTooltip ?? widget.l10n.settingsLanguageLabelLearning,
      imageAsset: asset == null
          ? null
          : CNImageAsset(asset,
              imageData: rounded,
              imageFormat: 'png',
              // A flag is wide and low: as wide as the widest tab icon.
              size: 32),
      icon: asset == null
          ? const CNSymbol('globe', size: AppHomeGlassTabBar._symbolSize)
          : null,
      onPressed: widget.onLanguageTap,
    );
  }

  /// The key over bar item [i]: the language's first, then the tabs'.
  GlobalKey? _itemKey(int i) {
    final keys = widget.itemKeys;
    if (keys == null || keys.isEmpty) return null;
    return keys[i == 0 ? AppHomeBottomNav.languageItem : i - 1];
  }

  Widget _anchors() {
    final icons = _icons;
    if (icons == null || icons.length != AppHomeBottomNav.itemCount) {
      return Row(
        children: [
          for (var i = 0; i < AppHomeBottomNav.itemCount; i++)
            Expanded(
              child: i == 0 && widget.flagAnchor != null
                  ? KeyedSubtree(
                      key: widget.flagAnchor,
                      child: SizedBox.expand(key: _itemKey(i)),
                    )
                  : SizedBox.expand(key: _itemKey(i)),
            ),
        ],
      );
    }
    return Stack(
      children: [
        for (var i = 0; i < icons.length; i++)
          // The tour points at the item: its icon and the label under it.
          Positioned.fromRect(
            rect: Rect.fromLTRB(icons[i].left - 12, icons[i].top - 6,
                icons[i].right + 12, icons[i].bottom + 18),
            child: SizedBox.expand(key: _itemKey(i)),
          ),
        if (widget.flagAnchor != null)
          Positioned.fromRect(
            rect: icons[0],
            child: SizedBox.expand(key: widget.flagAnchor),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return Stack(
      children: [
        CNTabBar(
          currentIndex: AppHomeBottomNav.barIndexOfTab(widget.currentIndex),
          onTap: (index) => widget.onTap(index - 1),
          onItemFrames: _onItemFrames,
          tint: Theme.of(context).colorScheme.onSurface,
          items: [
            _languageItem(),
            AppHomeGlassTabBar._symbolTab(l10n.navCards, 'rectangle.stack'),
            AppHomeGlassTabBar._symbolTab(l10n.navLearn, 'graduationcap'),
            AppHomeGlassTabBar.profileItem(
              label: l10n.navProfile,
              avatar: _avatarFor == _avatarKey ? _avatarPng : null,
              avatarId: _avatarFor,
            ),
          ],
        ),
        Positioned.fill(child: IgnorePointer(child: _anchors())),
      ],
    );
  }
}
