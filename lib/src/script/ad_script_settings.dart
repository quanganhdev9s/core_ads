part of 'ad_script.dart';

/// `settings` ở gốc file: thiết lập chung cho cả FULL và BASIC.
///
/// Key không có hoặc sai kiểu dùng giá trị mặc định của tài liệu cấu hình; số
/// vượt giới hạn được kéo về biên gần nhất. Mọi key gốc vẫn có trong [values].
final class AdScriptSettings {
  AdScriptSettings._({
    required this.values,
    required this.splashTimeout,
    required this.splashFallback,
    required this.languageNextStyle,
    required this.languageNextDelay,
    required this.languageShowLoading,
    required this.onboardingSwipe,
    required this.onboardingFullCloseButton,
    required this.onboardingCommon,
    required this.onboardingPages,
  });

  factory AdScriptSettings._parse(Object? raw) {
    var values = const <String, Object?>{};
    if (raw != null) {
      try {
        values = _object(raw, 'settings');
      } on FormatException catch (error) {
        logAdScriptError('settings', error.message, action: 'defaults used');
      }
    }
    final read = _Reader(values, 'settings');
    final common = AdOnboardingPageSettings(
      nextStyle: read.choice(
        'onboarding_next_style',
        AdNextButtonStyle.values,
        (style) => style.key,
        AdNextButtonStyle.icon,
      ),
      nextDelay: read.milliseconds(
        'onboarding_next_delay_ms',
        min: 0,
        max: 10000,
        fallback: 0,
      ),
      showDots: read.boolean('onboarding_show_dots', true),
      indicatorPosition: read.choice(
        'onboarding_indicator_position',
        AdIndicatorPosition.values,
        (position) => position.key,
        AdIndicatorPosition.above,
      ),
    );
    return AdScriptSettings._(
      values: Map.unmodifiable(values),
      splashTimeout: read.milliseconds(
        'splash_timeout_ms',
        min: 1000,
        max: 30000,
        fallback: 10000,
      ),
      splashFallback: read.stringList('splash_fallback'),
      languageNextStyle: read.choice(
        'language_next_style',
        AdNextButtonStyle.values,
        (style) => style.key,
        AdNextButtonStyle.text,
      ),
      languageNextDelay: read.milliseconds(
        'language_next_delay_ms',
        min: 0,
        max: 10000,
        fallback: 0,
      ),
      languageShowLoading: read.boolean('language_show_loading', false),
      onboardingSwipe: read.boolean('onboarding_swipe', true),
      onboardingFullCloseButton: read.choice(
        'onboarding_full_close_button',
        OnboardingFullCloseButtonStyle.values,
        (style) => style.key,
        OnboardingFullCloseButtonStyle.next,
      ),
      onboardingCommon: common,
      onboardingPages: _onboardingPageOverrides(
        values['onboarding_pages'],
        common,
      ),
    );
  }

  /// Toàn bộ key gốc của `settings`, kể cả key SDK chưa dùng.
  final Map<String, Object?> values;

  /// `splash_timeout_ms`: Splash chờ tải quảng cáo tối đa bao lâu.
  final Duration splashTimeout;

  /// `splash_fallback`: placement loại inter được hiện bù 1 Interstitial khi
  /// Splash không hiện được quảng cáo.
  final List<String> splashFallback;

  /// `language_next_style`.
  final AdNextButtonStyle languageNextStyle;

  /// `language_next_delay_ms`.
  final Duration languageNextDelay;

  /// `language_show_loading`.
  final bool languageShowLoading;

  /// `onboarding_swipe`.
  final bool onboardingSwipe;

  /// `onboarding_full_close_button`.
  final OnboardingFullCloseButtonStyle onboardingFullCloseButton;

  /// Thiết lập chung của mọi trang Onboarding (`onboarding_next_style`,
  /// `onboarding_next_delay_ms`, `onboarding_show_dots`,
  /// `onboarding_indicator_position`).
  final AdOnboardingPageSettings onboardingCommon;

  /// `onboarding_pages`: trang (đếm từ 1) có thiết lập khác thiết lập chung,
  /// đã gộp với thiết lập chung.
  final Map<int, AdOnboardingPageSettings> onboardingPages;

  AdNextButtonStyle get onboardingNextStyle => onboardingCommon.nextStyle;
  Duration get onboardingNextDelay => onboardingCommon.nextDelay;
  bool get onboardingShowDots => onboardingCommon.showDots;
  AdIndicatorPosition get onboardingIndicatorPosition =>
      onboardingCommon.indicatorPosition;

