import 'anchored_adaptive_size.dart';

/// Supported fixed banner sizes.
enum BannerAdSize {
  /// Standard 320x50 banner.
  banner,

  /// Large 320x100 banner.
  largeBanner,

  /// Medium rectangle 300x250 banner.
  mediumRectangle,

  /// Full banner 468x60.
  fullBanner,

  /// Leaderboard 728x90.
  leaderboard,

  /// Anchored adaptive banner with app-provided width.
  anchoredAdaptive,
}

/// `collapsible_position` của `banner_collapsible` và `native_as_banner_collap`:
/// lúc thu gọn, banner / native nhỏ nằm ở mép nào của khung lúc mở rộng. App
/// đặt slot ở cùng phía màn hình để phần mở rộng bung về giữa màn. Với
/// collapsible banner của AdMob, đây là hướng neo gửi trong request.
enum AdCollapsiblePosition {
  /// Thu gọn về mép dưới; slot ở chân màn hình.
  bottom('bottom'),

  /// Thu gọn về mép trên; slot ở đầu màn hình.
  top('top');

  const AdCollapsiblePosition(this.key);
  final String key;
}

/// Banner ad rendering configuration for one placement.
class BannerAdConfig {
  /// Creates banner ad configuration.
  const BannerAdConfig({
    this.size = BannerAdSize.banner,
    this.width,
    this.height,
    this.collapsible = false,
    this.collapsiblePosition = AdCollapsiblePosition.bottom,
  });

  /// Creates a standard 320x50 banner config.
  const BannerAdConfig.banner() : this(size: BannerAdSize.banner);

  /// Creates a large 320x100 banner config.
  const BannerAdConfig.largeBanner() : this(size: BannerAdSize.largeBanner);

  /// Creates a medium rectangle 300x250 banner config.
  const BannerAdConfig.mediumRectangle()
    : this(size: BannerAdSize.mediumRectangle);

  /// Creates a full 468x60 banner config.
  const BannerAdConfig.fullBanner() : this(size: BannerAdSize.fullBanner);

  /// Creates a leaderboard 728x90 banner config.
  const BannerAdConfig.leaderboard() : this(size: BannerAdSize.leaderboard);

  /// Creates an anchored adaptive banner config.
  const BannerAdConfig.anchoredAdaptive({double? width, double? height})
    : this(size: BannerAdSize.anchoredAdaptive, width: width, height: height);

  /// Whether this config needs the widget to resolve its runtime width.
  bool get needsResolvedWidth =>
      size == BannerAdSize.anchoredAdaptive && width == null;

  /// Returns this config with [width] when an adaptive width is not set yet.
  BannerAdConfig resolveWidth(double width) {
    if (!needsResolvedWidth) {
      return this;
    }

    return BannerAdConfig(
      size: BannerAdSize.anchoredAdaptive,
      width: width,
      height: height,
      collapsible: collapsible,
      collapsiblePosition: collapsiblePosition,
    );
  }

  BannerAdConfig withCollapsible(
    bool enabled, {
    AdCollapsiblePosition? position,
  }) => BannerAdConfig(
    size: enabled && size == BannerAdSize.banner
        ? BannerAdSize.anchoredAdaptive
        : size,
    width: width,
    height: height,
    collapsible: enabled,
    collapsiblePosition: position ?? collapsiblePosition,
  );

  /// Fixed banner size used by the ad network.
  final BannerAdSize size;

  /// Optional widget width override used by loading/error placeholders.
  final double? width;

  /// Optional widget height override used by loading/error placeholders.
  final double? height;

  /// Gửi yêu cầu banner AdMob dạng collapsible.
  final bool collapsible;

  /// Phía neo của collapsible banner; phần mở rộng bung về giữa màn hình.
  final AdCollapsiblePosition collapsiblePosition;

  /// Default logical width for the configured fixed size.
  double get defaultWidth {
    return switch (size) {
      BannerAdSize.banner => 320,
      BannerAdSize.largeBanner => 320,
      BannerAdSize.mediumRectangle => 300,
      BannerAdSize.fullBanner => 468,
      BannerAdSize.leaderboard => 728,
      BannerAdSize.anchoredAdaptive => width ?? 320,
    };
  }

  /// Default logical height for the configured fixed size.
  double get defaultHeight {
    return switch (size) {
      BannerAdSize.banner => 50,
      BannerAdSize.largeBanner => 100,
      BannerAdSize.mediumRectangle => 250,
      BannerAdSize.fullBanner => 60,
      BannerAdSize.leaderboard => 90,
      // Khung chờ cao như shimmer banner của base Android (60dp); banner
      // adaptive thật cao khoảng 50–90dp tuỳ máy.
      BannerAdSize.anchoredAdaptive => height ?? 60,
    };
  }

  /// Widget width used by default placeholders.
  double get resolvedWidth => width ?? defaultWidth;

  /// Widget height used by default placeholders.
  double get resolvedHeight => height ?? defaultHeight;

  /// Resolves the exact Google anchored adaptive banner height for [width].
  ///
  /// This calls the Google Mobile Ads SDK. It is intended for
  /// [BannerAdSize.anchoredAdaptive]; other banner sizes return
  /// [heightForWidth].
  Future<double?> googleAnchoredAdaptiveHeightForWidth(double width) async {
    if (height != null) {
      return height!;
    }

    if (!width.isFinite || width <= 0) {
      return null;
    }

    // Cùng cỡ với banner được tải (`GoogleAdsService._bannerAdSize`).
    final adSize = await anchoredAdaptiveBannerAdSize(width);
    return adSize?.height.toDouble();
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is BannerAdConfig &&
            other.size == size &&
            other.width == width &&
            other.height == height &&
            other.collapsible == collapsible &&
            other.collapsiblePosition == collapsiblePosition;
  }

  @override
  int get hashCode =>
      Object.hash(size, width, height, collapsible, collapsiblePosition);
}
