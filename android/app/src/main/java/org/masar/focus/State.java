package org.masar.focus;

import android.content.Context;
import android.content.SharedPreferences;
import android.os.SystemClock;
import android.provider.Settings;
import org.json.JSONArray;
import org.json.JSONObject;

public final class State {
    public static final int IDLE = 0, RUNNING = 1, PAUSED = 2, DONE = 3;

    private State() {}

    public static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("masar", Context.MODE_PRIVATE);
    }

    private static int boot(Context c) {
        try {
            return Settings.Global.getInt(c.getContentResolver(), Settings.Global.BOOT_COUNT);
        } catch (Exception e) {
            return -1;
        }
    }

    public static int status(Context c) {
        return prefs(c).getInt("state", IDLE);
    }

    public static long left(Context c) {
        SharedPreferences p = prefs(c);
        long base = p.getLong("base", 0L);
        if (status(c) != RUNNING) return Math.max(0L, base);
        long now = SystemClock.elapsedRealtime();
        long start = p.getLong("startElapsed", now);
        int currentBoot = boot(c);
        int savedBoot = p.getInt("boot", -2);
        if (currentBoot >= 0 && currentBoot == savedBoot && now >= start) {
            return TimerMath.remaining(base, now - start);
        }
        return TimerMath.wallRemaining(
                base,
                p.getLong("deadlineWall", System.currentTimeMillis()),
                System.currentTimeMillis()
        );
    }

    public static synchronized void start(
            Context c, String task, long duration, String firstStep, String resumeNote) {
        if (duration <= 0) throw new IllegalArgumentException("duration must be positive");
        int current = status(c);
        if (current == RUNNING || current == PAUSED) {
            long prevTotal = prefs(c).getLong("total", 0L);
            long elapsed = Math.max(0L, prevTotal - left(c));
            if (elapsed >= 60000L) {
                appendRecord(c, false, elapsed);
            }
        }
        long nowE = SystemClock.elapsedRealtime();
        long nowW = System.currentTimeMillis();
        prefs(c).edit()
                .putString("task", task)
                .putString("firstStep", firstStep == null ? "" : firstStep)
                .putString("resumeNote", resumeNote == null ? "" : resumeNote)
                .putLong("total", duration)
                .putLong("base", duration)
                .putLong("startElapsed", nowE)
                .putLong("startWall", nowW)
                .putLong("deadlineWall", nowW + duration)
                .putInt("boot", boot(c))
                .putInt("state", RUNNING)
                .putLong("lastReminderAt", 0L)
                .remove("interruptStart")
                .putInt("interruptions", 0)
                .putLong("interruptedMillis", 0L)
                .commit();
    }

    public static synchronized void pause(Context c) {
        long r = left(c);
        prefs(c).edit().putLong("base", r).putInt("state", PAUSED).commit();
    }

    public static synchronized void resume(Context c) {
        long r = left(c);
        if (r <= 0) return;
        long e = SystemClock.elapsedRealtime();
        long w = System.currentTimeMillis();
        prefs(c).edit()
                .putLong("base", r)
                .putLong("startElapsed", e)
                .putLong("startWall", w)
                .putLong("deadlineWall", w + r)
                .putInt("boot", boot(c))
                .putInt("state", RUNNING)
                .commit();
    }

    private static void appendRecord(Context c, boolean completed, long actualMillis) {
        SharedPreferences p = prefs(c);
        String task = p.getString("task", "");
        if ("استراحة".equals(task)) return;
        long total = p.getLong("total", 0L);
        if (total <= 0) return;
        int plannedMinutes = (int) Math.max(1L, total / 60000L);
        int actualMinutes = completed
                ? plannedMinutes
                : (int) Math.max(1L, actualMillis / 60000L);
        int interruptions = p.getInt("interruptions", 0);
        try {
            JSONArray records = new JSONArray(p.getString("sessionRecords", "[]"));
            JSONObject rec = new JSONObject();
            rec.put("task", task.isEmpty() ? "جلسة تركيز" : task);
            rec.put("plannedMinutes", plannedMinutes);
            rec.put("actualMinutes", actualMinutes);
            rec.put("completed", completed);
            rec.put("interruptions", interruptions);
            rec.put("timestampMs", System.currentTimeMillis());
            records.put(rec);
            while (records.length() > 100) records.remove(0);
            p.edit().putString("sessionRecords", records.toString()).commit();
        } catch (Exception ignored) {}
    }

    public static synchronized boolean completeIfDue(Context c) {
        if (status(c) != RUNNING || left(c) > 0) return false;
        SharedPreferences p = prefs(c);
        long total = p.getLong("total", 0L);
        try {
            if (!"استراحة".equals(p.getString("task", ""))) {
                JSONArray history = new JSONArray(p.getString("sessionHistory", "[]"));
                history.put(Math.max(1L, total / 60000L));
                while (history.length() > 20) history.remove(0);
                p.edit().putString("sessionHistory", history.toString()).commit();
            }
        } catch (Exception ignored) {}
        appendRecord(c, true, total);
        return p.edit().putInt("state", DONE).putLong("base", 0L).commit();
    }

    public static synchronized void end(Context c) {
        int current = status(c);
        if (current == RUNNING || current == PAUSED) {
            long total = prefs(c).getLong("total", 0L);
            long rem = left(c);
            long elapsed = Math.max(0L, total - rem);
            if (elapsed >= 60000L) {
                appendRecord(c, false, elapsed);
            }
        }
        prefs(c).edit()
                .putInt("state", IDLE)
                .putLong("base", 0L)
                .putLong("total", 0L)
                .putString("task", "")
                .putString("firstStep", "")
                .putString("resumeNote", "")
                .remove("interruptStart")
                .putInt("interruptions", 0)
                .putLong("interruptedMillis", 0L)
                .putLong("startElapsed", 0L)
                .putLong("startWall", 0L)
                .putLong("deadlineWall", 0L)
                .commit();
    }

    public static synchronized void clearSessionHistory(Context c) {
        prefs(c).edit()
                .remove("sessionHistory")
                .remove("sessionRecords")
                .commit();
    }
}
