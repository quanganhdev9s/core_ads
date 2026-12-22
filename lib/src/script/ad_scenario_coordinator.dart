import '../core/config/ad_placement.dart';
import '../core/enums/ad_load_status.dart';
import '../core/config/ad_unit_ids.dart';
import '../core/enums/ad_type.dart';
import '../core/results/ad_failure.dart';
import '../core/results/ad_result.dart';
import '../app_ads.dart';
import '../ads/native/collapse_open_ad.dart';
import '../ads/native/native_ad_style.dart';
import '../ads/native/native_ad_type.dart';
import 'ad_config_enums.dart';
import 'ad_script.dart';
import 'ad_script_diagnostics.dart';

/// App đổi tên placement thành ad unit ID khi chạy với ID test.
typedef AdUnitIdResolver = List<String> Function(String name, AdType type);

/// Biến một placement trong script thành các bước quảng cáo dùng CoreAds.
///
/// Mỗi bước có một [AdPlacement] và một định dạng ad cụ thể. Coordinator
/// chọn ID/factory và quản lý nhịp `step`, còn điều hướng màn hình thuộc
/// app hoặc `AdScenarioController`.
final class AdScenarioCoordinator {
  AdScenarioCoordinator({
    required this.script,
    required this.resolveAdUnitIds,
    String? bannerNativeFactoryId,
    String? expandedCollapseFactoryId,
    AdInterstitialCallCounter? callCounter,
  }) : bannerNativeFactoryId =
           bannerNativeFactoryId ??
           NativeAdFactoryDefaults.bannerNative.factoryId,
       expandedCollapseFactoryId =
           expandedCollapseFactoryId ??
           NativeAdFactoryDefaults.expandedCollapse.factoryId,
       _callCounter = callCounter ?? AdInterstitialCallCounter();

  final AdScript script;
  final AdUnitIdResolver resolveAdUnitIds;

  /// Template mặc định của `native_as_banner` khi placement không có template.
  final String bannerNativeFactoryId;

  /// Template mặc định của `native_as_banner_collap` khi không có template.
  final String expandedCollapseFactoryId;
  final AdInterstitialCallCounter _callCounter;
  // Mỗi key thiếu hoặc sai chỉ log một lần trong vòng đời coordinator.
  final Set<String> _missingKeysLogged = <String>{};
  final Set<String> _invalidKeysLogged = <String>{};

  /// Dựng kế hoạch của placement [key]. Placement tắt, thiếu hoặc sai trả về
  /// plan rỗng để không chặn luồng màn hình.
  ///
  /// [template] chọn 1 phần tử trong `templates` của placement theo tên
  /// template hoặc `desc` (màn nào dùng template nào do app quyết định). Template
  /// khác template chính dùng AdPlacement riêng vì native factory gắn với ad
  /// lúc tải.
  AdScenarioPlan resolve(String key, {String? template}) {
    try {
      return _resolve(key, template);
    } on FormatException catch (error) {
      if (_invalidKeysLogged.add(key)) {
        logAdScriptError(key, error.message);
      }
      final source = script[key];
      return AdScenarioPlan._disabled(key, source);
    }
  }

  AdScenarioPlan _resolve(String key, [String? template]) {
    if (script.scenario == AdScriptScenario.off) {
      return AdScenarioPlan._disabled(key, null);
    }
    final source = script[key];
    if (source == null) {
      if (_missingKeysLogged.add(key)) {
        logAdScriptError(key, 'Placement is missing from the script');
      }
      return AdScenarioPlan._disabled(key, null);
    }
    if (!source.enable) return AdScenarioPlan._disabled(key, source);

    final option = _templateOption(source, template);
    final steps = <AdScenarioStep>[
      for (final branch in source.selectedBranches)
        if (source.unit(branch) case final unit?)
          _step(source, branch, unit.ids, unit.names, option),
    ];
    return AdScenarioPlan._(
      key: key,
      enable: true,
      steps: List.unmodifiable(steps),
      configType: source.configType,
      format: source.configFormat,
      stepCount: source.stepCount,
      fallback: source.fallback,
      customUi: source.customUi,
    );
  }

