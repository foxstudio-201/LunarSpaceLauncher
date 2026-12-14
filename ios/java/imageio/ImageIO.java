package javax.imageio;

import java.awt.image.BufferedImage;
import java.awt.image.RenderedImage;
import java.io.*;
import java.net.URL;

/** Headless PNG input/output used by Minecraft 1.21.1 for its server icon.
 * iOS ImageIO decodes and re-encodes the icon. No native desktop AWT library.
 */
public final class ImageIO {
    private static final int MAX_BYTES=1024*1024;
    private static native byte[] iconPng(byte[] input);
    private ImageIO(){}
    public static BufferedImage read(File file) throws IOException {
        try (InputStream in=new FileInputStream(file)) { return read(in); }
    }
    public static BufferedImage read(InputStream in) throws IOException {
        ByteArrayOutputStream buffer=new ByteArrayOutputStream();
        byte[] bytes=new byte[4096];
        for(int n;(n=in.read(bytes))!=-1;){
            if(buffer.size()+n>MAX_BYTES)throw new IOException("Image exceeds 1 MiB");
            buffer.write(bytes,0,n);
        }
        byte[] png=iconPng(buffer.toByteArray());
        if(png==null)throw new IOException("Invalid PNG server icon (expected 64 x 64)");
        return new BufferedImage(png,64,64);
    }
    public static boolean write(RenderedImage image,String format,OutputStream out) throws IOException {
        if(!"png".equalsIgnoreCase(format) || !(image instanceof BufferedImage))return false;
        ((BufferedImage)image).writePng(out);
        return true;
    }
}
