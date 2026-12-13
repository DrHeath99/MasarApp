package org.masar.focus;

import android.Manifest;
import android.app.admin.DevicePolicyManager;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import androidx.annotation.NonNull;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;
import org.json.JSONArray;

public class MainActivity extends FlutterActivity {
    private static final int FLOW_EXPORT_REQUEST = 4101;
    private static final int FLOW_IMPORT_REQUEST = 4102;
    private static final int FLOW_FILE_MAX_BYTES = 262144;
    private MethodChannel.Result pendingFlowFileResult;
    private String pendingFlowExportJson;
    private int pendingFlowFileRequest;
    private Map<String, Object> pendingWidgetStart;

    @Override
    protected void onCreate(android.os.Bundle savedInstanceState) {
        captureWidgetStart(getIntent());
        super.onCreate(savedInstanceState);
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        captureWidgetStart(intent);
    }

    private void captureWidgetStart(Intent intent) {
        pendingWidgetStart = null;
        if (intent == null || !FlowWidgetProvider.ACTION_WIDGET_START.equals(intent.getAction())) return;
        String task = intent.getStringExtra(FlowWidgetProvider.EXTRA_TASK);
        int startMinute = intent.getIntExtra(FlowWidgetProvider.EXTRA_START_MINUTE, -1);
        int endMinute = intent.getIntExtra(FlowWidgetProvider.EXTRA_END_MINUTE, -1);
        if (task == null || task.trim().isEmpty() || startMinute < 0 || endMinute > 1440 || endMinute <= startMinute) return;
        Map<String, Object> request = new HashMap<>();
        request.put("task", task.trim());
        request.put("startMinute", startMinute);
        request.put("endMinute", endMinute);
        pendingWidgetStart = request;
    }

    private void launchFlowFilePicker(MethodChannel.Result result, boolean export, String json) {
        if (pendingFlowFileResult != null) {
            result.error("busy", "يوجد اختيار ملف مفتوح بالفعل", null);
            return;
        }
        if (export && json.getBytes(StandardCharsets.UTF_8).length > FLOW_FILE_MAX_BYTES) {
            result.error("too_large", "حجم خطة فلو يتجاوز 256 كيلوبايت", null);
            return;
        }
        Intent intent = new Intent(export ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        if (export) {
            intent.setType("application/json");
            intent.putExtra(Intent.EXTRA_TITLE, "Masar-Flow-backup.json");
        } else {
            intent.setType("*/*");
            intent.putExtra(Intent.EXTRA_MIME_TYPES, new String[]{"application/json", "text/plain"});
        }
        pendingFlowFileResult = result;
        pendingFlowExportJson = export ? json : null;
        pendingFlowFileRequest = export ? FLOW_EXPORT_REQUEST : FLOW_IMPORT_REQUEST;
        try {
            startActivityForResult(intent, pendingFlowFileRequest);
        } catch (Exception error) {
            pendingFlowFileResult = null;
            pendingFlowExportJson = null;
            pendingFlowFileRequest = 0;
            result.error("file_picker", error.getMessage(), null);
        }
    }

    @Override
    public void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if ((requestCode != FLOW_EXPORT_REQUEST && requestCode != FLOW_IMPORT_REQUEST)
                || requestCode != pendingFlowFileRequest) return;
        MethodChannel.Result callback = pendingFlowFileResult;
        String exportJson = pendingFlowExportJson;
        pendingFlowFileResult = null;
        pendingFlowExportJson = null;
        pendingFlowFileRequest = 0;
        if (callback == null) return;
        Uri uri = data == null ? null : data.getData();
        if (resultCode != RESULT_OK || uri == null) {
            callback.success(requestCode == FLOW_EXPORT_REQUEST ? Boolean.FALSE : null);
            return;
        }
        try {
            if (requestCode == FLOW_EXPORT_REQUEST) {
                try (OutputStream output = getContentResolver().openOutputStream(uri, "wt")) {
                    if (output == null) throw new IOException("تعذر فتح ملف النسخة للكتابة");
                    output.write(exportJson.getBytes(StandardCharsets.UTF_8));
                    output.flush();
                }
                callback.success(Boolean.TRUE);
            } else {
                try (InputStream input = getContentResolver().openInputStream(uri);
                     ByteArrayOutputStream output = new ByteArrayOutputStream()) {
                    if (input == null) throw new IOException("تعذر فتح ملف فلو للقراءة");
                    byte[] buffer = new byte[8192];
                    int count;
                    int total = 0;
                    while ((count = input.read(buffer)) != -1) {
                        total += count;
                        if (total > FLOW_FILE_MAX_BYTES) {
                            throw new IOException("حجم ملف فلو يتجاوز 256 كيلوبايت");
                        }
                        output.write(buffer, 0, count);
                    }
                    callback.success(new String(output.toByteArray(), StandardCharsets.UTF_8));
                }
            }
        } catch (Exception error) {
            callback.error("file_error", error.getMessage(), null);
        }
    }