  /// Phần tử `templates` ứng với [template]; null = dùng template chính.
  AdScriptTemplateOption? _templateOption(
    AdScriptPlacement source,
    String? template,
  ) {
    if (template == null) return null;
    final name = template.trim().toLowerCase();
    for (final option in source.templates) {
      if (option.name.trim().toLowerCase() == name ||
          option.description == template) {
        return identical(option, source.templates.first) ? null : option;
      }
    }
    if (_invalidKeysLogged.add('${source.key}@$template')) {
      logAdScriptError(
        source.key,
        'template $template is not in its templates list',
        action: 'main template used',
      );
    }
    return null;
  }

  AdScenarioStep _step(
    AdScriptPlacement source,
    String branch,
    List<String> unitIds,
    List<String> names, [
    AdScriptTemplateOption? option,
  ]) {
    final key = source.key;
    final type = _typeForBranch(branch);
    final ids = <String>[...unitIds];
    if (ids.isEmpty) {
      for (final name in names) {
        try {
          ids.addAll(resolveAdUnitIds(name, type));
        } catch (error) {
          throw FormatException(
            '$key.$branch could not resolve ad unit $name: $error',
          );
        }
      }
    }
    final usable = ids.where((id) => id.trim().isNotEmpty).toList();
    if (usable.isEmpty) {
      throw FormatException('$key.$branch has no resolved ad unit IDs');
    }
    final isNative = type == AdType.native;
    final variant = isNative ? option : null;
    final native = isNative ? _nativeFor(source, variant) : null;
    return AdScenarioStep(
      branch: branch,
      placement: AdPlacement(
        key: variant == null ? '$key.$branch' : '$key.$branch@${variant.name}',
        type: type,
        nativeFactoryId: native?.factoryId,
        nativeStyle: native?.style,
      ),
      ids: List.unmodifiable(usable),
      refreshRate: type == AdType.native || type == AdType.banner
          ? source.refreshRate
          : null,
      waitTime: source.waitTime,
      stepCount: type == AdType.interstitial ? source.stepCount : null,
      collapseOpenAd:
          type == AdType.native &&
              source.configFormat == AdConfigFormat.nativeAsBannerCollap
          ? source.collapseOpenAd
          : CollapseOpenAdPolicy.off,
      collapsiblePosition: source.collapsiblePosition,
    );
  }

  /// Factory + style native của placement (hoặc phần tử [variant] trong
  /// `templates` của nó). Không chọn được template thì mặc định theo ad type;
  /// không có style riêng thì style đè của template gốc đó (như base Android,
  /// vd `"Big1": {"cta_bg": …}` đổi cả native đang dùng Big1 mặc định).
  ({String factoryId, NativeAdStyle? style}) _nativeFor(
    AdScriptPlacement source,
    AdScriptTemplateOption? variant,
  ) {
    final chosen = variant == null ? source.nativeTemplate : variant.factoryId;
    final factoryId = chosen?.isNotEmpty == true
        ? chosen!
        : _defaultNativeFactoryIdFor(source);
    final style = variant == null ? source.nativeStyle : variant.style;
    return (
      factoryId: factoryId,
      style: style ?? script.builtInStyles[factoryId],
    );
  }

  /// Template mặc định theo ad type, khi JSON không có hoặc ghi sai.
  String _defaultNativeFactoryIdFor(AdScriptPlacement source) {
    return switch (source.configFormat) {
      AdConfigFormat.nativeAsInter || AdConfigFormat.interThenNative =>
        NativeAdFactoryDefaults.fullScreen.factoryId,
      AdConfigFormat.nativeAsBanner => bannerNativeFactoryId,
      AdConfigFormat.nativeAsBannerCollap => expandedCollapseFactoryId,
      _ when source.configType == AdConfigType.onboarding =>
        NativeAdFactoryDefaults.fullScreen.factoryId,
      _ => NativeAdFactoryDefaults.native.factoryId,
    };
  }

