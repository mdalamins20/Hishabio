package com.hishabio.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.telephony.SmsMessage
import android.util.Log

class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == "android.provider.Telephony.SMS_RECEIVED") {
            val bundle = intent.extras
            if (bundle != null) {
                val pdus = bundle.get("pdus") as Array<*>?
                if (pdus != null) {
                    for (pdu in pdus) {
                        val message = SmsMessage.createFromPdu(pdu as ByteArray)
                        val body = message.displayMessageBody
                        
                        // Check if it looks like a transaction (bKash, Nagad, Bank etc.)
                        if (isTransactionSms(body)) {
                            // Store in SharedPreferences for deferred processing
                            saveSmsToCache(context, body)
                            
                            // Try to notify the active instance if running
                            MainActivity.smsStreamHandler?.sendSms(body)
                        }
                    }
                }
            }
        }
    }

    private fun isTransactionSms(body: String): Boolean {
        val keywords = listOf("bKash", "Nagad", "CashIn", "CashOut", "Payment", "TrxID", "Successful", "Received", "Sent", "Tk")
        return keywords.any { body.contains(it, ignoreCase = true) }
    }

    private fun saveSmsToCache(context: Context, body: String) {
        val prefs = context.getSharedPreferences("sms_cache", Context.MODE_PRIVATE)
        val existing = prefs.getStringSet("pending_sms", mutableSetOf()) ?: mutableSetOf()
        val updated = existing.toMutableSet()
        updated.add(body)
        prefs.edit().putStringSet("pending_sms", updated).apply()
        Log.d("SmsReceiver", "SMS cached for deferred processing")
    }
}
