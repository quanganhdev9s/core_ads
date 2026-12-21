package com.quanganh.core_ads

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Flutter plugin entry point for the package's native view implementations. */
class CoreAdsPlugin : FlutterPlugin {
    private var collapsibleChannel: MethodChannel? = null
    private var nativeAdChannel: MethodChannel? = null
    private var installReferrerChannel: MethodChannel? = null
    private var networkChannel: EventChannel? = null
    private var networkStream: AdsNetworkStream? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // Trạng thái mạng hai mức (AdsNetwork bên Dart).
        val stream = AdsNetworkStream(binding.applicationContext)
        networkStream = stream
        networkChannel = EventChannel(binding.binaryMessenger, "core_ads/network").apply {
            setStreamHandler(stream)
        }
        val context = binding.applicationContext
        // Install Referrer cho AdAudience bên Dart.
        installReferrerChannel = MethodChannel(binding.binaryMessenger, "core_ads/install_referrer").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "read") InstallReferrerReader.read(context) { result.success(it) }
                else result.notImplemented()
            }
        }
        // Native đã tải: đọc headline (native_check), chuyển sang placement khác và vẽ lại bằng template của nó, chờ
        // view của nó vẽ khung đầu trên màn (Dart chỉ báo `shown` sau lúc này).
        nativeAdChannel = MethodChannel(binding.binaryMessenger, "core_ads/native_ad").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "headline" -> {
                        val key = call.argument<String>("placementKey")
                        if (key == null) result.error("invalid_arguments", "placementKey is required", null)
                        else result.success(NativeCollapsibleState.headline(key))
                    }
                    "drawn" -> {
                        val key = call.argument<String>("placementKey")
                        val view = key?.let { NativeCollapsibleState.view(it) }
                        if (key == null) result.error("invalid_arguments", "placementKey is required", null)
                        // Không phải view của factory package: không biết lúc vẽ, Dart giữ cách cũ.
                        else if (view == null) result.success(null)
                        else NativeAdDrawWatcher.await(view) { drawn -> result.success(drawn) }
                    }
                    "transfer" -> {
                        val from = call.argument<String>("fromKey")
                        val to = call.argument<String>("toKey")
                        val factoryId = call.argument<String>("factoryId")
                        if (from == null || to == null || factoryId == null) {
                            result.error("invalid_arguments", "fromKey, toKey and factoryId are required", null)
                        } else {
                            val style = NativeAdStyle.fromOptions(call.argument<Any>(NativeAdStyleKeys.factoryOption))
                            result.success(NativeCollapsibleState.transfer(from, to, factoryId, style))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
        collapsibleChannel = MethodChannel(binding.binaryMessenger, "core_ads/collapsible_native").apply {
            setMethodCallHandler { call, result ->
                val key = call.argument<String>("placementKey")
                if (key == null) {
                    result.error("invalid_arguments", "placementKey is required", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "setCollapsed" -> {
                        val collapsed = call.argument<Boolean>("collapsed")
                        if (collapsed == null) {
                            result.error("invalid_arguments", "collapsed is required", null)
                        } else {
                            NativeCollapsibleState.setCollapsed(
                                key, collapsed, call.argument<String>("collapsedFactoryId"),
                            )
                            result.success(null)
                        }
                    }
                    "reset" -> {
                        NativeCollapsibleState.reset(key)
                        result.success(null)
                    }
                    "clear" -> {
                        NativeCollapsibleState.clear(key)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        collapsibleChannel?.setMethodCallHandler(null)
        collapsibleChannel = null
        nativeAdChannel?.setMethodCallHandler(null)
        nativeAdChannel = null
        installReferrerChannel?.setMethodCallHandler(null)
        installReferrerChannel = null
        networkChannel?.setStreamHandler(null)
        networkChannel = null
        networkStream?.dispose()
        networkStream = null
        NativeCollapsibleState.clearAll()
    }
}
