package com.example.my_expense_tracker
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class SelavuWidget: AppWidgetProvider() {
    override fun onReceive(context:Context,intent:Intent) {
        super.onReceive(context,intent)
        if(intent.action=="com.selavu.UPDATE_WIDGET") {
            val manager=AppWidgetManager.getInstance(context)
            onUpdate(context,manager,manager.getAppWidgetIds(android.content.ComponentName(context,SelavuWidget::class.java)))
        }
    }
    override fun onUpdate(context:Context,manager:AppWidgetManager,ids:IntArray) {
        val preferences=context.getSharedPreferences("selavu_widget",Context.MODE_PRIVATE)
        for(id in ids) {
            val views=RemoteViews(context.packageName,R.layout.selavu_widget)
            views.setTextViewText(R.id.widget_today,preferences.getString("today","Open My Expense Tracker"))
            views.setTextViewText(R.id.widget_remaining,preferences.getString("remaining","Financial details hidden"))
            val intent=Intent(context,MainActivity::class.java).putExtra("selavu.add",true)
            views.setOnClickPendingIntent(R.id.widget_add,PendingIntent.getActivity(context,12,intent,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            manager.updateAppWidget(id,views)
        }
    }
}
