package probe;

import java.io.BufferedOutputStream;
import java.io.DataOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.lang.reflect.Method;
import java.util.Random;

/** Host-only comparison against the user's pinned client in a fresh JVM per mode. */
public final class TestPerlin {
    private static native void install(boolean batch);
    public static void main(String[] args) throws Exception {
        String mode=args[0];
        if(!mode.equals("vanilla")) {
            if(!mode.equals("single") && !mode.equals("batch"))throw new IllegalArgumentException(mode);
            System.load(new File("libxyo-test.so").getAbsolutePath());
            install(mode.equals("batch"));
        }
        Class<?> rng=Class.forName("ayw"), type=Class.forName("eoi");
        Method seeded=rng.getMethod("a",long.class);
        Method factory=type.getMethod("a",rng,int.class,double.class,double[].class);
        Method sample=type.getMethod("a",double.class,double.class,double.class,
                double.class,double.class,boolean.class);
        // Force cache eviction and revisit the first sampler after eviction.
        Object[] fields=new Object[133];
        for(int i=0;i<fields.length-1;i++) {
            double[] tail=new double[i%13];
            for(int j=0;j<tail.length;j++)tail[j]=(j+i)%4==0?0.0:(i%2==0?1:-1)*(j+1)*0.125;
            fields[i]=factory.invoke(null,seeded.invoke(null,4321L+i),-tail.length,1.0,tail);
        }
        fields[fields.length-1]=fields[0];
        double[] edges={0,-0.0,0.5,-1,16777216,16777215.999999998,-16777216,
                -16777216.000000004,33554432,-33554432,29999984,-29999984};
        Random r=new Random(28671);
        int count=Integer.parseInt(args[1]);
        long start=System.nanoTime();
        try(DataOutputStream out=new DataOutputStream(new BufferedOutputStream(
                new FileOutputStream(mode+".bin")))) {
            for(Object field:fields) {
                for(int i=0;i<count;i++) {
                    double x=i<edges.length?edges[i]:(r.nextDouble()-0.5)*60000000;
                    double y=r.nextDouble()*600-128;
                    double z=i<edges.length?-x:(r.nextDouble()-0.5)*60000000;
                    double scale=(i&2)==0?0:0.25;
                    double limit=(i&4)==0?-1:0.125;
                    double result=(Double)sample.invoke(field,x,y,z,scale,limit,(i&1)!=0);
                    if(!Double.isFinite(result))throw new AssertionError("nonfinite");
                    out.writeLong(Double.doubleToRawLongBits(result));
                }
            }
        }
        System.out.println(mode+" samples="+(count*fields.length)+" elapsed_ms="+
                ((System.nanoTime()-start)/1000000));
    }
}
