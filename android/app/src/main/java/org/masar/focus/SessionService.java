package org.masar.focus;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.ServiceInfo;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.media.ToneGenerator;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;
import java.util.Locale;

public class SessionService extends Service {
    public static final String ACTION_UPDATE = "org.masar.focus.UPDATE";
    public static final String ACTION_SESSION_START = "org.masar.focus.SESSION_START";
    public static final String ACTION_PAUSE = "org.masar.focus.ACTION_PAUSE";
    public static final String ACTION_RESUME = "org.masar.focus.ACTION_RESUME";
    public static final String ACTION_END = "org.masar.focus.ACTION_END";

    private static final int NOTIFICATION_ID = 1;
    private static final String CHANNEL_ID = "masar_session";
    private static final float AMBIENT_VOLUME = 0.18f;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private ToneGenerator tone;
    private AudioManager audio;
    private NotificationManager notificationManager;
    private AudioFocusRequest toneFocusRequest;
    private AudioFocusRequest ambientFocusRequest;
    private MediaPlayer ambientPlayer;
    private Notification sessionNotification;
    private boolean toneFocusRequested;
    private boolean toneFocused;
    private boolean ambientFocusRequested;
    private boolean ambientFocused;
    private boolean ambientFocusBlocked;
    private boolean mediaPlaybackTypeActive;
    private boolean destroying;
    private int lastWidgetMinutes = Integer.MIN_VALUE;

    private final AudioManager.OnAudioFocusChangeListener toneFocusListener = change -> {
        if (change <= 0) {
            toneFocused = false;
            stopSound();
        } else if (toneFocusRequested) {
            toneFocused = true;
        }
    };

    private final AudioManager.OnAudioFocusChangeListener ambientFocusListener = change -> {
        if (change == AudioManager.AUDIOFOCUS_GAIN) {
            ambientFocusRequested = true;
            ambientFocused = true;
            ambientFocusBlocked = false;
            setAmbientVolume(AMBIENT_VOLUME);
            if (ambientShouldPlay()) startAmbientPlayer();
        } else if (change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK) {
            setAmbientVolume(0.06f);
        } else if (change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) {
            ambientFocused = false;
            pauseAmbientPlayer();
        } else if (change == AudioManager.AUDIOFOCUS_LOSS) {
            ambientFocused = false;
            ambientFocusBlocked = true;
            releaseAmbientPlayer();
            abandonAmbientFocus();
            updateForegroundForAmbient(false);
        }
    };

    private final Runnable finishTone = () -> {
        if (tone != null) tone.stopTone();
        abandonToneFocus();
        if (ambientShouldPlay()) {
            setAmbientVolume(AMBIENT_VOLUME);
            syncAmbientPlayback();
        }
    };

    private final Runnable pulse = new Runnable() {
        @Override public void run() {
            int st = State.status(SessionService.this);
            if (st != State.RUNNING) {
                if (st == State.PAUSED) {
                    updateLiveNotification(State.left(SessionService.this),
                            State.prefs(SessionService.this).getLong("total", 0), true);
                    return;
                }
                stopSelf();
                return;
            }
            syncAmbientPlayback();
            long left = State.left(SessionService.this);
            long total = State.prefs(SessionService.this).getLong("total", 0);
            long elapsed = Math.max(0, total - left);
            updateLiveNotification(left, total, false);

            int displayedMinutes = (int) Math.min(Integer.MAX_VALUE, (left + 59999L) / 60000L);
            if (displayedMinutes != lastWidgetMinutes) {
                lastWidgetMinutes = displayedMinutes;
                FlowWidgetProvider.updateAll(SessionService.this);
            }
            if (left <= 0) {
                if (State.completeIfDue(SessionService.this)) {
                    FlowWidgetProvider.updateAll(SessionService.this);
                    stopSound();
                    stopAmbientAndReleaseFocus();
                    SharedPreferences donePrefs = State.prefs(SessionService.this);
                    play(toneFor(donePrefs.getInt("endTone", 1)), 1200);
                    vibrateIfEnabled();
                    handler.postDelayed(() -> stopSelf(), 1500);
                } else {
                    stopSelf();
                }
                return;
            }
            SharedPreferences p = State.prefs(SessionService.this);
            int min = p.getInt("interval", 0);
            long interval = min * 60000L;
            long last = p.getLong("lastReminderAt", 0L);
            if (min > 0 && TimerMath.reminderDue(elapsed, interval, last)) {
                p.edit().putLong("lastReminderAt", elapsed).commit();
                int choice = p.getInt("sound", 0);
                play(choice == 0 ? ToneGenerator.TONE_PROP_BEEP2
                        : choice == 1 ? ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD
                        : ToneGenerator.TONE_DTMF_5, 650);
            } else if (p.getBoolean("tick", false)) {
                play(ToneGenerator.TONE_PROP_BEEP, 50);
            }
            handler.postDelayed(this, 1000);
        }
    };

