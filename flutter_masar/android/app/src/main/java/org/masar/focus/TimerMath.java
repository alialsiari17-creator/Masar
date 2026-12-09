package org.masar.focus;
public final class TimerMath {
    private TimerMath() {}
    public static long remaining(long base, long elapsed) { return Math.max(0L, base - Math.max(0L, elapsed)); }
    public static long wallRemaining(long base, long deadline, long wallNow) { return Math.max(0L, Math.min(base, deadline - wallNow)); }
    public static float progress(long total, long remaining) {
        if (total <= 0) return 0f;
        return Math.max(0f, Math.min(1f, 1f - (float)Math.max(0L, remaining) / total));
    }
    public static boolean reminderDue(long elapsed, long interval, long last) {
        return interval > 0 && elapsed >= interval && elapsed - last >= interval;
    }
}
