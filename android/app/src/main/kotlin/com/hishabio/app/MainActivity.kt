package com.hishabio.app

import android.content.Context
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    companion object {
        var smsStreamHandler: SmsStreamHandler? = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        smsStreamHandler = SmsStreamHandler(context)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.alamin.hishabio/sms")
            .setStreamHandler(smsStreamHandler)
    }
}

class SmsStreamHandler(private val context: Context) : EventChannel.StreamHandler {
    private var eventSink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        eventSink = sink
        // On connection, check if we have any cached SMS from background
        processCachedSms()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun sendSms(body: String) {
        eventSink?.success(body)
    }

    private fun processCachedSms() {
        val prefs = context.getSharedPreferences("sms_cache", Context.MODE_PRIVATE)
        val pending = prefs.getStringSet("pending_sms", null)
        
        if (pending != null && pending.isNotEmpty()) {
            for (sms in pending) {
                eventSink?.success(sms)
            }
            // Clear cache after processing
            prefs.edit().remove("pending_sms").apply()
        }
    }
}
