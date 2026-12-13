package org.masar.focus;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.widget.RemoteViews;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.List;
import java.util.Locale;

/** A glanceable, local-only view of today's Flow plan. A task starts only after a tap. */
public final class FlowWidgetProvider extends AppWidgetProvider {
    public static final String ACTION_WIDGET_START = "org.masar.focus.WIDGET_START";
    public static final String ACTION_WIDGET_OPEN = "org.masar.focus.WIDGET_OPEN";
    public static final String EXTRA_TASK = "org.masar.focus.widget.TASK";
    public static final String EXTRA_START_MINUTE = "org.masar.focus.widget.START_MINUTE";
    public static final String EXTRA_END_MINUTE = "org.masar.focus.widget.END_MINUTE";

    @Override public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        for (int id : ids) updateWidget(context, manager, id);
    }

    @Override public void onReceive(Context context, Intent intent) {
        super.onReceive(context, intent);
        if (intent == null) return;
        String action = intent.getAction();
        if (Intent.ACTION_TIME_CHANGED.equals(action)
                || Intent.ACTION_TIMEZONE_CHANGED.equals(action)
                || Intent.ACTION_DATE_CHANGED.equals(action)) {
            updateAll(context);
        }
    }

    public static void updateAll(Context context) {
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        int[] ids = manager.getAppWidgetIds(new ComponentName(context, FlowWidgetProvider.class));
        for (int id : ids) updateWidget(context, manager, id);
    }

    private static void updateWidget(Context context, AppWidgetManager manager, int appWidgetId) {
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.flow_widget);
        SharedPreferences prefs = State.prefs(context);
        int sessionState = State.status(context);
        boolean startCurrentTask = false;
        TaskEntry selected = null;

        if (sessionState == State.RUNNING || sessionState == State.PAUSED || sessionState == State.DONE) {
            long total = prefs.getLong("total", 0L);
            long left = State.left(context);
            String task = prefs.getString("task", "جلسة التركيز");
            views.setTextViewText(R.id.widget_task, task == null || task.trim().isEmpty() ? "جلسة التركيز" : task);
            if (sessionState == State.RUNNING) {
                views.setTextViewText(R.id.widget_status, "جلسة جارية · المتبقي " + formatDuration(left));
            } else if (sessionState == State.PAUSED) {
                views.setTextViewText(R.id.widget_status, "جلسة متوقفة مؤقتًا · " + formatDuration(left));
            } else {
                views.setTextViewText(R.id.widget_status, "اكتملت الجلسة");
            }
            views.setTextViewText(R.id.widget_steps, "افتح التطبيق للتحكم بالجلسة");
            views.setProgressBar(R.id.widget_progress, 100, Math.round(TimerMath.progress(total, left) * 100f), false);
            views.setTextViewText(R.id.widget_action, "افتح التطبيق");
        } else {
            List<TaskEntry> tasks = readTasks(prefs.getString("flowTasks", "[]"));
            Calendar now = Calendar.getInstance();
            int minute = now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE);
            TaskEntry next = null;
            for (TaskEntry task : tasks) {
                if (minute >= task.startMinute && minute < task.endMinute) {
                    selected = task;
                    startCurrentTask = true;
                    break;
                }
                if (task.startMinute > minute && (next == null || task.startMinute < next.startMinute)) next = task;
            }
            if (selected == null) selected = next;
            if (selected == null) {
                views.setTextViewText(R.id.widget_task, tasks.isEmpty() ? "أضف مهامك في فلو" : "اكتمل جدول اليوم");
                views.setTextViewText(R.id.widget_status, "خطة فلو اليومية");
                views.setTextViewText(R.id.widget_steps, "احفظ خطتك لتظهر هنا");
                views.setProgressBar(R.id.widget_progress, 100, 0, false);
                views.setTextViewText(R.id.widget_action, "افتح مسار");
            } else {
                boolean current = startCurrentTask;
                views.setTextViewText(R.id.widget_task, selected.title);
                views.setTextViewText(R.id.widget_status,
                        (current ? "مهمتك الآن · " : "المهمة التالية · ")
                                + formatMinute(selected.startMinute) + "–" + formatMinute(selected.endMinute));
                if (selected.subtaskCount > 0) {
                    views.setTextViewText(R.id.widget_steps,
                            "الخطوات المكتملة " + selected.completedSubtasks + "/" + selected.subtaskCount);
                } else {
                    views.setTextViewText(R.id.widget_steps, current ? "تقدم وقت المهمة" : "بانتظار موعد المهمة");
                }
                int progress = 0;
                if (current) {
                    double elapsed = minute - selected.startMinute + now.get(Calendar.SECOND) / 60.0;
                    progress = (int) Math.round(100.0 * elapsed / (selected.endMinute - selected.startMinute));
                    progress = Math.max(0, Math.min(100, progress));
                }
                views.setProgressBar(R.id.widget_progress, 100, progress, false);
                views.setTextViewText(R.id.widget_action, current ? "ابدأ جلسة المهمة" : "افتح مسار");
            }
        }

        Intent open = new Intent(context, MainActivity.class);
        open.setAction(startCurrentTask ? ACTION_WIDGET_START : ACTION_WIDGET_OPEN);
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        if (startCurrentTask && selected != null) {
            open.putExtra(EXTRA_TASK, selected.title);
            open.putExtra(EXTRA_START_MINUTE, selected.startMinute);
            open.putExtra(EXTRA_END_MINUTE, selected.endMinute);
        }
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= 23) flags |= PendingIntent.FLAG_IMMUTABLE;
        PendingIntent launch = PendingIntent.getActivity(context, appWidgetId, open, flags);
        views.setOnClickPendingIntent(R.id.widget_root, launch);
        views.setOnClickPendingIntent(R.id.widget_action, launch);
        views.setContentDescription(R.id.widget_action,
                startCurrentTask && selected != null ? "ابدأ جلسة " + selected.title : "افتح تطبيق مسار");
        manager.updateAppWidget(appWidgetId, views);
    }

    private static List<TaskEntry> readTasks(String json) {
        List<TaskEntry> tasks = new ArrayList<>();
        try {
            JSONArray array = new JSONArray(json == null ? "[]" : json);
            for (int i = 0; i < Math.min(array.length(), 50); i++) {
                JSONObject item = array.optJSONObject(i);
                if (item == null) continue;
                String title = item.optString("title", "").trim();
                int start = item.optInt("startMinute", -1);
                int end = item.optInt("endMinute", -1);
                if (title.isEmpty() || start < 0 || end > 1440 || end <= start) continue;
                int count = 0;
                int done = 0;
                JSONArray steps = item.optJSONArray("subtasks");
                if (steps != null) {
                    for (int j = 0; j < Math.min(steps.length(), 20); j++) {
                        Object raw = steps.opt(j);
                        String stepTitle = "";
                        boolean completed = false;
                        if (raw instanceof String) {
                            stepTitle = ((String) raw).trim();
                        } else if (raw instanceof JSONObject) {
                            JSONObject step = (JSONObject) raw;
                            stepTitle = step.optString("title", step.optString("text", "")).trim();
                            completed = step.optBoolean("done", false);
                        }
                        if (!stepTitle.isEmpty()) {
                            count++;
                            if (completed) done++;
                        }
                    }
                }
                tasks.add(new TaskEntry(title, start, end, count, done));
            }
        } catch (JSONException ignored) {
            // A malformed local plan is shown as empty; it never starts a session.
        }
        return tasks;
    }

    private static String formatMinute(int minute) {
        return String.format(Locale.ROOT, "%02d:%02d", minute / 60, minute % 60);
    }

    private static String formatDuration(long millis) {
        long minutes = Math.max(0L, (millis + 59999L) / 60000L);
        return String.format(Locale.ROOT, "%02d:%02d", minutes / 60L, minutes % 60L);
    }

    private static final class TaskEntry {
        final String title;
        final int startMinute;
        final int endMinute;
        final int subtaskCount;
        final int completedSubtasks;
        TaskEntry(String title, int startMinute, int endMinute, int subtaskCount, int completedSubtasks) {
            this.title = title;
            this.startMinute = startMinute;
            this.endMinute = endMinute;
            this.subtaskCount = subtaskCount;
            this.completedSubtasks = completedSubtasks;
        }
    }
}
