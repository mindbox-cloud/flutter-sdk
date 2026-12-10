package cloud.mindbox.mindbox_android

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.annotation.NonNull
import cloud.mindbox.mobile_sdk.Mindbox
import cloud.mindbox.mobile_sdk.MindboxConfiguration
import cloud.mindbox.mobile_sdk.authentication.TicketProvider
import cloud.mindbox.mobile_sdk.inapp.presentation.InAppCallback
import cloud.mindbox.mobile_sdk.inapp.presentation.callbacks.*
import cloud.mindbox.mobile_sdk.logger.Level
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import io.flutter.plugin.common.PluginRegistry.NewIntentListener
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/** MindboxAndroidPlugin */
class MindboxAndroidPlugin : FlutterPlugin, MethodCallHandler, ActivityAware, NewIntentListener {
    private lateinit var context: Activity
    private var binding: ActivityPluginBinding? = null
    private val deviceUuidSubscriptions = mutableListOf<String>()
    private val tokenSubscriptions = mutableListOf<String>()
    private lateinit var channel: MethodChannel
    private lateinit var embeddedBlocks: EmbeddedBlockPluginChannel
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    private var attachedToEngine = false

    inner class InAppCallbackImpl : InAppCallback {
        override fun onInAppClick(id: String, redirectUrl: String, payload: String) {
            Handler(Looper.getMainLooper()).post {
                channel.invokeMethod("onInAppClick", listOf(id, redirectUrl, payload))
            }
        }

        override fun onInAppDismissed(id: String) {
            Handler(Looper.getMainLooper()).post {
                channel.invokeMethod("onInAppDismissed", id)
            }
        }
    }

