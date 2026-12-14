package probe;

import java.io.File;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Arrays;
import java.util.UUID;
import studio.xyo.launcher.XyoEntry;

/** Tests only argument forwarding and error redaction. No network, credentials or game launch. */
public final class TestAccountEntry {
    private static String[] received;
    private static boolean fail;

    public static final class Target {
        public static void main(String[] argv) {
            received=argv.clone();
            if(fail)throw new IllegalArgumentException("fixture "+argv[5]);
        }
    }

    public static void main(String[] args) throws Exception {
        File dir=new File(args[0]), log=new File(dir,"logs/java-console.log");
        if(!log.getParentFile().isDirectory() && !log.getParentFile().mkdirs())throw new AssertionError();
        PrintStream stdout=System.out, stderr=System.err;
        for(int i=0;i<5;i++) {
            boolean demo=i==0 || i==2;
            boolean local=i==4;
            fail=i==3;
            String fixture=demo || local?"0":"fixture-"+UUID.randomUUID();
            String[] expected={"--username","Check"+i,"--uuid",UUID.randomUUID().toString().replace("-",""),
                    "--accessToken",fixture,"--userType",demo || local?"legacy":"msa"};
            if(demo) {
                expected=Arrays.copyOf(expected,expected.length+1);
                expected[expected.length-1]="--demo";
            }
            String[] input=new String[expected.length+2];
            input[0]=dir.getAbsolutePath();
            input[1]=Target.class.getName();
            System.arraycopy(expected,0,input,2,expected.length);
            received=null;
            String status;
            try {
                status=XyoEntry.start(input);
            } finally {
                if(System.out!=stdout)System.out.close();
                System.setOut(stdout);
                System.setErr(stderr);
            }
            if(!Arrays.equals(expected,received))throw new AssertionError("Wrong profile or launch arguments");
            if(!status.startsWith(fail?"[XYO-J306]":"[XYO-J308]"))throw new AssertionError("Unexpected exit");
            String text=new String(Files.readAllBytes(log.toPath()),StandardCharsets.UTF_8);
            if(!demo && !local && (text.contains(fixture) || status.contains(fixture)))throw new AssertionError("Leaked fixture");
            if(fail && !status.contains("[redacted]"))throw new AssertionError("Missing redaction");
        }
        stdout.println("Five synthetic handoffs through packaged XyoEntry passed");
    }
}
