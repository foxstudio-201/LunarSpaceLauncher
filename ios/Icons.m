#import "XyoUI.h"

UIImage *XyoIcon(NSString *name, CGFloat points, UITraitCollection *traits) {
    static NSCache<NSString *,UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache=[NSCache new]; cache.countLimit=96; });
    CGFloat scale=traits.displayScale>0 ? traits.displayScale : UIScreen.mainScreen.scale;
    uint32_t side=(uint32_t)ceil(points*scale);
    NSString *key=[NSString stringWithFormat:@"%@/%.2f/%u",name,scale,side];
    UIImage *cached=[cache objectForKey:key];
    if (cached) return cached;
    NSURL *url=[NSBundle.mainBundle URLForResource:name withExtension:@"svg" subdirectory:@"icons"];
    if (!url) return nil;
    NSData *svg=[NSData dataWithContentsOfURL:url];
    NSMutableData *pixels=[NSMutableData dataWithLength:side*side*4];
    if (!xyo_render_icon(svg.bytes,svg.length,side,pixels.mutableBytes,pixels.length)) return nil;
    CGDataProviderRef data=CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGColorSpaceRef color=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGImageRef bitmap=CGImageCreate(side,side,8,32,side*4,color,kCGBitmapByteOrder32Big|kCGImageAlphaPremultipliedLast,data,NULL,false,kCGRenderingIntentDefault);
    CGColorSpaceRelease(color); CGDataProviderRelease(data);
    if (!bitmap) return nil;
    // Template rendering recolors the paths while preserving their two alpha levels.
    UIImage *image=[[UIImage imageWithCGImage:bitmap scale:scale orientation:UIImageOrientationUp] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    CGImageRelease(bitmap);
    [cache setObject:image forKey:key];
    return image;
}
