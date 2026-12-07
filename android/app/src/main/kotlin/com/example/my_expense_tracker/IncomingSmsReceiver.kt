package com.example.my_expense_tracker

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Telephony
import androidx.work.Data
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import dev.fluttercommunity.workmanager.BackgroundWorker
import java.util.concurrent.TimeUnit

/** Schedules local parsing; SMS bodies are never persisted in work requests. */
class IncomingSmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val enabled = context.getSharedPreferences("selavu_detection", Context.MODE_PRIVATE).getBoolean("enabled", false)
        if (!enabled || context.checkSelfPermission(Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) return
        val request = OneTimeWorkRequestBuilder<BackgroundWorker>()
            .setInputData(Data.Builder().putString(BackgroundWorker.DART_TASK_KEY, "selavu.sms").build())
            // Let the default messaging app commit the incoming message to the SMS provider.
            .setInitialDelay(3, TimeUnit.SECONDS)
            .addTag("selavu.sms")
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork("selavu.sms.received", ExistingWorkPolicy.APPEND_OR_REPLACE, request)
    }
}
