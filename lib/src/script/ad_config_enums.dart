import '../ads/native/native_ad_template.dart';
import '../ads/native/native_ad_type.dart';
import 'ad_script_diagnostics.dart';

export '../ads/banner/banner_ad_config.dart' show AdCollapsiblePosition;

/// Bộ quảng cáo áp cho user hiện tại: tắt hết, `profiles.full` hoặc
/// `profiles.basic`.
enum AdScriptScenario { off, full, basic }

/// Giá trị `ads_profile` ở gốc file: nhóm user nào dùng bộ FULL.
enum AdsProfile {
  /// `0`: tắt mọi quảng cáo.
  off(0),

  /// `1`: mọi user dùng FULL.
  fullAll(1),

  /// `2`: user từ quảng cáo (Install Referrer / Adjust) dùng FULL, user tự
  /// nhiên / chưa rõ nguồn dùng BASIC.
  fullMarketing(2),

  /// `3`: mọi user dùng FULL, riêng máy nhận quảng cáo mẫu của Google (check
  /// bằng `native_check`) dùng BASIC.
  fullExceptTest(3);

  const AdsProfile(this.value);
  final int value;

  /// Không có key hoặc giá trị khác 0..3 thì dùng `1`, như base Android
  /// (giá trị sai được log).
  static AdsProfile fromJson(Object? value) {
    if (value == null) return fullAll;
    final number = value is num ? value : num.tryParse(value.toString().trim());
    if (number != null && number == number.roundToDouble()) {
      for (final profile in values) {
        if (profile.value == number) return profile;
      }
    }
    logAdScriptError(
      'ads_profile',
      'must be 0, 1, 2 or 3, got $value',
      action: 'treated as 1 (full for all)',
    );
    return fullAll;
  }

  /// Chọn bộ quảng cáo cho user hiện tại, như `resolveAdProfile` của base
  /// Android. User Premium luôn không có quảng cáo.
  ///
  /// [isMarketingUser] / [isTestAdDevice] = `null` khi chưa có kết quả:
  /// `fullMarketing` chưa biết nguồn thì BASIC; `fullExceptTest` chưa check
  /// thì FULL.
  AdScriptScenario scenarioFor({
    required bool isPremium,
    required bool? isMarketingUser,
    required bool? isTestAdDevice,
  }) {
    if (isPremium) return AdScriptScenario.off;
    return switch (this) {
      off => AdScriptScenario.off,
      fullAll => AdScriptScenario.full,
      fullMarketing =>
        isMarketingUser == true
            ? AdScriptScenario.full
            : AdScriptScenario.basic,
      fullExceptTest =>
        isTestAdDevice == true ? AdScriptScenario.basic : AdScriptScenario.full,
    };
  }

  /// Splash cần chờ attribution Adjust không: chỉ khi bộ quảng cáo phụ thuộc
  /// nguồn user.
  bool get needsAttribution => this == fullMarketing;

  /// Có chạy lượt check máy test (`native_check`) không.
  bool get checksTestDevice => this == fullExceptTest;
}

/// Giá trị `type` của placement: loại vị trí quảng cáo trong app.
enum AdConfigType {
  splash('splash'),
  onboarding('onboarding'),
  inter('inter'),
  banner('banner'),
  resume('resume'),
  native('native'),
  reward('reward'),
  rewardInter('reward_inter');

  const AdConfigType(this.key);
  final String key;

  static AdConfigType? fromKey(Object? value) {
    for (final type in values) {
      if (type.key == value) return type;
    }
    return null;
  }

