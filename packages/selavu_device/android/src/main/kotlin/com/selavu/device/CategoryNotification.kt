package com.selavu.device

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.content.ComponentName
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.RemoteViews

/** Six inline controls: category selection confirms the payment without an activity. */
object CategoryNotification {
    fun show(context: Context, values: Map<*, *>) {
        val id = (values["id"] as Number).toInt()
        val payload = values["payload"] as String
        val title = values["title"] as String
        val body = values["body"] as String
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = "expense_transactions_v2"
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channel, "Detected transactions", NotificationManager.IMPORTANCE_HIGH))
        }
        val views = RemoteViews(context.packageName, R.layout.notification_categories)
        val summary = values["summary"] as? String ?: body.substringBefore(". Choose")
        views.setTextViewText(R.id.category_amount, summary)
        views.setTextViewText(R.id.category_message, body)
        val night = context.resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK == android.content.res.Configuration.UI_MODE_NIGHT_YES
        val textColor = context.getColor(if (night) R.color.emerald_dark_primary else R.color.emerald_light_primary)
        views.setTextColor(R.id.category_amount, textColor)
        views.setTextColor(R.id.category_hint, textColor)
        views.setTextColor(R.id.category_message, textColor)
        val configured = (values["choices"] as? List<*>)?.mapNotNull { it as? Map<*, *> }?.take(5)
        val choices = if (configured?.size == 5) configured.map { "category:${it["id"]}" } + "Reject" else listOf("Food", "Snack", "Groceries", "Investment", "Others", "Reject")
        val controls = listOf(R.id.category_food, R.id.category_snack, R.id.category_groceries, R.id.category_investment, R.id.category_others, R.id.category_reject)
        val review = context.packageManager.getLaunchIntentForPackage(context.packageName)?.apply { data = Uri.parse("selavu:///approvals") }
        val pendingReview = review?.let { PendingIntent.getActivity(context, id, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE) }
        if (values["requiresUnlock"] == true) views.setTextViewText(R.id.category_hint, "Unlock the app to review this payment")
        choices.forEachIndexed { index, choice ->
            if (index < 5 && configured?.size == 5) views.setTextViewText(controls[index], configured[index]["label"].toString())
            if (values["requiresUnlock"] == true && pendingReview != null) {
                views.setOnClickPendingIntent(controls[index], pendingReview)
                return@forEachIndexed
            }
            val intent = Intent("com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver.ACTION_TAPPED")
                .setComponent(ComponentName(context.packageName, "com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver"))
                .setData(Uri.parse("selavu://notification/$id/$choice"))
                .putExtra("notificationId", id)
                .putExtra("payload", payload)
                .putExtra("actionId", if (choice == "Reject") "reject" else "add_category")
                .putExtra("cancelNotification", false)
            if (choice != "Reject") {
                val input = RemoteInput.Builder("FlutterLocalNotificationsPluginInputResult").build()
                RemoteInput.addResultsToIntent(arrayOf(input), intent, Bundle().apply { putCharSequence(input.resultKey, choice) })
            }
            val pending = PendingIntent.getBroadcast(context, id * 10 + index, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            views.setOnClickPendingIntent(controls[index], pending)
        }
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel) else Notification.Builder(context)
        if (pendingReview != null) {
            builder.setContentIntent(pendingReview)
            builder.addAction(Notification.Action.Builder(null, "Edit / More Categories", pendingReview).build())
        }
        builder.setSmallIcon(context.resources.getIdentifier("ic_stat_selavu", "drawable", context.packageName))
            .setContentTitle(title).setContentText(summary)
            .setPriority(Notification.PRIORITY_HIGH)
            .setVisibility(if (values["hidden"] == true) Notification.VISIBILITY_PRIVATE else Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(false)
        if (Build.VERSION.SDK_INT >= 24) {
            builder.setCustomBigContentView(views).setStyle(Notification.DecoratedCustomViewStyle())
        } else {
            builder.setContent(views)
        }
        manager.notify(id, builder.build())
    }
}
