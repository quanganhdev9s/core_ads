import 'package:core_ads/core_ads.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

/// Giả lập mạng (chỉ bản debug), như `debug.ads.ad_sim` của base Android:
/// thử luồng mất mạng / Wi-Fi không ra internet mà không phải tắt mạng thật.
class NetworkSimulationChips extends StatefulWidget {
  const NetworkSimulationChips({super.key});

  @override
  State<NetworkSimulationChips> createState() => _NetworkSimulationChipsState();
}

class _NetworkSimulationChipsState extends State<NetworkSimulationChips> {
  static const _labels = {
    AdsNetworkSimulation.off: 'Real network',
    AdsNetworkSimulation.offline: 'Offline',
    AdsNetworkSimulation.noInternet: 'Wi-Fi, no internet',
  };

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();
    final current = CoreAds.debugNetworkSimulation;
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('Network:'),
        for (final entry in _labels.entries)
          ChoiceChip(
            label: Text(entry.value),
            selected: current == entry.key,
            onSelected: (_) =>
                setState(() => CoreAds.debugNetworkSimulation = entry.key),
          ),
      ],
    );
  }
}
