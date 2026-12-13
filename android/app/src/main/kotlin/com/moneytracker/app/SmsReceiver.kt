package com.moneytracker.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import org.json.JSONArray
import org.json.JSONObject

class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        val prefs = context.getSharedPreferences("money_tracker_sms", Context.MODE_PRIVATE)
        val array = try { JSONArray(prefs.getString("pending", "[]") ?: "[]") } catch (_: Exception) { JSONArray() }
        for (message in messages) {
            val sender = message.originatingAddress ?: "SMS"
            val body = message.messageBody ?: ""
            val date = java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", java.util.Locale.US).format(java.util.Date(message.timestampMillis))
            val hash = "$sender|${message.timestampMillis}|$body".hashCode().toString()
            array.put(JSONObject().put("sender", sender).put("body", body).put("date", date).put("hash", hash))
        }
        prefs.edit().putString("pending", array.toString()).apply()
    }
}
