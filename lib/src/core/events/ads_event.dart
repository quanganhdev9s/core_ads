import '../config/ad_placement.dart';
import '../enums/ad_network.dart';
import '../enums/ad_type.dart';

/// Base event emitted by the ads package.
class AdsEvent {
  /// Creates an ads event.
  const AdsEvent({
    required this.placement,
    required this.network,
    this.isRefresh = false,
  });

  /// Placement associated with the event.
  final AdPlacement placement;

  /// Ad network that emitted the event.
  final AdNetwork network;

  /// Event đến từ lượt SDK tự refresh banner đang hiện (refresh bật trên
  /// AdMob console), không phải lượt tải app gọi: `onLoaded` là refresh thành
  /// công, `onFailed` là refresh lỗi. Refresh lỗi thì banner cũ vẫn hiện và SDK
  /// tự thử lại ở chu kỳ sau, nên đừng coi là ô mất ad.
  final bool isRefresh;

  /// Ad format associated with the placement.
  AdType get type => placement.type;
}
