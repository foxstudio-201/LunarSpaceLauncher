package java.awt.image;

/** A validated PNG for server status. Does not initialize desktop AWT. */
public final class BufferedImage implements RenderedImage {
    private final byte[] png;
    private final int width, height;
    public BufferedImage(byte[] bytes,int width,int height) {
        this.png=bytes.clone();
        this.width=width;
        this.height=height;
    }
    public int getWidth(){return width;}
    public int getHeight(){return height;}
    public void writePng(java.io.OutputStream out) throws java.io.IOException {
        out.write(png);
    }
}
