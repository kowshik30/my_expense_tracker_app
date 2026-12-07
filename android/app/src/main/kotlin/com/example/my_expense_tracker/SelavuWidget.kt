package com.example.my_expense_tracker
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.os.Bundle
import android.view.View
import android.util.TypedValue
import java.time.LocalDate
import java.time.ZoneId

class SelavuWidget: AppWidgetProvider() {
    override fun onAppWidgetOptionsChanged(context:Context,manager:AppWidgetManager,id:Int,options:Bundle) { onUpdate(context,manager,intArrayOf(id)) }
    override fun onReceive(context:Context,intent:Intent) {
        super.onReceive(context,intent)
        if(intent.action in listOf("com.selavu.UPDATE_WIDGET",Intent.ACTION_DATE_CHANGED,Intent.ACTION_TIMEZONE_CHANGED,Intent.ACTION_BOOT_COMPLETED)) {
            val manager=AppWidgetManager.getInstance(context)
            onUpdate(context,manager,manager.getAppWidgetIds(android.content.ComponentName(context,SelavuWidget::class.java)))
        }
    }
    override fun onUpdate(context:Context,manager:AppWidgetManager,ids:IntArray) {
        val preferences=context.getSharedPreferences("selavu_widget",Context.MODE_PRIVATE)
        for(id in ids) {
            val views=RemoteViews(context.packageName,R.layout.selavu_widget)
            val fresh = preferences.getString("day", "") == LocalDate.now(ZoneId.of("Asia/Kolkata")).toString()
            val width = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 200)
            val height = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val large = width >= 260 && height >= 160
            val night = context.resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK == android.content.res.Configuration.UI_MODE_NIGHT_YES
            val ink = android.graphics.Color.parseColor(if(night) "#F4EEF9" else "#3C3448")
            views.setInt(R.id.widget_root,"setBackgroundColor",android.graphics.Color.parseColor(if(night) "#2C2635" else "#FDFCFF"))
            listOf(R.id.widget_title,R.id.widget_today,R.id.widget_remaining,R.id.widget_monthly,R.id.widget_month_remaining).forEach { views.setTextColor(it,ink) }
            views.setTextViewText(R.id.widget_today,if(fresh) preferences.getString("today","Open My Expense Tracker") else "Open app to refresh")
            views.setTextViewText(R.id.widget_remaining,if(fresh) preferences.getString("remaining","Financial details hidden") else "Updated values need refresh")
            views.setTextViewText(R.id.widget_monthly,if(fresh) preferences.getString("monthly","Financial details hidden") else "")
            views.setTextViewText(R.id.widget_month_remaining,if(fresh) preferences.getString("monthRemaining","Financial details hidden") else "")
            views.setViewVisibility(R.id.widget_remaining,if(width >= 180) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_monthly,if(large) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_month_remaining,if(large) View.VISIBLE else View.GONE)
            views.setTextViewTextSize(R.id.widget_today,TypedValue.COMPLEX_UNIT_SP,if(width < 180) 15f else 20f)
            views.setTextViewText(R.id.widget_add,if(width<180) "+ Add" else "+ Add Expense")
            val intent=Intent(context,MainActivity::class.java).putExtra("selavu.add",true)
            views.setOnClickPendingIntent(R.id.widget_add,PendingIntent.getActivity(context,12,intent,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            manager.updateAppWidget(id,views)
        }
    }
}
