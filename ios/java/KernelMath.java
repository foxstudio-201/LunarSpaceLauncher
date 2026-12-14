// Xyo's primitive math kernels, compiled ahead of time. No Minecraft classes required.
final class KernelMath {
    static double fade(double t) {
        return t*t*t*(t*(t*6.0-15.0)+10.0);
    }
    static double mix(double weight,double a,double b) {
        return a+weight*(b-a);
    }
    static long next(long state,long salt) {
        return state*(state*6364136223846793005L+1442695040888963407L)+salt;
    }
    static double offset(long state) {
        // Lower 10 bits after a 24-bit shift are floorMod(shifted,1024).
        return (((state>>>24)&1023L)/1024.0-0.5)*0.9;
    }
    static double distance(long seed,int x,int y,int z,double dx,double dy,double dz) {
        long first=next(next(next(seed,x),y),z);
        long a=next(next(next(first,x),y),z);
        long b=next(a,seed);
        long c=next(b,seed);
        double u=dx+offset(a), v=dy+offset(b), w=dz+offset(c);
        return w*w+v*v+u*u;
    }
}
