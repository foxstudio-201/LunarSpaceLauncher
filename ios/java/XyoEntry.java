package studio.xyo.launcher;

import java.io.File;
import java.io.FileOutputStream;
import java.io.PrintStream;
import java.lang.reflect.InvocationTargetException;
import java.util.Arrays;

public final class XyoEntry {
    private XyoEntry() {}
    private static native int registerGraphics();
    private static native String checkWindow();
    // Don't print the argument vector. It can contain a Minecraft session.
    public static String start(String[] argv) {
        File output = new File(argv[0], "logs/java-console.log");
        String secret = null;
        for (int i=2; i+1<argv.length; i++)
            if ("--accessToken".equals(argv[i])) secret = argv[i+1];
        try {
            PrintStream log = new PrintStream(new FileOutputStream(output, true), true, "UTF-8");
            System.setOut(log);
            System.setErr(log);
            log.println("[Xyo] " + System.getProperty("java.vm.name") + " " + System.getProperty("java.version"));
            log.println("[Xyo] java.home = " + System.getProperty("java.home"));
            boolean zipProvider=false;
            for (java.nio.file.spi.FileSystemProvider provider : java.nio.file.spi.FileSystemProvider.installedProviders())
                if ("jar".equals(provider.getScheme())) zipProvider=true;
            if (!zipProvider)throw new IllegalStateException("Missing jdk.zipfs provider");
            log.println("[Xyo] jdk.zipfs ready");
            if ("3.3.3".equals(System.getProperty("xyo.lwjgl"))) {
                int count=registerGraphics();
                log.println("[Xyo] LWJGL JNI methods linked: "+count);
                if(count<4000)throw new UnsatisfiedLinkError("Incomplete LWJGL iOS " + count);
                if ("1.21.1".equals(System.getProperty("xyo.testIcon"))) {
                    File icon=new File(argv[0],"saves/Demo_World/icon.png");
                    if(icon.isFile()) {
                        java.awt.image.BufferedImage read=javax.imageio.ImageIO.read(icon);
                        java.io.ByteArrayOutputStream png=new java.io.ByteArrayOutputStream();
                        if(!javax.imageio.ImageIO.write(read,"PNG",png) || png.size()<33 ||
                           read.getWidth()!=64 || read.getHeight()!=64)
                            throw new java.io.IOException("World icon test failed");
                        log.println("[Xyo] World PNG round trip 64x64 passed");
                    }
                }
                Class<?> api=Class.forName("org.lwjgl.system.jni.JNINativeInterface");
                int version=(Integer)api.getMethod("GetVersion").invoke(null);
                log.println("[Xyo] LWJGL JNI version " + version);
                Class<?> glfw=Class.forName("org.lwjgl.glfw.GLFW");
                log.println("[Xyo] GLFW " + glfw.getMethod("glfwGetVersionString").invoke(null));
                String window=checkWindow();
                log.println(window);
                if(window.startsWith("[XYO-"))return window;
            }
            log.println("[Xyo] " + argv[1]);
            Thread.currentThread().setName("Render thread");
            HotSampler.begin(new File(argv[0]));
            Class<?> entry = Class.forName(argv[1], false, ClassLoader.getSystemClassLoader());
            log.println("[Xyo] Class loaded from " + entry.getProtectionDomain().getCodeSource().getLocation().getPath());
            try {
                entry.getMethod("main", String[].class).invoke(null, (Object) Arrays.copyOfRange(argv,2,argv.length));
                return "[XYO-J308] Minecraft đã kết thúc.";
            } catch (InvocationTargetException problem) {
                throw problem.getCause();
            }
        } catch (Throwable t) {
            Throwable cause=t;
            for(int n=0;n<12 && cause.getCause()!=null && cause.getCause()!=cause;n++)cause=cause.getCause();
            String msg=cause.toString();
            if(secret!=null && secret.length()>2) msg=msg.replace(secret,"[redacted]");
            String code=(cause instanceof ClassNotFoundException || cause instanceof NoClassDefFoundError)?"J304":
                        (cause instanceof UnsatisfiedLinkError)?"J305":"J306";
            String result="[XYO-"+code+"] "+msg;
            System.err.println(result);
            for(StackTraceElement frame:cause.getStackTrace())System.err.println("    "+frame);
            if (t!=cause) {
                System.err.println("[Xyo] " + t.getClass().getName());
                for(StackTraceElement frame:t.getStackTrace())System.err.println("    "+frame);
            }
            return result;
        }
    }
}
