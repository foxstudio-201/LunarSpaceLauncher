package studio.xyo.launcher;

// Host fixture for the original Java timing loop and the JNI upload boundary.
final class TestBatch {
    int ticks,updates,latest=-1;
    final int period;
    TestBatch(int period){this.period=period;}
    void step() {
        if(++ticks%period==0)Arm64Math.upload(this,period,period+1,ticks);
    }
    void submit(int x,int y,int frame) {
        if(x!=period || y!=x+1)throw new AssertionError("wrong texture");
        ++updates;
        latest=frame;
    }
    public static void main(String[] args) {
        TestBatch[] sprites={new TestBatch(1),new TestBatch(2),new TestBatch(5),new TestBatch(17)};
        int ticks=0;
        for(int due=-1;due<=23;due++) {
            for(TestBatch s:sprites)s.updates=0;
            for(int i=0;i<Arm64Math.tickWindow(i,due);i++) {
                for(TestBatch s:sprites)Arm64Math.tickSprite(s);
            }
            ticks+=Math.max(0,Math.min(10,due));
            for(TestBatch s:sprites){
                int want=ticks/s.period*s.period;
                if(s.ticks!=ticks || s.updates>1 || s.latest!=(want==0?-1:want))
                    throw new AssertionError("lost animation state for delta "+due);
            }
        }
        System.out.println("25 tick windows across four sprite periods passed");
    }
}
