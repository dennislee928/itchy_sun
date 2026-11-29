package dev.itchysun.native_bridge

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.BatteryManager
import android.os.Build
import android.speech.SpeechRecognizer
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/** Extra carried by tile/shortcut launch intents. */
const val EXTRA_TRIGGER = "dev.itchysun.trigger"

private val KNOWN_TRIGGERS = setOf("capture", "count", "night")

class NativeBridgePlugin :
    FlutterPlugin,
    ActivityAware,
    TriggerHostApi,
    DeviceHostApi,
    PluginRegistry.NewIntentListener {

    private var context: Context? = null
    private var flutterApi: TriggerFlutterApi? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pending: String? = null
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        TriggerHostApi.setUp(binding.binaryMessenger, this)
        DeviceHostApi.setUp(binding.binaryMessenger, this)
        flutterApi = TriggerFlutterApi(binding.binaryMessenger)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        TriggerHostApi.setUp(binding.binaryMessenger, null)
        DeviceHostApi.setUp(binding.binaryMessenger, null)
        flutterApi = null
        context = null
        scope.cancel()
    }

    // --- ActivityAware: read the launch intent and later onNewIntent calls ---
    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addOnNewIntentListener(this)
        pending = extractTrigger(binding.activity)
    }

    override fun onDetachedFromActivityForConfigChanges() = detach()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)
    override fun onDetachedFromActivity() = detach()

    private fun detach() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
    }

    override fun onNewIntent(intent: Intent): Boolean {
        val trigger = intent.getStringExtra(EXTRA_TRIGGER)?.takeIf { it in KNOWN_TRIGGERS }
            ?: return false
        intent.removeExtra(EXTRA_TRIGGER)
        val api = flutterApi
        if (api == null) {
            pending = trigger
        } else {
            scope.launch {
                try {
                    api.onTrigger(trigger)
                } catch (_: Throwable) {
                    pending = trigger // Dart side not listening yet.
                }
            }
        }
        return true
    }

    private fun extractTrigger(activity: Activity): String? {
        val intent = activity.intent ?: return null
        val t = intent.getStringExtra(EXTRA_TRIGGER)?.takeIf { it in KNOWN_TRIGGERS }
        intent.removeExtra(EXTRA_TRIGGER)
        return t
    }

    // --- TriggerHostApi ---
    override fun consumePendingTrigger(): String? = pending.also { pending = null }

    override fun capabilities(speechLocale: String): PlatformCaps {
        val ctx = context
        val onDevice = ctx != null &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            SpeechRecognizer.isOnDeviceRecognitionAvailable(ctx)
        return PlatformCaps(
            platform = "android",
            osVersion = "${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
            appIntents = false,
            quickSettingsTile = Build.VERSION.SDK_INT >= Build.VERSION_CODES.N,
            onDeviceSpeech = onDevice,
        )
    }

    // --- DeviceHostApi ---
    override fun battery(): BatteryInfo {
        val bm = context?.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
            ?: return BatteryInfo(level = -1, charging = false)
        val level = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        return BatteryInfo(level = if (level in 0..100) level.toLong() else -1, charging = bm.isCharging)
    }
}