  /// Các `ad_type` mà loại vị trí này cho phép.
  bool allows(AdConfigFormat format) => switch (this) {
    splash || resume => switch (format) {
      AdConfigFormat.aoa ||
      AdConfigFormat.inter ||
      AdConfigFormat.nativeAsInter ||
      AdConfigFormat.interThenNative => true,
      _ => false,
    },
    inter => switch (format) {
      AdConfigFormat.inter ||
      AdConfigFormat.nativeAsInter ||
      AdConfigFormat.interThenNative => true,
      _ => false,
    },
    banner => switch (format) {
      AdConfigFormat.banner ||
      AdConfigFormat.bannerCollapsible ||
      AdConfigFormat.nativeAsBanner ||
      AdConfigFormat.nativeAsBannerCollap => true,
      _ => false,
    },
    onboarding || native => format == AdConfigFormat.native,
    reward => format == AdConfigFormat.reward,
    rewardInter => format == AdConfigFormat.rewardInter,
  };
}

/// Giá trị `ad_type` của placement: quảng cáo nào và hiện theo luồng nào.
enum AdConfigFormat {
  aoa('aoa'),
  native('native'),
  inter('inter'),
  banner('banner'),
  bannerCollapsible('banner_collapsible'),
  reward('reward'),
  rewardInter('reward_inter'),
  nativeAsInter('native_as_inter'),
  interThenNative('inter_then_native'),
  nativeAsBanner('native_as_banner'),
  nativeAsBannerCollap('native_as_banner_collap');

  const AdConfigFormat(this.key);
  final String key;

  static AdConfigFormat? fromKey(Object? value) {
    for (final format in values) {
      if (format.key == value) return format;
    }
    return null;
  }

  /// Loại Ad Unit cần có trong `ad_ids`, theo thứ tự hiển thị.
  List<AdUnitKind> get unitKinds => switch (this) {
    aoa => const [AdUnitKind.aoa],
    inter => const [AdUnitKind.inter],
    interThenNative => const [AdUnitKind.inter, AdUnitKind.native],
    native ||
    nativeAsInter ||
    nativeAsBanner ||
    nativeAsBannerCollap => const [AdUnitKind.native],
    banner || bannerCollapsible => const [AdUnitKind.banner],
    reward => const [AdUnitKind.reward],
    rewardInter => const [AdUnitKind.rewardInter],
  };

  /// Ad type có dựng native theo template hay không.
  bool get usesNativeTemplate => unitKinds.contains(AdUnitKind.native);

  /// Hiện toàn màn hình kiểu Inter: bị `inter_gap_ms` giới hạn.
  bool get isInterLike =>
      this == inter || this == nativeAsInter || this == interThenNative;
}

/// Loại Ad Unit (key bên trong `ad_ids`).
enum AdUnitKind {
  aoa('aoa'),
  inter('inter'),
  native('native'),
  banner('banner'),
  reward('reward'),
  rewardInter('reward_inter');

  const AdUnitKind(this.key);
  final String key;

  static AdUnitKind? fromKey(String value) {
    for (final kind in values) {
      if (kind.key == value) return kind;
    }
    return null;
  }
}

/// Giá trị `fallback` của luồng Interstitial → Native full.
enum AdFallbackMode {
  /// Vẫn hiện quảng cáo đã tải được.
  showAvailable('show_available'),

  /// Thiếu 1 trong 2 thì bỏ qua cả luồng.
  skip('skip');

  const AdFallbackMode(this.key);
  final String key;
}

/// Kiểu nút xác nhận ở màn Language và nút Next ở Onboarding.
enum AdNextButtonStyle {
  /// Nút có chữ.
  text('text'),

  /// Nút dạng icon.
  icon('icon');

  const AdNextButtonStyle(this.key);
  final String key;
}

/// Vị trí cụm chấm chỉ trang so với nút Next ở Onboarding.
enum AdIndicatorPosition {
  /// Chấm ở trên, nút Next ở dưới cùng.
  above('above'),

  /// Nút Next ở trên, chấm ở dưới cùng.
  below('below'),

  /// Cùng một hàng: chấm bên trái, nút Next bên phải.
  left('left'),

  /// Cùng một hàng: nút Next bên trái, chấm bên phải.
  right('right');

  const AdIndicatorPosition(this.key);
  final String key;
}