    private void service(String action) {
        try {
            Intent i = new Intent(this, SessionService.class);
            if (action != null) i.setAction(action);
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(i);
            else startService(i);
        } catch (Exception ignored) {}
    }

    private void stop() {
        stopService(new Intent(this, SessionService.class));
    }

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "org.masar.focus/session")
                .setMethodCallHandler((call, result) -> {
                    try {
                        SharedPreferences p = State.prefs(this);
                        switch (call.method) {
                            case "widgetPendingStart": {
                                Map<String, Object> request = pendingWidgetStart;
                                pendingWidgetStart = null;
                                result.success(request);
                                break;
                            }
                            case "state": {
                                Map<String, Object> m = new HashMap<>();
                                m.put("state", State.status(this));
                                m.put("left", State.left(this));
                                m.put("total", p.getLong("total", 0));
                                m.put("task", p.getString("task", ""));
                                m.put("firstStep", p.getString("firstStep", ""));
                                m.put("resumeNote", p.getString("resumeNote", ""));
                                m.put("interruptionActive", p.getLong("interruptStart", 0L) > 0);
                                m.put("interruptionCount", p.getInt("interruptions", 0));
                                m.put("breakMinutes", p.getInt("breakMinutes", 5));
                                m.put("sessionRecords", p.getString("sessionRecords", "[]"));
                                int suggestion = 0, suggestionSampleCount = 0;
                                try {
                                    JSONArray h = new JSONArray(p.getString("sessionHistory", "[]"));
                                    long sum = 0L;
                                    for (int j = h.length() - 1; j >= 0 && suggestionSampleCount < 5; j--) {
                                        int sessionMinutes = h.optInt(j, 0);
                                        if (sessionMinutes <= 0) continue;
                                        sum += sessionMinutes;
                                        suggestionSampleCount++;
                                    }
                                    if (suggestionSampleCount > 0) {
                                        suggestion = Math.max(1, Math.min(180, Math.round((float) sum / suggestionSampleCount)));
                                    }
                                } catch (Exception ignored) {
                                    suggestionSampleCount = 0;
                                }
                                m.put("suggestedMinutes", suggestion);
                                m.put("suggestionSampleCount", suggestionSampleCount);
                                m.put("visual", p.getInt("visual", 14));
                                m.put("themeIndex", p.getInt("themeIndex", 0));
                                m.put("visualSpeed", p.getInt("visualSpeed", 1));
                                m.put("reverseVisual", p.getBoolean("reverseVisual", false));
                                m.put("reduceMotion", p.getBoolean("reduceMotion", false));
                                m.put("highContrast", p.getBoolean("highContrast", false));
                                m.put("darkMode", p.getBoolean("darkMode", false));
                                m.put("startTone", p.getInt("startTone", 0));
                                m.put("endTone", p.getInt("endTone", 1));
                                m.put("haptic", p.getBoolean("haptic", true));
                                m.put("sound", p.getInt("sound", 0));
                                m.put("tick", p.getBoolean("tick", false));
                                m.put("focus", p.getBoolean("focus", false));
                                m.put("focusExitLevel", p.getInt("focusExitLevel", 0));
                                m.put("ambientSound", p.getBoolean("ambientSound", false));
                                m.put("interval", p.getInt("interval", 0));
                                result.success(m);
                                break;
                            }
                            case "clearSessionHistory":
                                State.clearSessionHistory(this);
                                result.success(null);
                                break;
                            case "flowList":
                                result.success(p.getString("flowTasks", "[]"));
                                break;
                            case "screenPinningStart": {
                                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) {
                                    result.error("unsupported", "تثبيت الشاشة يتطلب Android 5 أو أحدث", null);
                                    break;
                                }
                                DevicePolicyManager policy = (DevicePolicyManager) getSystemService(Context.DEVICE_POLICY_SERVICE);
                                if (policy == null) {
                                    result.error("policy_unavailable", "تعذر التحقق من سياسة تثبيت الشاشة؛ لم أبدأ التثبيت", null);
                                    break;
                                }
                                if (policy.isLockTaskPermitted(getPackageName())) {
                                    result.error("managed_lock_task", "هذا الجهاز يسمح بقفل مؤسسي للتطبيق؛ لم أبدأه حفاظًا على إمكانية الخروج", null);
                                    break;
                                }
                                startLockTask();
                                result.success(true);
                                break;
                            }
                            case "flowExportFile": {
                                String flowExportJson = call.argument("json");
                                if (flowExportJson == null) result.error("invalid", "خطة فلو غير صالحة", null);
                                else launchFlowFilePicker(result, true, flowExportJson);
                                break;
                            }
                            case "flowImportFile":
                                launchFlowFilePicker(result, false, null);
                                break;
                            case "flowTemplateSave": {
                                int weekday = call.argument("weekday") == null ? 1 : (Integer) call.argument("weekday");
                                String templateJson = call.argument("json");
                                if (weekday < 1 || weekday > 7 || templateJson == null) {
                                    result.error("invalid", "قالب فلو غير صالح", null);
                                } else {
                                    p.edit().putString("flowTemplate_" + weekday, templateJson).apply();
                                    result.success(true);
                                }
                                break;
                            }
                            case "flowTemplateLoad": {
                                int templateDay = call.argument("weekday") == null ? 1 : (Integer) call.argument("weekday");
                                result.success(p.getString("flowTemplate_" + templateDay, null));
                                break;
                            }
                            case "flowBackupAvailable":
                                result.success(p.getString("flowBackupTasks", null) != null);
                                break;
                            case "flowBackupLoad":
                                result.success(p.getString("flowBackupTasks", null));
                                break;
                            case "flowSave": {
                                String flowJson = call.argument("json");
                                if (flowJson == null) {
                                    result.error("invalid", "خطة فلو غير صالحة", null);
                                } else {
                                    String previousFlowJson = p.getString("flowTasks", null);
                                    SharedPreferences.Editor flowEditor = p.edit();
                                    if (previousFlowJson != null && !previousFlowJson.equals(flowJson)) {
                                        flowEditor.putString("flowBackupTasks", previousFlowJson);
                                    }
                                    flowEditor.putString("flowTasks", flowJson).apply();
                                    FlowWidgetProvider.updateAll(this);
                                    result.success(true);
                                }
                                break;
                            }
                            case "settings": {
                                Integer visual = call.argument("visual");
                                Integer sound = call.argument("sound");
                                Integer interval = call.argument("interval");
                                Integer breakMinutes = call.argument("breakMinutes");
                                Integer themeIndex = call.argument("themeIndex");
                                Integer visualSpeed = call.argument("visualSpeed");
                                Integer startTone = call.argument("startTone");
                                Integer endTone = call.argument("endTone");
                                Integer focusExitLevel = call.argument("focusExitLevel");
                                Boolean reverseVisual = call.argument("reverseVisual");
                                Boolean reduceMotion = call.argument("reduceMotion");
                                Boolean highContrast = call.argument("highContrast");
                                Boolean darkMode = call.argument("darkMode");
                                Boolean haptic = call.argument("haptic");
                                Boolean tick = call.argument("tick");
                                Boolean focus = call.argument("focus");
                                Boolean ambientSound = call.argument("ambientSound");
                                p.edit()
                                        .putInt("visual", visual == null ? 14 : visual)
                                        .putInt("sound", sound == null ? 0 : sound)
                                        .putInt("themeIndex", themeIndex == null ? 0 : Math.max(0, Math.min(4, themeIndex)))
                                        .putInt("visualSpeed", visualSpeed == null ? 1 : Math.max(0, Math.min(2, visualSpeed)))
                                        .putBoolean("reverseVisual", reverseVisual != null && reverseVisual)
                                        .putBoolean("reduceMotion", reduceMotion != null && reduceMotion)
                                        .putBoolean("highContrast", highContrast != null && highContrast)
                                        .putBoolean("darkMode", darkMode != null && darkMode)
                                        .putInt("startTone", startTone == null ? 0 : Math.max(0, Math.min(2, startTone)))
                                        .putInt("endTone", endTone == null ? 1 : Math.max(0, Math.min(2, endTone)))
                                        .putBoolean("haptic", haptic == null || haptic)
                                        .putInt("interval", interval == null ? 0 : interval)
                                        .putInt("breakMinutes", breakMinutes == null ? 5 : breakMinutes)
                                        .putBoolean("tick", tick != null && tick)
                                        .putBoolean("focus", focus != null && focus)
                                        .putInt("focusExitLevel", focusExitLevel == null ? 0 : Math.max(0, Math.min(2, focusExitLevel)))
                                        .putBoolean("ambientSound", ambientSound != null && ambientSound)
                                        .commit();
                                if (State.status(this) == State.RUNNING) {
                                    Intent i = new Intent(this, SessionService.class).setAction(SessionService.ACTION_UPDATE);
                                    if (Build.VERSION.SDK_INT >= 26) startForegroundService(i);
                                    else startService(i);
                                }
                                result.success(null);
                                break;
                            }
                            case "start": {
                                String task = call.argument("task");
                                String firstStep = call.argument("firstStep");
                                String resumeNote = call.argument("resumeNote");
                                Integer mins = call.argument("minutes");
                                if (task == null || task.trim().isEmpty() || mins == null || mins < 1 || mins > 1440) {
                                    result.error("invalid", "أدخل المهمة ومدة صحيحة", null);
                                    break;
                                }
                                State.start(this, task, mins * 60000L, firstStep, resumeNote);
                                FlowWidgetProvider.updateAll(this);
                                if (Build.VERSION.SDK_INT >= 33
                                        && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                                        && !p.getBoolean("notifAsked", false)) {
                                    p.edit().putBoolean("notifAsked", true).apply();
                                    requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 7);
                                }
                                service(SessionService.ACTION_SESSION_START);
                                result.success(null);
                                break;
                            }
                            case "interruptionStart":
                                if (State.status(this) == State.RUNNING) {
                                    p.edit()
                                            .putLong("interruptStart", System.currentTimeMillis())
                                            .putInt("interruptions", p.getInt("interruptions", 0) + 1)
                                            .apply();
                                    State.pause(this);
                                    stop();
                                    FlowWidgetProvider.updateAll(this);
                                }
                                result.success(null);
                                break;
                            case "interruptionEnd": {
                                long interruptedAt = p.getLong("interruptStart", 0L);
                                if (interruptedAt > 0 && State.status(this) == State.PAUSED) {
                                    long duration = Math.max(0, System.currentTimeMillis() - interruptedAt);
                                    p.edit()
                                            .putLong("interruptedMillis", p.getLong("interruptedMillis", 0L) + duration)
                                            .remove("interruptStart")
                                            .apply();
                                    State.resume(this);
                                    service(null);
                                    FlowWidgetProvider.updateAll(this);
                                }
                                result.success(null);
                                break;
                            }
                            case "pause":
                                if (State.status(this) == State.RUNNING) {
                                    State.pause(this);
                                    stop();
                                    FlowWidgetProvider.updateAll(this);
                                }
                                result.success(null);
                                break;
                            case "resume":
                                if (State.status(this) == State.PAUSED && State.left(this) > 0) {
                                    State.resume(this);
                                    service(null);
                                    FlowWidgetProvider.updateAll(this);
                                }
                                result.success(null);
                                break;
                            case "end":
                                State.end(this);
                                stop();
                                FlowWidgetProvider.updateAll(this);
                                result.success(null);
                                break;
                            default:
                                result.notImplemented();
                        }
                    } catch (Exception e) {
                        result.error("operation", e.getMessage(), null);
                    }
                });
        if (State.status(this) == State.RUNNING) service(null);
    }
}
