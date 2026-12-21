import Flutter

public final class CoreAdsPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    // Native đã tải: đọc headline (native_check), chuyển sang placement khác và
    // vẽ lại bằng template của nó, chờ view của nó lên màn (Dart chỉ báo `shown`
    // sau lúc này). iOS không có Install Referrer: Dart tự bỏ qua.
    let nativeAdChannel = FlutterMethodChannel(
      name: "core_ads/native_ad", binaryMessenger: registrar.messenger()
    )
    nativeAdChannel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "headline":
        guard let key = args?["placementKey"] as? String else {
          result(FlutterError(
            code: "invalid_arguments", message: "placementKey is required", details: nil
          ))
          return
        }
        result(NativeCollapsibleState.shared.headline(key))
      case "drawn":
        guard let key = args?["placementKey"] as? String else {
          result(FlutterError(
            code: "invalid_arguments", message: "placementKey is required", details: nil
          ))
          return
        }
        // Không phải view của factory package: không biết lúc vẽ, Dart giữ cách cũ.
        guard let view = NativeCollapsibleState.shared.view(key) else {
          result(nil)
          return
        }
        NativeAdDrawWatcher.await(view) { drawn in result(drawn) }
      case "transfer":
        guard let from = args?["fromKey"] as? String, let to = args?["toKey"] as? String,
          let factoryId = args?["factoryId"] as? String
        else {
          result(FlutterError(
            code: "invalid_arguments", message: "fromKey, toKey and factoryId are required",
            details: nil
          ))
          return
        }
        let style = NativeAdStyle(options: args?[NativeAdStyleKeys.factoryOption])
        result(NativeCollapsibleState.shared.transfer(
          from: from, to: to, factoryId: factoryId, style: style
        ))
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let collapsibleChannel = FlutterMethodChannel(
      name: "core_ads/collapsible_native", binaryMessenger: registrar.messenger()
    )
    collapsibleChannel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      guard let key = args?["placementKey"] as? String else {
        result(FlutterError(
          code: "invalid_arguments", message: "placementKey is required", details: nil
        ))
        return
      }
      switch call.method {
      case "setCollapsed":
        guard let collapsed = args?["collapsed"] as? Bool else {
          result(FlutterError(
            code: "invalid_arguments", message: "collapsed is required", details: nil
          ))
          return
        }
        NativeCollapsibleState.shared.setCollapsed(
          key,
          collapsed: collapsed,
          collapsedFactoryId: args?["collapsedFactoryId"] as? String
        )
        result(nil)
      case "reset":
        NativeCollapsibleState.shared.reset(key)
        result(nil)
      case "clear":
        NativeCollapsibleState.shared.clear(key)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