/// Nút trên trang native toàn màn hình chèn giữa các trang Onboarding.
enum OnboardingFullCloseButtonStyle {
  x('x', false),
  next('next', true);

  const OnboardingFullCloseButtonStyle(this.key, this.textButton);

  final String key;
  final bool textButton;
}

/// Các key template trong config.
abstract final class AdConfigTemplateKeys {
  /// Template riêng ở gốc file.
  static const templates = 'templates';

  /// Template chính của placement.
  static const placementTemplate = 'template';

  /// Danh sách template của placement khi dùng từ 2 template.
  static const placementTemplates = 'templates';

  static const base = 'base';
}

/// Template gốc config được dùng: đúng danh sách trong tài liệu cấu hình.
/// SDK còn template khác (Card1, LanguageStart1/2…) cho widget dùng trực
/// tiếp, nhưng config không nhận. Tên đọc không phân biệt hoa thường.
enum AdConfigTemplate {
  big1('Big1'),
  big2('Big2'),
  big3('Big3'),
  big4('Big4'),
  big5('Big5'),
  big6('Big6'),
  big7('Big7'),
  big8('Big8'),
  big9('Big9'),
  small1('Small1'),
  small2('Small2'),
  small3('Small3'),
  small4('Small4'),
  small5('Small5'),
  tiny1('Tiny1'),
  tiny2('Tiny2'),
  collap1('Collap1'),
  collap2('Collap2'),
  collap3('Collap3'),
  full1('Full1'),
  full2('Full2'),
  full3('Full3'),
  full4('Full4'),
  full5('Full5');

  const AdConfigTemplate(this.key);
  final String key;

  String get factoryId => switch (this) {
    collap1 => NativeAdType.collap1Expanded.factoryId,
    collap2 => NativeAdType.collap2Expanded.factoryId,
    collap3 => NativeAdType.collap3Expanded.factoryId,
    _ => key,
  };

  /// Template có tên [value] (vd `big1`, `Collap1Expanded`); null nếu không
  /// phải template gốc.
  static AdConfigTemplate? fromKey(String value) {
    final name = value.trim().toLowerCase();
    if (name.isEmpty) return null;
    for (final template in values) {
      if (template.key.toLowerCase() == name ||
          template.factoryId.toLowerCase() == name) {
        return template;
      }
    }
    return null;
  }
}

/// Nhóm template, dùng để kiểm template có hợp với ad type không.
enum AdTemplateGroup {
  big,
  small,
  tiny,
  full,
  collapsible;

  /// Nhóm của template; null với template không thuộc nhóm nào trong tài
  /// liệu cấu hình (vd Card).
  static AdTemplateGroup? ofFactory(String factoryId) =>
      switch (NativeAdTemplate.forFactory(factoryId).skeletonKind) {
        NativeAdSkeletonKind.tiny || NativeAdSkeletonKind.tinyCircle => tiny,
        NativeAdSkeletonKind.small ||
        NativeAdSkeletonKind.smallIcon ||
        NativeAdSkeletonKind.smallIconEnd => small,
        NativeAdSkeletonKind.big || NativeAdSkeletonKind.bigButtonFirst => big,
        NativeAdSkeletonKind.full => full,
        NativeAdSkeletonKind.collapsible => collapsible,
        NativeAdSkeletonKind.card => null,
      };

  /// Nhóm template mà [format] của loại vị trí [type] cho phép.
  static Set<AdTemplateGroup> allowedFor(
    AdConfigType type,
    AdConfigFormat format,
  ) => switch (format) {
    AdConfigFormat.nativeAsInter || AdConfigFormat.interThenNative => {full},
    AdConfigFormat.nativeAsBanner => {small, tiny},
    AdConfigFormat.nativeAsBannerCollap => {collapsible},
    AdConfigFormat.native when type == AdConfigType.onboarding => {full},
    AdConfigFormat.native => {big, small, tiny, full},
    _ => const {},
  };
}
