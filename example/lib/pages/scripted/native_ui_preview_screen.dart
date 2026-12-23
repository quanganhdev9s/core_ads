import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../../ads/demo_ads_controller.dart';
import '../../ads/native_ui_preview_catalog.dart';

/// Mỗi layout có route riêng; native Full chiếm toàn bộ vùng Safe Area.
///
/// Thanh trên chọn chiều rộng ô (như khung giả lập 320–600 của
/// `NativePreviewActivity` base Android) để xem mẫu co giãn theo ô: ô hẹp thì
/// cả mẫu nhỏ đi, chiều cao ô Tiny / Small / Card nhân theo cùng tỉ lệ.
class NativeUiPreviewScreen extends StatefulWidget {
  const NativeUiPreviewScreen({
    required this.ads,
    required this.type,
    super.key,
  });

  final DemoAdsController ads;
  final NativeAdType type;

  @override
  State<NativeUiPreviewScreen> createState() => _NativeUiPreviewScreenState();
}

class _NativeUiPreviewScreenState extends State<NativeUiPreviewScreen> {
  bool _expanded = true;

  /// Chiều rộng ô; null là rộng hết màn (trừ lề 16).
  double? _slotWidth;

  static const _widths = <double?>[null, 320, 280, 240];

  @override
  Widget build(BuildContext context) {
    final step = NativeUiPreviewCatalog.stepFor(widget.type);
    final placement = step.placement;
    final isFull = widget.type.factoryId.startsWith('Full');
    if (isFull) {
      return Scaffold(
        body: AdsFullScreenNative(
          step: step,
          onClose: () => Navigator.of(context).pop(),
          onVisible: () => widget.ads.log('${placement.key}: visible'),
          onFailed: (failure) =>
              widget.ads.log('${placement.key}: ${failure.code}'),
        ),
      );
    }

    final screen = MediaQuery.sizeOf(context);
    final collapsedType = widget.type.collapsedType;
    final fullWidth = screen.width - 32;
    final slotWidth = widget.type == NativeAdType.card1
        ? _slotWidth ?? 280
        : _slotWidth ?? fullWidth;
    final height =
        NativeAdTemplate.forFactory(
          widget.type.factoryId,
        ).slotHeight(screen: screen, slotWidth: slotWidth) ??
        420;
    final native = AdsNative(
      // Đổi chiều rộng ô thì dựng lại view native theo ô mới.
      key: ValueKey(slotWidth),
      placement: placement,
      width: slotWidth,
      height: height,
      clearOnDispose: true,
      showRetryButton: true,
      onVisible: () => widget.ads.log('${placement.key}: visible'),
      onFailed: (failure) =>
          widget.ads.log('${placement.key}: ${failure.code}'),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.type.factoryId),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final width in _widths)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 8),
                    child: ChoiceChip(
                      label: Text(
                        width == null ? 'Rộng hết' : 'Ô ${width.round()}',
                      ),
                      selected: _slotWidth == width,
                      onSelected: (_) => setState(() => _slotWidth = width),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${placement.key} · ô ${slotWidth.round()} × '
                      '${height.round()}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 12),
                    if (collapsedType != null) ...[
                      // Align: Column stretch ép con rộng hết, ô chọn
                      // 320 / 280 / 240 không có tác dụng nếu không nới ra.
                      Align(
                        child: AdsCollapsibleNative(
                          key: ValueKey(slotWidth),
                          nativePlacement: placement,
                          width: slotWidth,
                          nativeHeight: height,
                          collapsedNativeHeight: collapsedType.resolveHeight(
                            screen.height,
                            screenWidth: screen.width,
                            slotWidth: slotWidth,
                          ),
                          expanded: _expanded,
                          showRetryButton: true,
                          onNativeLoaded: () =>
                              widget.ads.log('${placement.key}: loaded'),
                          onNativeFailed: (failure) => widget.ads.log(
                            '${placement.key}: ${failure.code}',
                          ),
                          onCollapsed: () => setState(() => _expanded = false),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (!_expanded)
                        OutlinedButton(
                          onPressed: () => setState(() => _expanded = true),
                          child: const Text('Mở rộng lại'),
                        ),
                    ] else
                      Align(child: native),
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