  /// Plan hiện bù ở placement [key] khi Splash không hiện được quảng cáo
  /// (`settings.splash_fallback`), như base Android:
  /// - placement đang bật: hiện theo `ad_type` của nó (inter / inter rồi
  ///   native / native toàn màn), cùng `fallback`, `template` như lần thường;
  /// - placement đang tắt (hoặc `ad_type` không có inter lẫn native): 1
  ///   Interstitial thường bằng `ad_ids.inter` của placement.
  ///
  /// Plan rỗng (và log lỗi) nếu [key] không nằm trong `splash_fallback`,
  /// placement không phải `type: inter`, hoặc cần inter thường mà thiếu ID.
  AdScenarioPlan resolveSplashFallback(String key) {
    final source = script[key];
    if (script.scenario == AdScriptScenario.off ||
        !script.settings.splashFallback.contains(key)) {
      return AdScenarioPlan._disabled(key, source);
    }
    try {
      if (source == null) {
        throw const FormatException('splash_fallback placement is missing');
      }
      if (source.configType != AdConfigType.inter) {
        throw FormatException(
          'splash_fallback needs a placement of type inter, '
          'got ${source.configType?.key}',
        );
      }
      if (source.enable) {
        final plan = _resolve(key);
        if (plan.isEnabled &&
            (plan.interstitial != null || plan.native != null)) {
          return plan;
        }
      }
      final ids = source.adIds[AdUnitKind.inter] ?? const <String>[];
      if (ids.isEmpty && !script.useTestIds) {
        throw const FormatException('splash_fallback needs ad_ids.inter');
      }
      final step = script.useTestIds
          ? _step(source, 'inter', const [], [key])
          : _step(source, 'inter', ids, const []);
      return AdScenarioPlan._(
        key: key,
        enable: true,
        steps: [step],
        configType: AdConfigType.inter,
        format: AdConfigFormat.inter,
        stepCount: 1,
        fallback: AdFallbackMode.showAvailable,
        customUi: false,
      );
    } on FormatException catch (error) {
      if (_invalidKeysLogged.add('splash_fallback:$key')) {
        logAdScriptError(key, error.message, action: 'splash fallback skipped');
      }
      return AdScenarioPlan._disabled(key, source);
    }
  }

  /// Khoá [AdPlacement] của lượt tải `native_check`: riêng, không trùng slot
  /// nào (kể cả khi app có slot dùng placement `native_check`).
  static const nativeCheckPlacementKey = '${AdScript.nativeCheckKey}.check';

  /// Bước tải native để nhận diện máy test, như `NativeAds.preloadCheck` của
  /// base Android: chỉ có khi `ads_profile = 3`, bộ đang chạy không phải off và
  /// JSON có `native_check` dùng được ([AdScript.nativeCheck]). Placement của
  /// bước dùng template của chính `native_check`; nơi dùng lại ad vẽ lại bằng
  /// template của nó.
  late final AdScenarioStep? nativeCheckStep = _nativeCheckStep();

  AdScenarioStep? _nativeCheckStep() {
    if (!script.profile.checksTestDevice ||
        script.scenario == AdScriptScenario.off) {
      return null;
    }
    final source = script.nativeCheck;
    final unit = source?.unit('native');
    if (source == null || unit == null) return null;
    try {
      final step = _step(source, 'native', unit.ids, unit.names);
      return AdScenarioStep(
        branch: step.branch,
        placement: AdPlacement(
          key: nativeCheckPlacementKey,
          type: AdType.native,
          nativeFactoryId: step.placement.nativeFactoryId,
          nativeStyle: step.placement.nativeStyle,
        ),
        ids: step.ids,
      );
    } on FormatException catch (error) {
      if (_invalidKeysLogged.add(nativeCheckPlacementKey)) {
        logAdScriptError(
          AdScript.nativeCheckKey,
          error.message,
          action: 'test device check skipped',
        );
      }
      return null;
    }
  }

