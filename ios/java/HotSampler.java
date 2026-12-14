package studio.xyo.launcher;

import java.io.BufferedWriter;
import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStreamWriter;
import java.io.PrintWriter;
import java.util.Map;

/** Short, opt-in diagnostic for the demo. Only method names, never arguments or local variables. */
final class HotSampler extends Thread {
    private final File target;
    private final Thread render;

    private HotSampler(File dir) {
        super("Xyo sampler");
        render = Thread.currentThread();
        target = new File(dir, "logs/xyo-stacks.txt");
        setDaemon(true);
    }

    static void begin(File dir) {
        if (Boolean.getBoolean("xyo.profile")) new HotSampler(dir).start();
    }

    private static void record(PrintWriter out, char role, Thread t, StackTraceElement[] frames) {
        if (frames.length == 0 || t.getState() != State.RUNNABLE) return;
        StringBuilder line = new StringBuilder(1024);
        line.append(System.currentTimeMillis()).append(' ').append(role);
        for (int i = 0; i < Math.min(28,frames.length); ++i) {
            StackTraceElement f = frames[i];
            line.append(' ').append(f.getClassName()).append('.').append(f.getMethodName())
                .append(':').append(f.getLineNumber());
        }
        out.println(line);
    }

    public void run() {
        try (PrintWriter out = new PrintWriter(new BufferedWriter(
                     new OutputStreamWriter(new FileOutputStream(target), "UTF-8")))) {
            for (int i = 0; i < 18000 && render.isAlive(); ++i) {
                Thread.sleep(43);
                if (i % 6 == 0) {
                    for (Map.Entry<Thread,StackTraceElement[]> e : Thread.getAllStackTraces().entrySet()) {
                        Thread t = e.getKey();
                        if (t == render) record(out, 'R', t, e.getValue());
                        else if (t.getName().equals("Server thread")) record(out, 'S', t, e.getValue());
                        else if (t.getName().startsWith("Worker-Main")) record(out, 'W', t, e.getValue());
                    }
                } else record(out, 'R', render, render.getStackTrace());
                if (i % 48 == 0) out.flush();
            }
        } catch (Throwable error) {
            System.err.println("[Xyo] Profile stopped " + error.getClass().getName());
        }
    }
}
