import java.io.BufferedOutputStream;
import java.io.DataOutputStream;
import java.io.FileOutputStream;
import java.util.Random;

/** Host-only differential test. No client classes or resources. */
final class TestKernels {
    private static double distance(long seed,int x,int y,int z,double dx,double dy,double dz) {
        long n=seed;
        for(int salt : new int[]{x,y,z,x,y,z}) n=KernelMath.next(n,salt);
        double[] d={dx,dy,dz};
        for (int i=0;i<3;i++) {
            d[i] += (Math.floorMod(n>>24,1024)/1024.0-0.5)*0.9;
            n=KernelMath.next(n,seed);
        }
        return d[2]*d[2]+d[1]*d[1]+d[0]*d[0];
    }
    private static double noise(byte[] p,double x,double y,double z,double scale,double ceiling) {
        int a=(int)Math.floor(x),b=(int)Math.floor(y),c=(int)Math.floor(z);
        x-=a; y-=b; z-=c;
        double t = y;
        if (scale!=0.0) {
            double cap=ceiling>=0?Math.min(ceiling,y):y;
            t-=Math.floor(cap/scale+(double)1e-7f)*scale;
        }
        double[] corner=new double[8];
        for(int i=0;i<8;++i) {
            int u=i&1,v=i>>1&1,w=i>>2;
            int h=p[(p[(p[(a+u)&255]+b+v)&255]+c+w)&255]&15;
            double first=h<8 ? x-u : t-v;
            double second=h<4 ? t-v : h==12 || h==14 ? x-u : z-w;
            // For 12/14 the order of the two axes is exchanged.
            corner[i]=((h&1)==0?first:-first)+((h&2)==0?second:-second);
        }
        int n=8;
        for(double axis : new double[]{x,y,z}){
            n/=2;
            for(int i=0;i<n;i++)corner[i]=KernelMath.mix(KernelMath.fade(axis),corner[2*i],corner[2*i+1]);
        }
        return corner[0];
    }
    public static void main(String[] args) throws Exception {
        Random r=new Random(1729);
        try(DataOutputStream out=new DataOutputStream(new BufferedOutputStream(new FileOutputStream(args[0])))){
            byte[] table=new byte[256];
            for(int i=0;i<256;i++)table[i]=(byte)i;
            for(int n=0;n<10000;n++) {
                int j=r.nextInt(256),k=r.nextInt(256);
                byte tmp=table[k];table[k]=table[j];table[j]=tmp;
                long seed=r.nextLong();
                int a=r.nextInt(), b=r.nextInt(), c=r.nextInt();
                double x=n%5==0?-n:r.nextDouble()*6e7-3e7;
                double y=n%7==0?0.0:r.nextDouble()*768-384;
                double z=n%11==0?0.25:r.nextDouble()*10-5;
                double scale=n%3==0?0:r.nextDouble()+0.0001,limit=n%4==0?-1:r.nextDouble();
                out.write(table);out.writeLong(seed);out.writeInt(a);out.writeInt(b);out.writeInt(c);
                for(double d : new double[]{x,y,z,scale,limit,noise(table,x,y,z,scale,limit),
                        distance(seed,a,b,c,x,y,z)})out.writeDouble(d);
            }
        }
    }
}