    companion object {
        @Deprecated(
            "Push clicks are processed inside the library now. This method will be removed in future release." +
                    " Please abort changes you make following points 3.3 and 5 of Mindbox API intructions",
            level = DeprecationLevel.WARNING
        )
        fun pushClicked(link: String, payload: String) {
        }
    }

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "mindbox.cloud/flutter-sdk")
        channel.setMethodCallHandler(this)
        attachedToEngine = true
        flutterPluginBinding.platformViewRegistry.registerViewFactory(
            EMBEDDED_BLOCK_VIEW_TYPE,
            EmbeddedBlockPlatformViewFactory(flutterPluginBinding.binaryMessenger),
        )
        embeddedBlocks = EmbeddedBlockPluginChannel(
            flutterPluginBinding.applicationContext,
            flutterPluginBinding.binaryMessenger,
        )
        embeddedBlocks.attach()
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "getSdkVersion" -> {
                result.success(Mindbox.getSdkVersion())
            }
            "init" -> {
                if (call.arguments is HashMap<*, *>) {
                    val args = call.arguments as HashMap<*, *>
                    val domain: String = args["domain"] as String
                    val endpointId: String = args["endpointAndroid"] as String
                    val previousDeviceUuid: String = args["previousDeviceUUID"] as String
                    val previousInstallId: String = args["previousInstallationId"] as String
                    val subscribeIfCreated: Boolean = args["subscribeCustomerIfCreated"] as Boolean
                    val shouldCreateCustomer: Boolean = args["shouldCreateCustomer"] as Boolean
                    val operationsDomainArg: String = args["operationsDomain"] as? String ?: ""
                    val config = MindboxConfiguration.Builder(context.applicationContext, domain, endpointId)
                        .setPreviousDeviceUuid(previousDeviceUuid)
                        .setPreviousInstallationId(previousInstallId)
                        .subscribeCustomerIfCreated(subscribeIfCreated)
                        .shouldCreateCustomer(shouldCreateCustomer)
                        .operationsDomain(operationsDomainArg)
                        .apply {
                            (args["shouldIncludeVersionCode"] as? Boolean)
                                ?.let { shouldIncludeVersionCode(it) }
                            (args["disableTrackingIds"] as? Boolean)
                                ?.let { disableTrackingIds(it) }
                            if (args["hasTicketProvider"] == true) {
                                ticketProvider(dartTicketProvider())
                            }
                        }
                        .build()
                    Mindbox.init(activity = context, config, listOf())
                    result.success("initialized")
                } else {
                    result.error("-1", "Initialization error", "Wrong argument type")
                }
            }
            "getDeviceUUID" -> {
                val subscriptionRef = AtomicReference<String?>(null)
                val isResultSent = AtomicBoolean(false)

                val subscriptionId = Mindbox.subscribeDeviceUuid { uuid ->
                    if (isResultSent.compareAndSet(false, true)) {
                        result.success(uuid)

                        val id = subscriptionRef.get()
                        if (id != null) {
                            Mindbox.disposeDeviceUuidSubscription(id)
                            deviceUuidSubscriptions.remove(id)
                        }
                    }
                }
                
                subscriptionRef.set(subscriptionId)
                deviceUuidSubscriptions.add(subscriptionId)

                // If callback was synchronous, unsubscribe immediately
                if (isResultSent.get()) {
                    Mindbox.disposeDeviceUuidSubscription(subscriptionId)
                    deviceUuidSubscriptions.remove(subscriptionId)
                }
            }
            "getToken" -> {
                val subscriptionRef = AtomicReference<String?>(null)
                val isResultSent = AtomicBoolean(false)

                val subscriptionId = Mindbox.subscribePushToken { token ->
                    if (isResultSent.compareAndSet(false, true)) {
                        result.success(token)
                        
                        val id = subscriptionRef.get()
                        if (id != null) {
                            Mindbox.disposePushTokenSubscription(id)
                            tokenSubscriptions.remove(id)
                        }
                    }
                }
                
                subscriptionRef.set(subscriptionId)
                tokenSubscriptions.add(subscriptionId)

                if (isResultSent.get()) {
                    Mindbox.disposePushTokenSubscription(subscriptionId)
                    tokenSubscriptions.remove(subscriptionId)
                }
            }
            "getTokens" -> {
                val subscriptionRef = AtomicReference<String?>(null)
                val isResultSent = AtomicBoolean(false)

                val subscriptionId = Mindbox.subscribePushTokens { token ->
                    if (isResultSent.compareAndSet(false, true)) {
                        result.success(token)
                        
                        val id = subscriptionRef.get()
                        if (id != null) {
                            Mindbox.disposePushTokenSubscription(id)
                            tokenSubscriptions.remove(id)
                        }
                    }
                }
                
                subscriptionRef.set(subscriptionId)
                tokenSubscriptions.add(subscriptionId)

                if (isResultSent.get()) {
                    Mindbox.disposePushTokenSubscription(subscriptionId)
                    tokenSubscriptions.remove(subscriptionId)
                }
            }
            "executeAsyncOperation" -> {
                if (call.arguments is List<*>) {
                    val args = call.arguments as List<*>
                    Mindbox.executeAsyncOperation(context.applicationContext, args[0] as String, args[1] as String)
                    result.success("executed")
                }
            }
            "executeSyncOperation" -> {
                if (call.arguments is List<*>) {
                    val args = call.arguments as List<*>
                    Mindbox.executeSyncOperation(
                        context.applicationContext,
                        args[0] as String,
                        args[1] as String,
                        { response ->
                            result.success(response)
                        },
                        { error ->
                            result.error(
                                error.statusCode.toString(),
                                error.toJson(),
                                null
                            )
                        })
                }
            }
            "setLogLevel" -> {
                if (call.arguments is Int) {
                    val logIndex: Int = call.arguments as Int
                    val logLevel : Level = Level.values()[logIndex]
                    Mindbox.setLogLevel(logLevel)
                    result.success(0)
                } else {
                     result.error("-1", "Initialization error", "Wrong argument type")
                }
            }
            "registerInAppCallbacks" -> {
                if (call.arguments is List<*>) {
                    val args = call.arguments as List<*>
                    val callbacks = args.filterIsInstance<String>()
                        .mapNotNull { type ->
                            when (type) {
                                "UrlInAppCallback" -> UrlInAppCallback()
                                "EmptyInAppCallback" -> EmptyInAppCallback()
                                "CopyPayloadInAppCallback" -> CopyPayloadInAppCallback()
                                "CustomInAppCallback" -> InAppCallbackImpl()
                                else -> null
                            }
                        }
                    if (callbacks.isNotEmpty()) {
                        Mindbox.registerInAppCallback(ComposableInAppCallback(callbacks))
                    }
                }
            }

            "refreshNotificationPermissionStatus" -> {
                Mindbox.updateNotificationPermissionStatus(context = context)
            }

            "writeNativeLog" -> {
                if (call.arguments is List<*>) {
                    val args = call.arguments as List<*>
                    if (args.size < 2) {
                        result.error("-1", "error", "Wrong argument count")
                    }
                    try {
                        val message: String? = args[0] as String
                        val logIndex: Int = args[1] as Int
                        val logLevel: Level = Level.values()[logIndex]
                        Mindbox.writeLog(message!!, logLevel)
                        result.success(0)
                    }
                    catch (e: Exception)
                    {
                        result.error("-1", "error", "Exception occurred: ${e.message}")
                    }
                }
            }
            else -> {
                result.notImplemented()
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        attachedToEngine = false
        channel.setMethodCallHandler(null)
        embeddedBlocks.detach()
    }

    private fun dartTicketProvider(): TicketProvider {
        val ticketChannel = channel
        return TicketProvider { request ->
            if (!attachedToEngine) {
                Mindbox.writeLog("[Flutter] Ticket requested: Flutter engine is detached. Return no ticket", Level.WARN)
                request.resolve(null)
                return@TicketProvider
            }
            mainHandler.post {
                ticketChannel.invokeMethod("getTicket", null, object : Result {
                    override fun success(result: Any?) = request.resolve(result as? String)

                    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                        Mindbox.writeLog("[Flutter] Ticket requested: Dart failed with $errorCode. Return no ticket", Level.WARN)
                        request.resolve(null)
                    }

                    override fun notImplemented() {
                        Mindbox.writeLog("[Flutter] Ticket requested: Dart has no getTicket handler. Return no ticket", Level.WARN)
                        request.resolve(null)
                    }
                })
            }
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        context = binding.activity
        this.binding = binding
        binding.addOnNewIntentListener(this)
        handleIntent(binding.activity.intent)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        binding?.removeOnNewIntentListener(this)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        this.binding = binding
        binding.addOnNewIntentListener(this)
    }

    override fun onDetachedFromActivity() {
        binding?.removeOnNewIntentListener(this)
    }

    private fun handleIntent(intent: Intent) {
        intent.let {
            val uniqueKey = intent.getStringExtra(PUSH_UNIQUE_KEY_EXTRA)
            if (uniqueKey != null) {
                Mindbox.onPushClicked(context.applicationContext, it)
                Mindbox.onNewIntent(intent)
                val link = Mindbox.getUrlFromPushIntent(intent) ?: ""
                val payload = Mindbox.getPayloadFromPushIntent(intent) ?: ""
                Handler(Looper.getMainLooper()).post {
                    channel.invokeMethod("pushClicked", listOf(link, payload))
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent): Boolean {
        if (intent.getStringExtra(PUSH_UNIQUE_KEY_EXTRA) == null) {
            Mindbox.onNewIntent(intent)
        } else {
            handleIntent(intent)
        }
        return false
    }
}

private const val PUSH_UNIQUE_KEY_EXTRA = "uniq_push_key"