  /// Gom ID của các bước hợp lệ để truyền vào [CoreAds.initialize].
  AdUnitIds buildAdUnitIds() {
    final values = <AdPlacement, AdUnitId>{};
    void add(AdScenarioPlan plan) {
      for (final step in plan.steps) {
        if (step.ids.isEmpty) continue;
        values[step.placement] = step.ids.length == 1
            ? AdUnitId.single(step.ids.first)
            : AdUnitId.waterfall(step.ids);
      }
    }

    for (final entry in script.placements.entries) {
      add(resolve(entry.key));
      for (final option in entry.value.templates.skip(1)) {
        add(resolve(entry.key, template: option.name));
      }
    }
    for (final key in script.settings.splashFallback) {
      add(resolveSplashFallback(key));
    }
    if (nativeCheckStep case final step?) {
      values[step.placement] = step.ids.length == 1
          ? AdUnitId.single(step.ids.first)
          : AdUnitId.waterfall(step.ids);
    }
    return AdUnitIds.typed(values);
  }

  /// Tải song song các bước được bật của key; không tăng bộ đếm `step`.
  /// [onlyType] chỉ tải một định dạng, ví dụ native trong luồng inter + native.
  Future<Map<AdPlacement, AdResult<void>>> preload(
    String key, {
    AdType? onlyType,
    String? template,
  }) async {
    final plan = resolve(key, template: template);
    if (!plan.isEnabled ||
        plan.configType == AdConfigType.onboarding &&
            (script[key]?.pages.isEmpty ?? true)) {
      return <AdPlacement, AdResult<void>>{};
    }
    final steps = plan.steps.where(
      (step) => onlyType == null || step.placement.type == onlyType,
    );
    // Có inter Splash về muộn để hiện trước: không tải thêm inter của key.
    final lateSplashInter = lateSplashInterFor(plan);
    final entries = await Future.wait(
      steps.map((step) async {
        final placement = step.placement;
        if (lateSplashInter != null && placement.type == AdType.interstitial) {
          return MapEntry(placement, const AdResult<void>.success(null));
        }
        try {
          return MapEntry(placement, await CoreAds.load(placement));
        } catch (error) {
          return MapEntry(
            placement,
            AdResult<void>.failure(
              AdFailure.unknown('Could not preload ${placement.key}', error),
            ),
          );
        }
      }),
    );
    return Map.fromEntries(entries);
  }

  /// Inter Splash về muộn mà [plan] nên hiện trước ad của chính nó, như base
  /// Android: Splash hết `splash_timeout_ms` rồi ad mới về, Splash chỉ hiện
  /// một lần nên ad đó nằm tới hết hạn mà không chỗ nào dùng. Chỉ áp cho
  /// placement `type: inter` lặp lại; placement trong `splash_fallback` (đã có
  /// lần hiện bù riêng) thì không. Trả placement inter của Splash (placement
  /// `type: splash`) đang có ad sẵn; null nếu không có.
  AdPlacement? lateSplashInterFor(AdScenarioPlan plan) {
    if (plan.configType != AdConfigType.inter ||
        plan.interstitial == null ||
        script.settings.splashFallback.contains(plan.key)) {
      return null;
    }
    for (final MapEntry(:key, :value) in script.placements.entries) {
      if (value.configType != AdConfigType.splash) continue;
      final step = resolve(key).interstitial;
      if (step != null && CoreAds.hasInterstitialAd(step.placement)) {
        return step.placement;
      }
    }
    return null;
  }

  /// Inter [placement] sắp hiện (khoảng nghỉ cho phép, hoặc
  /// [ignoreCooldown]): lấy ad đã tải mà chưa hiện của inter khác cùng chuỗi
  /// ID nếu chưa có ad, hoặc của [preferAdOf] (inter Splash về muộn) trước
  /// ([CoreAds.takeLoadedAd]). Khoảng nghỉ chưa hết thì không lấy: lần này
  /// không hiện, ad để nguyên cho chỗ khác.
  void takeLoadedInterstitial(
    AdPlacement placement, {
    AdPlacement? preferAdOf,
    bool ignoreCooldown = false,
  }) {
    if (ignoreCooldown || CoreAds.canAttemptShow(placement)) {
      CoreAds.takeLoadedAd(placement, preferAdOf: preferAdOf);
    }
  }