    private Notification buildSessionNotification(long leftMs, long totalMs, boolean paused) {
        SharedPreferences p = State.prefs(this);
        String task = p.getString("task", "جلسة التركيز");
        if (task == null || task.trim().isEmpty()) task = "جلسة التركيز";

        Intent open = new Intent(this, MainActivity.class);
        PendingIntent pending = PendingIntent.getActivity(this, 0, open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);

        int mutability = Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0;
        Intent toggleIntent = new Intent(this, SessionService.class)
                .setAction(paused ? ACTION_RESUME : ACTION_PAUSE);
        PendingIntent togglePending = PendingIntent.getService(
                this, 1, toggleIntent, PendingIntent.FLAG_UPDATE_CURRENT | mutability);

        Intent endIntent = new Intent(this, SessionService.class).setAction(ACTION_END);
        PendingIntent endPending = PendingIntent.getService(
                this, 2, endIntent, PendingIntent.FLAG_UPDATE_CURRENT | mutability);

        String timeText = formatClock(leftMs);
        String contentText = (paused ? "متوقفة مؤقتاً · " : "المتبقي ") + timeText;
        int progress = totalMs > 0
                ? (int) Math.round(100.0 * Math.max(0, totalMs - leftMs) / totalMs)
                : 0;

        Notification.Builder builder = new Notification.Builder(this, CHANNEL_ID)
                .setContentTitle(task)
                .setContentText(contentText)
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentIntent(pending)
                .setOngoing(!paused)
                .setOnlyAlertOnce(true)
                .setProgress(100, Math.max(0, Math.min(100, progress)), false)
                .addAction(new Notification.Action.Builder(
                        null, paused ? "استئناف" : "إيقاف مؤقت", togglePending).build())
                .addAction(new Notification.Action.Builder(
                        null, "إنهاء", endPending).build());

        return builder.build();
    }

    private void updateLiveNotification(long leftMs, long totalMs, boolean paused) {
        if (destroying || notificationManager == null) return;
        sessionNotification = buildSessionNotification(leftMs, totalMs, paused);
        notificationManager.notify(NOTIFICATION_ID, sessionNotification);
    }

    private static String formatClock(long ms) {
        long sec = (Math.max(0L, ms) + 999L) / 1000L;
        long h = sec / 3600L;
        long m = (sec / 60L) % 60L;
        long s = sec % 60L;
        if (h > 0) {
            return String.format(Locale.ROOT, "%02d:%02d:%02d", h, m, s);
        }
        return String.format(Locale.ROOT, "%02d:%02d", m, s);
    }

