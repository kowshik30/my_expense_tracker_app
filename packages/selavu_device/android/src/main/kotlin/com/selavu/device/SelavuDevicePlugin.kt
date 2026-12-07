package com.selavu.device

import android.Manifest
import android.content.Intent
import android.content.IntentFilter
import android.content.BroadcastReceiver
import android.os.Build
import android.app.NotificationManager
import android.provider.Settings
import android.content.pm.PackageManager
import android.provider.Telephony
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.app.Activity
import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class SelavuDevicePlugin : FlutterPlugin, ActivityAware, PluginRegistry.RequestPermissionsResultListener, PluginRegistry.NewIntentListener {
    private lateinit var context: Context
    private var activity: Activity? = null
    private var binding: ActivityPluginBinding? = null
    private var channel: MethodChannel? = null
    private var updates: BroadcastReceiver? = null
    private fun smsSupported(): Boolean = context.packageManager.getApplicationInfo(context.packageName, PackageManager.GET_META_DATA).metaData?.getBoolean("selavu.sms", false) == true
    private fun smsGranted(): Boolean = context.checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED && context.checkSelfPermission(Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        configure(binding.binaryMessenger)
        updates = object : BroadcastReceiver() {
            override fun onReceive(c: Context, intent: Intent) {
                if (activity != null) channel?.invokeMethod("smsScanFinished", null)
            }
        }
        val filter=IntentFilter("com.selavu.SMS_SCAN_FINISHED")
        if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(updates, filter, Context.RECEIVER_NOT_EXPORTED)
        else context.registerReceiver(updates, filter)

    }
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) { updates?.let { context.unregisterReceiver(it) }; updates=null; channel?.setMethodCallHandler(null) }
    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        this.binding = binding; activity = binding.activity
        binding.addRequestPermissionsResultListener(this); binding.addOnNewIntentListener(this)
        sharedText = activity?.intent?.getStringExtra(Intent.EXTRA_TEXT)
    }
    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
    override fun onDetachedFromActivity() { binding?.removeRequestPermissionsResultListener(this); binding?.removeOnNewIntentListener(this); binding = null; activity = null }

    private var permissionResult: MethodChannel.Result? = null
    private var sharedText: String? = null
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey("selavu_records_v1", null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder("selavu_records_v1", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    private fun configure(messenger: io.flutter.plugin.common.BinaryMessenger) {
        MethodChannel(messenger, "selavu/device").also { channel=it }.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "encrypt" -> {
                        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                        cipher.init(Cipher.ENCRYPT_MODE, key())
                        result.success(Base64.encodeToString(cipher.iv + cipher.doFinal((call.arguments as String).toByteArray(Charsets.UTF_8)), Base64.NO_WRAP))
                    }
                    "decrypt" -> {
                        val bytes = Base64.decode(call.arguments as String, Base64.NO_WRAP)
                        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0,12)))
                        result.success(String(cipher.doFinal(bytes.copyOfRange(12,bytes.size)), Charsets.UTF_8))
                    }
                    "widgetAdd" -> { val add=activity?.intent?.getBooleanExtra("selavu.add",false) ?: false; activity?.intent?.removeExtra("selavu.add"); result.success(add) }
                    "sharedText" -> { result.success(sharedText); sharedText = null }
                    "openUrl" -> { context.startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(call.arguments as String)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); result.success(null) }
                    "updateWidget" -> {
                        val values = call.arguments as Map<*, *>
                        context.getSharedPreferences("selavu_widget", Context.MODE_PRIVATE).edit()
                            .putString("today",values["today"] as? String).putString("remaining",values["remaining"] as? String)
                            .putString("monthly",values["monthly"] as? String).putString("monthRemaining",values["monthRemaining"] as? String)
                            .putString("day",values["day"] as? String).putString("theme", values["theme"] as? String ?: "Light").apply()
                        context.sendBroadcast(Intent("com.selavu.UPDATE_WIDGET").setPackage(context.packageName))
                        result.success(null)
                    }
                    "showCategoryNotification" -> { CategoryNotification.show(context, call.arguments as Map<*, *>); result.success(null) }
                    "recognizeReceipt" -> {
                        val input = com.google.mlkit.vision.common.InputImage.fromFilePath(context, android.net.Uri.fromFile(java.io.File(call.arguments as String)))
                        val recognizer = com.google.mlkit.vision.text.TextRecognition.getClient(com.google.mlkit.vision.text.latin.TextRecognizerOptions.DEFAULT_OPTIONS)
                        recognizer.process(input).addOnSuccessListener { text -> result.success(ReceiptOcr.orderedText(text)); recognizer.close() }
                            .addOnFailureListener { error -> result.error("ocr_failed", "Could not read this receipt. Try a sharper image or enter the details manually.", null); recognizer.close() }
                    }
                    "smsSupported" -> result.success(smsSupported())
                    "permissionStatus" -> {
                        val manager=context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(mapOf("smsSupported" to smsSupported(), "smsGranted" to smsGranted(), "notificationsGranted" to manager.areNotificationsEnabled()))
                    }
                    "openAppSettings" -> { context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,android.net.Uri.parse("package:${context.packageName}")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));result.success(null) }
                    "setSmsEnabled" -> {
                        val enabled=call.arguments == true
                        if(enabled && (!smsSupported() || !smsGranted())) result.error("denied","SMS permission is required",null)
                        else { context.getSharedPreferences("selavu_detection",Context.MODE_PRIVATE).edit().putBoolean("enabled",enabled).apply();result.success(null) }
                    }
                    "smsScanFinished" -> { context.sendBroadcast(Intent("com.selavu.SMS_SCAN_FINISHED").setPackage(context.packageName));result.success(null) }
                    "requestSms" -> {
                        if(!smsSupported()) result.success(false)
                        else if(smsGranted()) result.success(true)
                        else if(activity==null) result.success(false)
                        else if(permissionResult!=null) result.error("busy","A permission request is already open",null)
                        else { permissionResult=result; activity?.requestPermissions(arrayOf(Manifest.permission.READ_SMS,Manifest.permission.RECEIVE_SMS),701) }
                    }
                    "readSms" -> {
                        if(context.checkSelfPermission(Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) result.error("denied","SMS permission denied",null)
                        else {
                            val options=call.arguments as? Map<*, *>
                            val days=((options?.get("days") ?: call.arguments) as? Number)?.toLong()?.coerceIn(1,90) ?: 7L
                            val cutoff=System.currentTimeMillis()-days*86400000L
                            val since=maxOf(cutoff,(options?.get("since") as? Number)?.toLong() ?: cutoff)
                            val records=mutableListOf<Map<String,Any>>()
                            context.contentResolver.query(Telephony.Sms.Inbox.CONTENT_URI,arrayOf("_id","address","body","date"),"date >= ?",arrayOf(since.toString()),"date DESC")?.use { cursor ->
                                while(cursor.moveToNext()) records.add(mapOf("id" to cursor.getString(0),"sender" to cursor.getString(1),"body" to cursor.getString(2),"date" to cursor.getLong(3)))
                            }
                            result.success(records)
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch(e: Exception) { result.error("device_error", "Device operation failed. Check permissions and retry.", null) }
        }
    }
    override fun onRequestPermissionsResult(requestCode:Int, permissions:Array<out String>, grantResults:IntArray): Boolean {
        if(requestCode==701) { permissionResult?.success(grantResults.isNotEmpty() && grantResults.all { it==PackageManager.PERMISSION_GRANTED }); permissionResult=null; return true }
        return false
    }
    override fun onNewIntent(intent:Intent): Boolean { activity?.intent=intent; sharedText=intent.getStringExtra(Intent.EXTRA_TEXT); return false }
}