  /// Ghi 1 lần app gọi placement [key] và cho biết lần này có tới nhịp
  /// `step` không ("cứ n lần gọi mới hiện 1 lần").
  ///
  /// Chỉ placement `type: inter` có nhịp; loại khác luôn trả true và không
  /// đếm. Mỗi placement có bộ đếm riêng, giữ qua các lần cập nhật script.
  bool takeStep(String key) {
    final source = script[key];
    if (source == null || source.configType != AdConfigType.inter) {
      return true;
    }
    return _callCounter.record(key) % source.stepCount == 0;
  }

  /// Trả lại lượt đếm của lần gọi [key] vừa tới nhịp nhưng ad không hiện
  /// (bị chặn khoảng cách, không tải được), để lần gọi sau thử lại.
  void undoStep(String key) {
    if (script[key]?.configType == AdConfigType.inter) {
      _callCounter.undo(key);
    }
  }

  /// Đếm nhịp `step` của [key] rồi hiện bước inter của nó.
  ///
  /// Lần chưa đến nhịp trả `step_count_skipped`; lần đến nhịp trả kết quả
  /// show thực tế (show lỗi thì lượt đếm được trả lại). Không kiểm `inter_gap_ms` trước và không mở native tiếp
  /// theo; luồng đầy đủ nằm ở `AdScenarioController.showFullscreenAds`.
  /// [onBeforeShow] chỉ chạy khi ad sẵn sàng và sắp được show.
  /// [onShown] chỉ áp dụng cho lần show này khi SDK xác nhận ad đã hiện.
  /// [onShowStarted] chạy ngay sau khi gửi lệnh show, không đợi ad đóng.
  Future<AdResult<void>> showInterstitial(
    String key, {
    bool loadIfNeeded = false,
    Future<AdResult<void>> Function(AdPlacement placement)? loadAd,
    void Function()? onShown,
    void Function(AdPlacement placement)? onShowStarted,
    Future<void> Function(AdPlacement placement)? onBeforeShow,
  }) {
    final plan = resolve(key);
    final step = plan.interstitial;
    if (step == null) {
      return Future.value(
        const AdResult.failure(
          AdFailure(
            code: 'no_interstitial_step',
            message: 'This ad scenario has no interstitial step.',
          ),
        ),
      );
    }
    if (!takeStep(key)) return Future.value(stepSkipped(key));
    return showInterstitialStep(
      step,
      preferAdOf: lateSplashInterFor(plan),
      loadIfNeeded: loadIfNeeded,
      loadAd: loadAd,
      onShown: onShown,
      onShowStarted: onShowStarted,
      onBeforeShow: onBeforeShow,
    ).then((result) {
      if (result.isFailure) undoStep(key);
      return result;
    });
  }

  /// Kết quả của 1 lần gọi chưa tới nhịp `step`.
  AdResult<void> stepSkipped(String key) {
    final count = _callCounter.countFor(key);
    final stepCount = script[key]?.stepCount ?? 1;
    return AdResult.failure(
      AdFailure(
        code: 'step_count_skipped',
        message: '$key skipped at call $count of every $stepCount.',
      ),
    );
  }