  /// Thiết lập của trang Onboarding [page] (đếm từ 1): thiết lập chung đã áp
  /// ghi đè trong `onboarding_pages`.
  AdOnboardingPageSettings onboardingPage(int page) =>
      onboardingPages[page] ?? onboardingCommon;

  Object? operator [](String key) => values[key];

  static Map<int, AdOnboardingPageSettings> _onboardingPageOverrides(
    Object? raw,
    AdOnboardingPageSettings common,
  ) {
    if (raw == null) return const {};
    const path = 'settings.onboarding_pages';
    final Map<String, Object?> pages;
    try {
      pages = _object(raw, path);
    } on FormatException catch (error) {
      logAdScriptError(path, error.message, action: 'common settings used');
      return const {};
    }
    final result = <int, AdOnboardingPageSettings>{};
    for (final entry in pages.entries) {
      final page = int.tryParse(entry.key);
      final pagePath = '$path.${entry.key}';
      if (page == null || page < 1) {
        logAdScriptError(
          pagePath,
          'page must be a number from 1',
          action: 'page ignored',
        );
        continue;
      }
      final Map<String, Object?> fields;
      try {
        fields = _object(entry.value, pagePath);
      } on FormatException catch (error) {
        logAdScriptError(pagePath, error.message, action: 'page ignored');
        continue;
      }
      final read = _Reader(fields, pagePath);
      result[page] = AdOnboardingPageSettings(
        nextStyle: read.choice(
          'next_style',
          AdNextButtonStyle.values,
          (style) => style.key,
          common.nextStyle,
        ),
        nextDelay: read.milliseconds(
          'next_delay_ms',
          min: 0,
          max: 10000,
          fallback: common.nextDelay.inMilliseconds,
        ),
        showDots: read.boolean('show_dots', common.showDots),
        indicatorPosition: read.choice(
          'indicator_position',
          AdIndicatorPosition.values,
          (position) => position.key,
          common.indicatorPosition,
        ),
      );
    }
    return Map.unmodifiable(result);
  }
}

/// Thiết lập giao diện của 1 trang Onboarding.
final class AdOnboardingPageSettings {
  const AdOnboardingPageSettings({
    required this.nextStyle,
    required this.nextDelay,
    required this.showDots,
    required this.indicatorPosition,
  });

  final AdNextButtonStyle nextStyle;
  final Duration nextDelay;
  final bool showDots;
  final AdIndicatorPosition indicatorPosition;
}

/// `profiles.<bộ>.settings`: khoảng cách giữa các quảng cáo toàn màn hình.
final class AdProfileSettings {
  const AdProfileSettings._({
    required this.interGap,
    required this.openInterGap,
    required this.openGap,
    required this.interGapIgnore,
  });

  factory AdProfileSettings._parse(Object? raw, String path) {
    var values = const <String, Object?>{};
    if (raw != null) {
      try {
        values = _object(raw, path);
      } on FormatException catch (error) {
        logAdScriptError(path, error.message, action: 'defaults used');
      }
    }
    final read = _Reader(values, path);
    return AdProfileSettings._(
      interGap: read.milliseconds(
        'inter_gap_ms',
        min: 0,
        max: 600000,
        fallback: 10000,
      ),
      openInterGap: read.milliseconds(
        'open_inter_gap_ms',
        min: 0,
        max: 600000,
        fallback: 0,
      ),
      openGap: read.milliseconds(
        'open_gap_ms',
        min: 0,
        max: 600000,
        fallback: 10000,
      ),
      interGapIgnore: Set.unmodifiable(read.stringList('inter_gap_ignore')),
    );
  }

  /// `inter_gap_ms`: tối thiểu giữa 2 lần hiện kiểu Inter. 0 = không giới hạn.
  final Duration interGap;

  /// `open_inter_gap_ms`: tối thiểu giữa Inter và App Open, cả 2 chiều.
  final Duration openInterGap;

  /// `open_gap_ms`: tối thiểu giữa 2 lần App Open.
  final Duration openGap;

  /// `inter_gap_ignore`: placement có luồng kiểu Inter không bị `inter_gap_ms`
  /// chặn; vẫn chờ `open_inter_gap_ms` và hiện xong vẫn ghi mốc (như base
  /// Android). Không áp cho `aoa` và reward.
  final Set<String> interGapIgnore;
}
