package com.moneytracker.app

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Bundle
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    private val methodName = "com.moneytracker.app/sms"
    private val eventName = "com.moneytracker.app/sms_events"
    private var eventSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventName).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { eventSink = events }
            override fun onCancel(arguments: Any?) { eventSink = null }
        })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodName).setMethodCallHandler { call, result ->
            when (call.method) {
                "readLastThreeMonths" -> {
                    if (checkSelfPermission(Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) {
                        result.error("permission_denied", "READ_SMS permission is required", null)
                    } else {
                        try { result.success(readLastThreeMonths()) }
                        catch (e: Exception) { result.error("sms_read_failed", e.message, null) }
                    }
                }
                "takePendingSms" -> result.success(takePendingSms())
                else -> result.notImplemented()
            }
        }
    }

    private fun readLastThreeMonths(): List<Map<String, Any?>> {
        val now = java.util.Calendar.getInstance()
        now.add(java.util.Calendar.MONTH, -3)
        val cutoff = now.timeInMillis
        val items = mutableListOf<Map<String, Any?>>()
        val uri: Uri = Telephony.Sms.CONTENT_URI
        val projection = arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE, Telephony.Sms._ID)
        val cursor: Cursor? = contentResolver.query(uri, projection, "${Telephony.Sms.DATE} >= ?", arrayOf(cutoff.toString()), "${Telephony.Sms.DATE} ASC")
        cursor?.use {
            val addressIndex = it.getColumnIndex(Telephony.Sms.ADDRESS)
            val bodyIndex = it.getColumnIndex(Telephony.Sms.BODY)
            val dateIndex = it.getColumnIndex(Telephony.Sms.DATE)
            val idIndex = it.getColumnIndex(Telephony.Sms._ID)
            while (it.moveToNext()) {
                val body = it.getString(bodyIndex) ?: ""
                val dateMs = it.getLong(dateIndex)
                val sender = if (addressIndex >= 0) it.getString(addressIndex) ?: "SMS" else "SMS"
                val id = if (idIndex >= 0) it.getString(idIndex) ?: "$sender|$dateMs|$body".hashCode().toString() else "$sender|$dateMs|$body".hashCode().toString()
                items.add(mapOf("sender" to sender, "body" to body, "date" to java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", java.util.Locale.US).format(java.util.Date(dateMs)), "hash" to id))
            }
        }
        return items
    }

    private fun takePendingSms(): List<Map<String, Any?>> {
        val prefs = getSharedPreferences("money_tracker_sms", Context.MODE_PRIVATE)
        val raw = prefs.getString("pending", "[]") ?: "[]"
        val arr = JSONArray(raw)
        val out = mutableListOf<Map<String, Any?>>()
        for (i in 0 until arr.length()) {
            val obj = arr.getJSONObject(i)
            out.add(mapOf("sender" to obj.optString("sender"), "body" to obj.optString("body"), "date" to obj.optString("date"), "hash" to obj.optString("hash")))
        }
        prefs.edit().putString("pending", "[]").apply()
        return out
    }
}