  /// Hiện 1 bước inter đã resolve sẵn, không đếm nhịp `step`.
  ///
  /// Hiện được (khoảng nghỉ cho phép) mà bước chưa có ad thì lấy ad chưa hiện
  /// của placement inter khác cùng chuỗi ID ([CoreAds.takeLoadedAd]) trước
  /// khi tải. [preferAdOf]: inter Splash về muộn ([lateSplashInterFor]) được
  /// lấy trước, kể cả khi bước đã có ad (ad của bước sang Splash). Sự kiện
  /// của ad tính cho placement của bước. [onBeforeShow] nhận placement của
  /// bước.
  Future<AdResult<void>> showInterstitialStep(
    AdScenarioStep step, {
    bool loadIfNeeded = false,
    Future<AdResult<void>> Function(AdPlacement placement)? loadAd,
    void Function()? onShown,
    void Function(AdPlacement placement)? onShowStarted,
    Future<void> Function(AdPlacement placement)? onBeforeShow,
    bool ignoreCooldown = false,
    AdPlacement? preferAdOf,
  }) async {
    takeLoadedInterstitial(
      step.placement,
      preferAdOf: preferAdOf,
      ignoreCooldown: ignoreCooldown,
    );
    // Bỏ qua khoảng nghỉ thì chỉ cần ad đã tải (canShow còn tính khoảng nghỉ).
    final ready = ignoreCooldown
        ? CoreAds.getStatus(step.placement) == AdLoadStatus.ready
        : CoreAds.canShow(step.placement);
    if (loadIfNeeded && !ready) {
      final loadResult = await (loadAd ?? CoreAds.load)(step.placement);
      if (loadResult.isFailure) return loadResult;
    }
    if (onBeforeShow != null) await onBeforeShow(step.placement);
    final showing = CoreAds.showInterstitial(
      step.placement,
      onShown: onShown,
      ignoreCooldown: ignoreCooldown,
    );
    onShowStarted?.call(step.placement);
    return showing;
  }
}

/// Giữ số lần app gọi từng placement inter trong một phiên app.
final class AdInterstitialCallCounter {
  final Map<String, int> _counts = <String, int>{};

  int record(String key) =>
      _counts.update(key, (count) => count + 1, ifAbsent: () => 1);

  int countFor(String key) => _counts[key] ?? 0;

  /// Bỏ 1 lần gọi vừa ghi của [key].
  void undo(String key) {
    final count = _counts[key];
    if (count == null) return;
    if (count <= 1) {
      _counts.remove(key);
    } else {
      _counts[key] = count - 1;
    }
  }
}

/// Kế hoạch của một placement sau khi giải quyết các nhánh quảng cáo.
///
/// Plan có thể có nhiều bước, ví dụ inter rồi native toàn màn hình, hoặc
/// không có bước nào khi placement tắt/sai.
final class AdScenarioPlan {
  const AdScenarioPlan._({
    required this.key,
    required this.enable,
    required this.steps,
    required this.stepCount,
    required this.fallback,
    required this.customUi,
    this.configType,
    this.format,
  });

  factory AdScenarioPlan._disabled(String key, AdScriptPlacement? source) =>
      AdScenarioPlan._(
        key: key,
        enable: false,
        steps: const [],
        stepCount: source?.stepCount ?? 1,
        fallback: source?.fallback ?? AdFallbackMode.showAvailable,
        customUi: source?.customUi ?? false,
        configType: source?.configType,
        format: source?.configFormat,
      );

  final String key;

  /// `enable` của placement ở bộ đang chạy.
  final bool enable;
  final List<AdScenarioStep> steps;

  /// `type` của placement.
  final AdConfigType? configType;

  /// `ad_type` của placement.
  final AdConfigFormat? format;

  /// `step`: cứ n lần gọi mới hiện 1 lần (placement type inter).
  final int stepCount;

  /// `fallback` của luồng Interstitial → Native full.
  final AdFallbackMode fallback;

  /// `custom_ui` của placement resume: app dùng màn Welcome Back riêng.
  final bool customUi;

  bool get isEnabled => enable && steps.isNotEmpty;

  /// Luồng toàn màn hình kiểu Inter (inter, native_as_inter,
  /// inter_then_native): bị `inter_gap_ms` chặn và tính như 1 lần Inter.
  bool get isInterLike => format?.isInterLike ?? false;

  /// Placement đại diện cho luồng khi kiểm và ghi khoảng cách giữa các quảng
  /// cáo toàn màn hình: `<key>.inter` cho luồng kiểu Inter (trùng bước inter
  /// nếu có, để `inter_gap_ignore` áp đúng), bước App Open cho `aoa`.
  AdPlacement? get gapPlacement {
    if (isInterLike) {
      return interstitial?.placement ??
          AdPlacement(key: '$key.inter', type: AdType.interstitial);
    }
    return appOpen?.placement;
  }

