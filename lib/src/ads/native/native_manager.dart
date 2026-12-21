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
  /// `native_check`). Trả giờ tải gốc của ad nhận được, null = không có ad để
  /// lấy, tải như thường.
  final Future<DateTime?> Function()? takeReusable;

  final AdExpiry _expiry;

  AdLoadStatus _status = AdLoadStatus.idle;
  Future<AdResult<void>>? _loadFuture;
  bool _disposed = false;

  /// Ad đang giữ đã được đưa cho widget hiển thị.
  bool _rendered = false;

  /// Ad quá hạn dùng được báo là `idle` để widget / luồng tải lại ad mới.
  @override
  AdLoadStatus get status => isExpired ? AdLoadStatus.idle : _status;

  @override
  bool get canShow => false;

  /// Whether a native ad is available for rendering.
  bool get hasCachedNativeAd => _status == AdLoadStatus.ready && !isExpired;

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
    _expiry.reset();
  }

  /// Ghi nhận ad đang giữ được đưa cho widget hiển thị; từ đây ad không còn
  /// tính hạn dùng.
  void markRendered() {
    if (_status == AdLoadStatus.ready) _rendered = true;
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

    if (_status == AdLoadStatus.ready) {
      if (!isExpired) return const AdResult.success(null);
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

  /// Bỏ ad quá hạn (giải phóng ad của SDK) để lần tải sau lấy ad mới.
  void _discardExpired() {
    _status = AdLoadStatus.idle;
    _expiry.reset();
    unawaited(service.clear(placement));
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _loadFuture = null;
    _status = AdLoadStatus.idle;
    _rendered = false;
    _expiry.reset();
  }
}
