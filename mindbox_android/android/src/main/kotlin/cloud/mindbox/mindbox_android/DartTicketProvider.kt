package cloud.mindbox.mindbox_android

import android.os.Handler
import android.os.Looper
import cloud.mindbox.mobile_sdk.Mindbox
import cloud.mindbox.mobile_sdk.authentication.TicketProvider
import cloud.mindbox.mobile_sdk.authentication.TicketRequest
import cloud.mindbox.mobile_sdk.logger.Level
import io.flutter.plugin.common.MethodChannel

internal class DartTicketProvider(channel: MethodChannel) : TicketProvider {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = channel

    override fun requestTicket(request: TicketRequest) {
        mainHandler.post { ask(request) }
    }

    fun detach() {
        channel = null
    }

    private fun ask(request: TicketRequest) {
        val channel = channel
        if (channel == null) {
            Mindbox.writeLog("[Flutter] Ticket requested: Flutter engine is detached. Return no ticket", Level.WARN)
            request.resolve(null)
            return
        }
        channel.invokeMethod("getTicket", null, object : MethodChannel.Result {
            override fun success(result: Any?) = request.resolve(result as? String)

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                Mindbox.writeLog("[Flutter] Ticket requested: Dart failed with $errorCode. Pass the error to the SDK", Level.WARN)
                request.reject(Exception(errorMessage ?: errorCode))
            }

            override fun notImplemented() {
                Mindbox.writeLog("[Flutter] Ticket requested: Dart has no getTicket handler. Return no ticket", Level.WARN)
                request.resolve(null)
            }
        })
    }
}
