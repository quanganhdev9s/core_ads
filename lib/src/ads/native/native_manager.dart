import 'dart:async';

import '../../core/cache/ad_expiry.dart';
import '../../core/config/ad_placement.dart';
import '../../core/enums/ad_load_status.dart';
import '../../core/results/ad_failure.dart';
import '../../core/results/ad_result.dart';
import '../../services/ads_service.dart';
import '../../managers/ad_manager.dart';
import '../../consent/consent_manager.dart';

/// Manages native ad loading and cache state.
class NativeManager implements AdManager {
  /// Creates a native ad manager.
  NativeManager({
    required this.service,
    required this.consentManager,
    required this.placement,
    Duration expiration = AdExpiry.defaultTtl,
    DateTime Function()? now,
    this.takeReusable,
  }) : _expiry = AdExpiry(ttl: expiration, now: now);

  final AdsService service;
  final ConsentManager consentManager;
  final AdPlacement placement;

  /// Lấy ad đã tải sẵn ở chỗ khác trước khi gửi request (ad của
  /// `native_check`, ad bị trả về của placement khác cùng chuỗi ID). Trả giờ
  /// tải gốc của ad nhận được, null = không có ad để lấy, tải như thường.
  final Future<DateTime?> Function()? takeReusable;

  final AdExpiry _expiry;

  AdLoadStatus _status = AdLoadStatus.idle;
  Future<AdResult<void>>? _loadFuture;
  bool _disposed = false;

  /// Ad đang giữ đã được đưa cho widget hiển thị.
  bool _rendered = false;

  /// Ad đang giữ đã được SDK tính impression.
  bool _impressed = false;

  /// Widget cuối cùng dùng placement đã rời đi ([release]) và từ đó chưa ai
  /// gọi tải lại placement: ad đang giữ (hoặc đang tải) không còn màn nào chờ.
  bool _returned = false;

  /// Lượt chuyển ad đang giữ sang placement khác ([lend]).
  Future<bool>? _lending;

  /// Ad quá hạn dùng, hoặc đã có impression mà màn hiện nó đã đóng, được báo
  /// là `idle` để widget / luồng tải lại ad mới. Đang chuyển ad sang placement
  /// khác thì báo `loading`.
  @override
  AdLoadStatus get status => _lending != null
      ? AdLoadStatus.loading
      : isExpired || isSpent
      ? AdLoadStatus.idle
      : _status;

  @override
  bool get canShow => false;

  /// Whether a native ad is available for rendering.
  bool get hasCachedNativeAd =>
      _lending == null &&
      _status == AdLoadStatus.ready &&
      !isExpired &&
      !isSpent;

  /// Ad đang giữ đã có impression.
  bool get isImpressed => _status == AdLoadStatus.ready && _impressed;

  /// Ad đã có impression và không còn gắn vào widget nào ([release]): hiện lại
  /// không có impression mới, lần tải sau bỏ nó và lấy ad mới.
  bool get isSpent => isImpressed && !_rendered;

  /// Ad đã tải, chưa gắn vào widget nào, và đã quá hạn dùng ([AdExpiry]).
  ///
  /// Ad đã gắn vào widget không tính hạn: bỏ nó sẽ làm mất ad đang hiện.
  bool get isExpired =>
      _status == AdLoadStatus.ready && !_rendered && _expiry.isExpired;

  /// Lúc ad đang giữ tải xong; null khi không có ad sẵn.
  DateTime? get loadedAt => hasCachedNativeAd ? _expiry.loadedAt : null;

  /// Ad đang giữ đã chuyển sang placement khác: không giữ nữa nhưng không huỷ
  /// ad của SDK (chỗ nhận giữ nó).
  void markTransferred() {
    _status = AdLoadStatus.idle;
    _rendered = false;
    _impressed = false;
    _returned = false;
    _expiry.reset();
  }

  /// Ad đang giữ cho placement khác cùng chuỗi ID lấy được: ad đã bị trả về
  /// ([release]) mà chưa có impression, còn hạn, không gắn vào widget nào, và
  /// placement chưa được gọi tải lại. Ad vừa tải sẵn cho màn sắp mở (vd native
  /// sau inter) không cho lấy: màn đó đang chờ nó.
  bool get canLend =>
      _returned &&
      !_disposed &&
      _loadFuture == null &&
      !_rendered &&
      !_impressed &&
      hasCachedNativeAd;

  /// Cho placement khác lấy ad đang giữ: [move] chuyển ad ở service. Trong
  /// lúc chờ, ad không đưa cho widget nào và lượt tải của placement này đợi
  /// kết quả. Trả giờ tải gốc khi đã chuyển; null khi không chuyển được (ad ở
  /// lại).
  Future<DateTime?> lend(Future<bool> Function() move) async {
    if (!canLend) return null;
    final loadedAt = _expiry.loadedAt;
    final lending = move().catchError((Object _) => false);
    _lending = lending;
    final moved = await lending;
    if (identical(_lending, lending)) _lending = null;
    if (!moved || loadedAt == null) return null;
    markTransferred();
    return loadedAt;
  }

