import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';

import '../../ads/demo_ad_keys.dart';
import '../../ads/demo_ads_controller.dart';

/// Thử native Big ở chân màn, bên trên có nút: slot bọc trong `Flexible` nên
/// native co theo chỗ trống: media co tới 120, rồi cả mẫu thu nhỏ tới 70%,
/// rồi media co tiếp tới 40. Chỗ trống ít hơn cả mức đó thì đáy ad bị cắt.
/// Chọn chỗ trống ở thanh trên.
class NativeFitScreen extends StatefulWidget {
  const NativeFitScreen({required this.ads, super.key});

  final DemoAdsController ads;

  @override
  State<NativeFitScreen> createState() => _NativeFitScreenState();
}

class _NativeFitScreenState extends State<NativeFitScreen> {
  static const _buttonsHeight = 64.0;

  /// Chỗ trống dành cho ad; null là không bọc `Flexible` (chiều cao template).
  static const _choices = <double?>[null, 360, 280, 200, 160, 120];

  double? _free = 280;

  @override
  Widget build(BuildContext context) {
    // native_get_start dùng Big1.
    final floor = NativeAdType.big1.minHeight()!;
    final fitFloor = NativeAdType.big1.fitMinHeight()!;
    final slot = CoreAdSlot(
      controller: widget.ads.ads,
      placementKey: DemoAdKeys.nativeGetStart,
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Native fit'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final free in _choices)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 8),
                    child: ChoiceChip(
                      label: Text(
                        free == null ? 'Không giới hạn' : '${free.round()}',
                      ),
                      selected: _free == free,
                      onSelected: (_) => setState(() => _free = free),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final free = _free;
            final filler = free == null
                ? 160.0
                : (constraints.maxHeight - _buttonsHeight - free).clamp(
                    0.0,
                    double.infinity,
                  );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: filler,
                  child: ColoredBox(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          !widget.ads.ads
                                  .resolve(DemoAdKeys.nativeGetStart)
                                  .isEnabled
                              ? 'native_get_start tắt ở bộ BASIC: quay lại, '
                                    'bấm "Marketing user" (bộ FULL) rồi mở lại.'
                              : free == null
                              ? 'Slot không bọc Flexible: giữ chiều cao template.'
                              : 'Chỗ trống cho ad: ${free.round()} · '
                                    'Big1 giữ media 120 từ ${floor.round()}, '
                                    'thu nhỏ hết cỡ ở ${fitFloor.round()}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: _buttonsHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Đóng'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () =>
                                widget.ads.log('Native fit: tiếp tục'),
                            child: const Text('Tiếp tục'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (free == null) slot else Flexible(child: slot),
              ],
            );
          },
        ),
      ),
    );
  }
}