    @Override public void onCreate() {
        super.onCreate();
        audio = (AudioManager) getSystemService(AUDIO_SERVICE);
        try { tone = new ToneGenerator(AudioManager.STREAM_MUSIC, 42); }
        catch (Exception ignored) { }

        notificationManager = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        notificationManager.createNotificationChannel(new NotificationChannel(
                CHANNEL_ID, "جلسة التركيز", NotificationManager.IMPORTANCE_LOW));

        sessionNotification = buildSessionNotification(
                State.left(this), State.prefs(this).getLong("total", 0L),
                State.status(this) == State.PAUSED);

        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIFICATION_ID, sessionNotification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE);
        } else {
            startForeground(NOTIFICATION_ID, sessionNotification);
        }
    }

    private int toneFor(int choice) {
        return choice == 0 ? ToneGenerator.TONE_PROP_BEEP2
                : choice == 1 ? ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD
                : ToneGenerator.TONE_DTMF_5;
    }

    private void vibrateIfEnabled() {
        try {
            if (!State.prefs(this).getBoolean("haptic", true)) return;
            Vibrator vibrator = (Vibrator) getSystemService(VIBRATOR_SERVICE);
            if (vibrator == null) return;
            if (Build.VERSION.SDK_INT >= 26) {
                vibrator.vibrate(VibrationEffect.createOneShot(110, VibrationEffect.DEFAULT_AMPLITUDE));
            } else {
                vibrator.vibrate(110);
            }
        } catch (Exception ignored) { }
    }

    private boolean requestToneFocus() {
        if (toneFocused) return true;
        if (audio == null) return false;
        try {
            int result;
            if (Build.VERSION.SDK_INT >= 26) {
                if (toneFocusRequest == null) {
                    AudioAttributes attributes = new AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build();
                    toneFocusRequest = new AudioFocusRequest.Builder(
                            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                            .setAudioAttributes(attributes)
                            .setOnAudioFocusChangeListener(toneFocusListener, handler)
                            .build();
                }
                result = audio.requestAudioFocus(toneFocusRequest);
            } else {
                result = audio.requestAudioFocus(toneFocusListener, AudioManager.STREAM_MUSIC,
                        AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK);
            }
            toneFocused = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
            toneFocusRequested = toneFocused;
            return toneFocused;
        } catch (Exception ignored) {
            toneFocused = false;
            toneFocusRequested = false;
            return false;
        }
    }

    private void abandonToneFocus() {
        boolean requested = toneFocusRequested;
        toneFocusRequested = false;
        toneFocused = false;
        if (!requested || audio == null) return;
        try {
            if (Build.VERSION.SDK_INT >= 26 && toneFocusRequest != null) {
                audio.abandonAudioFocusRequest(toneFocusRequest);
            } else {
                audio.abandonAudioFocus(toneFocusListener);
            }
        } catch (Exception ignored) { }
    }

    private void play(int kind, int milliseconds) {
        try {
            if (tone == null) return;
            boolean shareAmbientFocus = ambientShouldPlay() && ambientFocusRequested && ambientFocused;
            if (shareAmbientFocus) {
                if (milliseconds <= 120) {
                    setAmbientVolume(0.06f);
                } else {
                    pauseAmbientPlayer();
                }
            } else if (!requestToneFocus()) {
                if (ambientShouldPlay()) syncAmbientPlayback();
                return;
            }
            handler.removeCallbacks(finishTone);
            tone.stopTone();
            if (tone.startTone(kind, milliseconds)) {
                handler.postDelayed(finishTone, Math.max(0, milliseconds) + 100L);
            } else {
                abandonToneFocus();
                if (ambientShouldPlay()) {
                    setAmbientVolume(AMBIENT_VOLUME);
                    syncAmbientPlayback();
                }
            }
        } catch (Exception ignored) {
            stopSound();
            if (ambientShouldPlay()) {
                setAmbientVolume(AMBIENT_VOLUME);
                syncAmbientPlayback();
            }
        }
    }

    private void stopSound() {
        handler.removeCallbacks(finishTone);
        if (tone != null) tone.stopTone();
        abandonToneFocus();
    }

    private boolean ambientShouldPlay() {
        return !destroying && State.status(this) == State.RUNNING
                && State.prefs(this).getBoolean("ambientSound", false);
    }

    private boolean requestAmbientFocus() {
        if (ambientFocused) return true;
        if (ambientFocusRequested || ambientFocusBlocked || audio == null) return false;
        try {
            int result;
            if (Build.VERSION.SDK_INT >= 26) {
                if (ambientFocusRequest == null) {
                    AudioAttributes attributes = new AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build();
                    ambientFocusRequest = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                            .setAudioAttributes(attributes)
                            .setOnAudioFocusChangeListener(ambientFocusListener, handler)
                            .build();
                }
                result = audio.requestAudioFocus(ambientFocusRequest);
            } else {
                result = audio.requestAudioFocus(ambientFocusListener, AudioManager.STREAM_MUSIC,
                        AudioManager.AUDIOFOCUS_GAIN);
            }
            ambientFocused = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
            ambientFocusRequested = ambientFocused;
            if (!ambientFocused) ambientFocusBlocked = true;
            return ambientFocused;
        } catch (Exception ignored) {
            ambientFocused = false;
            ambientFocusRequested = false;
            ambientFocusBlocked = true;
            return false;
        }
    }

    private void abandonAmbientFocus() {
        boolean requested = ambientFocusRequested;
        ambientFocusRequested = false;
        ambientFocused = false;
        if (!requested || audio == null) return;
        try {
            if (Build.VERSION.SDK_INT >= 26 && ambientFocusRequest != null) {
                audio.abandonAudioFocusRequest(ambientFocusRequest);
            } else {
                audio.abandonAudioFocus(ambientFocusListener);
            }
        } catch (Exception ignored) { }
    }

    private void syncAmbientPlayback() {
        if (!ambientShouldPlay()) {
            stopAmbientAndReleaseFocus();
            return;
        }
        if (!requestAmbientFocus()) return;
        startAmbientPlayer();
    }

    private void startAmbientPlayer() {
        if (!ambientShouldPlay() || !ambientFocused) return;
        try {
            if (ambientPlayer == null) {
                AudioAttributes attributes = new AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build();
                ambientPlayer = MediaPlayer.create(this, R.raw.rain_ambience, attributes,
                        AudioManager.AUDIO_SESSION_ID_GENERATE);
                if (ambientPlayer == null) {
                    ambientFocusBlocked = true;
                    abandonAmbientFocus();
                    return;
                }
                ambientPlayer.setLooping(true);
                ambientPlayer.setVolume(AMBIENT_VOLUME, AMBIENT_VOLUME);
            }
            updateForegroundForAmbient(true);
            if (!ambientPlayer.isPlaying()) ambientPlayer.start();
        } catch (Exception ignored) {
            stopAmbientAndReleaseFocus();
            ambientFocusBlocked = true;
        }
    }

    private void pauseAmbientPlayer() {
        try {
            if (ambientPlayer != null && ambientPlayer.isPlaying()) ambientPlayer.pause();
        } catch (Exception ignored) { }
    }

    private void setAmbientVolume(float volume) {
        try { if (ambientPlayer != null) ambientPlayer.setVolume(volume, volume); }
        catch (Exception ignored) { }
    }

    private void releaseAmbientPlayer() {
        if (ambientPlayer == null) return;
        try {
            if (ambientPlayer.isPlaying()) ambientPlayer.stop();
        } catch (Exception ignored) { }
        try { ambientPlayer.release(); }
        catch (Exception ignored) { }
        ambientPlayer = null;
    }

    private void stopAmbientAndReleaseFocus() {
        releaseAmbientPlayer();
        abandonAmbientFocus();
        ambientFocusBlocked = false;
        updateForegroundForAmbient(false);
    }

    private void updateForegroundForAmbient(boolean enabled) {
        if (destroying || sessionNotification == null) return;
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                if (mediaPlaybackTypeActive == enabled) return;
                int types = ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE;
                if (enabled) types |= ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK;
                startForeground(NOTIFICATION_ID, sessionNotification, types);
                mediaPlaybackTypeActive = enabled;
            } else if (Build.VERSION.SDK_INT >= 29 && enabled && !mediaPlaybackTypeActive) {
                startForeground(NOTIFICATION_ID, sessionNotification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK);
                mediaPlaybackTypeActive = true;
            }
        } catch (Exception ignored) {
            if (enabled) mediaPlaybackTypeActive = false;
        }
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        String action = intent == null ? null : intent.getAction();
        if (ACTION_PAUSE.equals(action)) {
            if (State.status(this) == State.RUNNING) {
                State.pause(this);
                stopSound();
                stopAmbientAndReleaseFocus();
                FlowWidgetProvider.updateAll(this);
                updateLiveNotification(State.left(this), State.prefs(this).getLong("total", 0L), true);
            }
            return START_STICKY;
        } else if (ACTION_RESUME.equals(action)) {
            if (State.status(this) == State.PAUSED && State.left(this) > 0) {
                State.resume(this);
                FlowWidgetProvider.updateAll(this);
                ambientFocusBlocked = false;
                syncAmbientPlayback();
            }
        } else if (ACTION_END.equals(action)) {
            State.end(this);
            FlowWidgetProvider.updateAll(this);
            stopSelf();
            return START_NOT_STICKY;
        } else if (ACTION_UPDATE.equals(action)) {
            stopSound();
            ambientFocusBlocked = false;
            syncAmbientPlayback();
        } else if (ACTION_SESSION_START.equals(action)) {
            ambientFocusBlocked = false;
            syncAmbientPlayback();
            SharedPreferences prefs = State.prefs(this);
            play(toneFor(prefs.getInt("startTone", 0)), 280);
            vibrateIfEnabled();
        } else {
            ambientFocusBlocked = false;
            syncAmbientPlayback();
        }
        handler.removeCallbacks(pulse);
        handler.post(pulse);
        return START_STICKY;
    }

    @Override public void onDestroy() {
        destroying = true;
        handler.removeCallbacksAndMessages(null);
        stopSound();
        stopAmbientAndReleaseFocus();
        if (tone != null) tone.release();
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}