  /// Ghi nhận ad đang giữ được đưa cho widget hiển thị; từ đây ad không còn
  /// tính hạn dùng.
  void markRendered() {
    if (_status == AdLoadStatus.ready) {
      _rendered = true;
      _returned = false;
    }
  }

  /// SDK báo impression cho ad đang giữ.
  void markImpressed() {
    if (_status == AdLoadStatus.ready) _impressed = true;
  }

  /// Widget cuối cùng hiện ad này đã rời đi (màn đóng, ô đổi placement), như
  /// `NativeAds.release` của base Android: ad chưa có impression ở lại cho
  /// lần sau, hạn dùng tính tiếp từ giờ tải gốc; ad đã có impression thì
  /// thành [isSpent]. Gọi nhiều lần cũng như một lần.
  ///
  /// Trả true khi ad đang giữ đã có impression (nên bỏ đi luôn).
  bool release() {
    _rendered = false;
    _returned = true;
    return isSpent;
  }

  /// Còn gì để chuyển sang manager của lần khởi tạo sau ([adopt]): ad đã tải
  /// còn hạn, hoặc lượt tải đang chạy.
  bool get canHandOver =>
      _lending == null &&
      ((_status == AdLoadStatus.ready && !isExpired && !isSpent) ||
          _loadFuture != null);

  /// Nhận ad đã tải, hoặc lượt tải đang chạy, của [previous]: manager cùng
  /// placement, cùng chuỗi ID của lần khởi tạo trước (CoreAds khởi tạo lại
  /// với cùng service). Giữ giờ tải gốc của ad.
  ///
  /// Ad đang gắn vào widget (chưa trả) vẫn tính là đang gắn, impression giữ
  /// nguyên.
  void adopt(NativeManager previous) {
    void copy() {
      if (_disposed) return;
      _status = previous._status;
      final loadedAt = previous._expiry.loadedAt;
      loadedAt == null ? _expiry.reset() : _expiry.markLoadedAt(loadedAt);
      _rendered = previous._rendered;
      _impressed = previous._impressed;
      _returned = previous._returned;
    }

    final pending = previous._loadFuture;
    if (pending == null) return copy();
    _status = AdLoadStatus.loading;
    late final Future<AdResult<void>> adopted;
    Future<AdResult<void>> follow() async {
      try {
        return await pending;
      } finally {
        if (identical(_loadFuture, adopted)) {
          _loadFuture = null;
          copy();
        }
      }
    }

    adopted = follow();
    _loadFuture = adopted;
  }

  @override
  Future<AdResult<void>> load() async {
    if (_disposed) {
      return const AdResult.failure(
        AdFailure(code: 'load_cancelled', message: 'Native ad load cancelled'),
      );
    }
    if (!consentManager.canRequestAds) {
      _status = AdLoadStatus.failed;
      return const AdResult.failure(AdFailure.consentDenied());
    }

    // Placement được gọi tải lại: ad của nó lại có màn chờ.
    _returned = false;
    // Ad đang được chuyển sang placement khác: chờ xong rồi tính lại.
    if (_lending case final lending?) {
      await lending;
      return load();
    }

    if (_status == AdLoadStatus.ready) {
      if (!isExpired && !isSpent) return const AdResult.success(null);
      _discardExpired();
    }

    final existingLoad = _loadFuture;
    if (existingLoad != null) {
      return existingLoad;
    }

    final loadFuture = _load();
    _loadFuture = loadFuture;

    try {
      return await loadFuture;
    } finally {
      if (identical(_loadFuture, loadFuture)) {
        _loadFuture = null;
      }
    }
  }

  Future<AdResult<void>> _load() async {
    _status = AdLoadStatus.loading;
    _rendered = false;
    _impressed = false;
    _expiry.reset();
    if (takeReusable case final take?) {
      final loadedAt = await take();
      if (_disposed) {
        return const AdResult.failure(
          AdFailure(
            code: 'load_cancelled',
            message: 'Native ad load cancelled',
          ),
        );
      }
      if (loadedAt != null) {
        _status = AdLoadStatus.ready;
        _expiry.markLoadedAt(loadedAt);
        return const AdResult.success(null);
      }
    }
    final result = await service.load(placement);
    if (_disposed) {
      return const AdResult.failure(
        AdFailure(code: 'load_cancelled', message: 'Native ad load cancelled'),
      );
    }
    _status = result.isSuccess ? AdLoadStatus.ready : AdLoadStatus.failed;
    if (result.isSuccess) _expiry.markLoaded();

    return result;
  }

  /// Bỏ ad quá hạn hoặc đã dùng (giải phóng ad của SDK) để lần tải sau lấy
  /// ad mới.
  void _discardExpired() {
    _status = AdLoadStatus.idle;
    _rendered = false;
    _impressed = false;
    _returned = false;
    _expiry.reset();
    unawaited(service.clear(placement));
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _loadFuture = null;
    _status = AdLoadStatus.idle;
    _rendered = false;
    _impressed = false;
    _returned = false;
    _expiry.reset();
  }
}
