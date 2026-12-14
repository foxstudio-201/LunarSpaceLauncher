package studio.xyo.launcher;

/** Entry points resolved only in Xyo's embedded JVM. */
public final class Arm64Math {
    private Arm64Math() {}
    // The client can run several simulation steps before presenting one frame.
    // Advance each sprite the same number of times, but only upload its final image.
    private static Thread renderer;
    private static int steps=1;
    private static boolean batching;
    private static Object pending;
    private static int px,py,frame;
    private static native void advance(Object sprite,int count);
    private static native void emit(Object texture,int x,int y,int frame);

    public static int tickWindow(int index,int due) {
        int count=Math.min(10,due);
        renderer=Thread.currentThread();
        steps=index>=count?1:index==count-1?count:0;
        return count;
    }

    public static void tickSprite(Object sprite) {
        int n=Thread.currentThread()==renderer?steps:1;
        if(n==0)return;
        if(n==1 || batching) {
            advance(sprite,1);
            return;
        }
        batching=true;
        try {
            advance(sprite,n);
            if(pending!=null)emit(pending,px,py,frame);
        } finally {
            pending=null;
            batching=false;
        }
    }

    public static void upload(Object texture,int x,int y,int index) {
        if(batching && Thread.currentThread()==renderer) {
            pending=texture;px=x;py=y;frame=index;
        } else emit(texture,x,y,index);
    }

    // Each vanilla sampler constructs one immutable set of octaves. Never
    // share mutable cache state across world generation workers. Cap retained
    // byte arrays at 128 x 64 layers and drop entries as a group when full.
    private static final ThreadLocal<java.util.IdentityHashMap<Object[],byte[]>> samples =
            new ThreadLocal<>();
    private static native byte[] packLayers(Object[] layers,Object amplitudes);
    private static native double sampleLayers(byte[] data,double frequency,double weight,
            double x,double y,double z,double scale,double limit,boolean flat);

    public static double perlin(Object[] layers,Object amplitudes,double frequency,double weight,
            double x,double y,double z,double scale,double limit,boolean flat) {
        java.util.IdentityHashMap<Object[],byte[]> cache=samples.get();
        if(cache==null) {
            cache=new java.util.IdentityHashMap<>(128);
            samples.set(cache);
        }
        byte[] data=cache.get(layers);
        if(data==null) {
            data=packLayers(layers,amplitudes);
            if(layers.length<=64) {
                if(cache.size()>=128)cache.clear();
                cache.put(layers,data);
            }
        }
        return sampleLayers(data,frequency,weight,x,y,z,scale,limit,flat);
    }

    public static native boolean overlap(double x0,double y0,double z0,double x1,double y1,double z1,
                                         double u0,double v0,double w0,double u1,double v1,double w1);
    public static native long climate(Object[] ranges,long[] coordinates);
    public static native double distance(long seed, int x, int y, int z, double dx, double dy, double dz);
    public static native double noise(byte[] permutation, double x, double y, double z,
                                      double scale, double limit);
}