  /// Cách dựng ad trong màn hình với placement type banner; null với các
  /// loại khác.
  AdInlineMode? get inlineMode {
    if (!enable || configType != AdConfigType.banner) return null;
    return switch (format) {
      AdConfigFormat.banner => AdInlineMode.banner,
      AdConfigFormat.bannerCollapsible => AdInlineMode.adMobCollapsibleBanner,
      AdConfigFormat.nativeAsBanner => AdInlineMode.native,
      AdConfigFormat.nativeAsBannerCollap => AdInlineMode.collapsibleNative,
      _ => null,
    };
  }

  /// `collapsible_position` của placement đang bật có thu gọn: hướng neo của
  /// collapsible banner AdMob (`banner_collapsible`) hoặc mép mà native thu gọn
  /// bám vào (`native_as_banner_collap`). [AdCollapsiblePosition.top]: app đặt
  /// slot ở đầu màn; [AdCollapsiblePosition.bottom]: ở chân màn. Null với ad
  /// type khác hoặc khi tắt: app đặt slot theo thiết kế màn.
  AdCollapsiblePosition? get collapsiblePosition => switch (inlineMode) {
    AdInlineMode.collapsibleNative => native?.collapsiblePosition,
    AdInlineMode.adMobCollapsibleBanner => banner?.collapsiblePosition,
    _ => null,
  };

  AdScenarioStep? get interstitial => _first(AdType.interstitial);
  AdScenarioStep? get native => _first(AdType.native);
  AdScenarioStep? get banner => _first(AdType.banner);
  AdScenarioStep? get appOpen => _first(AdType.appOpen);

  /// Bước quảng cáo thưởng: rewarded (`reward`) hoặc rewarded interstitial
  /// (`reward_inter`).
  AdScenarioStep? get reward =>
      _first(AdType.rewarded) ?? _first(AdType.rewardedInterstitial);

  AdScenarioStep? _first(AdType type) {
    for (final step in steps) {
      if (step.placement.type == type) return step;
    }
    return null;
  }
}

/// Các kiểu hiển thị tại một vị trí ad nằm trong màn hình app.
enum AdInlineMode {
  /// `banner`: banner thường.
  banner,

  /// `banner_collapsible`: collapsible banner của AdMob, neo theo
  /// `collapsible_position`.
  adMobCollapsibleBanner,

  /// `native_as_banner`: native nhỏ ở ô banner.
  native,

  /// `native_as_banner_collap`: native mở rộng, thu gọn về native nhỏ.
  collapsibleNative,
}

/// Một bước ad cụ thể: placement, ID ứng viên và chính sách hiển thị đi kèm.
final class AdScenarioStep {
  const AdScenarioStep({
    required this.branch,
    required this.placement,
    required this.ids,
    this.collapseOpenAd = CollapseOpenAdPolicy.off,
    this.refreshRate,
    this.waitTime,
    this.stepCount,
    this.collapsiblePosition = AdCollapsiblePosition.bottom,
  });

  final String branch;
  final AdPlacement placement;
  final List<String> ids;
  final Duration? refreshRate;
  final Duration? waitTime;
  final int? stepCount;

  /// `open_ad_*` của native thu gọn được; [CollapseOpenAdPolicy.off] với mọi
  /// bước khác.
  final CollapseOpenAdPolicy collapseOpenAd;

  /// `collapsible_position` của placement (chỉ có nghĩa với
  /// `banner_collapsible` và `native_as_banner_collap`). `CoreAdSlot` dùng để
  /// căn phần thu gọn; app đọc qua [AdScenarioPlan.collapsiblePosition] để đặt
  /// slot.
  final AdCollapsiblePosition collapsiblePosition;
}

/// Xác định định dạng ad từ tên nhánh đã được chọn trong script.
AdType _typeForBranch(String branch) {
  if (branch == 'app_open') return AdType.appOpen;
  if (branch == 'reward_inter') return AdType.rewardedInterstitial;
  if (branch == 'reward') return AdType.rewarded;
  if (branch.startsWith('inter')) return AdType.interstitial;
  if (branch.startsWith('banner')) return AdType.banner;
  if (branch.startsWith('native')) return AdType.native;
  throw FormatException('Unknown ad unit branch: $branch');
}
