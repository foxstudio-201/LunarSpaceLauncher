#import "Workspace.h"

static UIImage *Asset(NSString *name, CGFloat points, UITraitCollection *traits, BOOL original) {
    static NSCache<NSString *,UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache=[NSCache new]; cache.countLimit=96; });
    CGFloat scale=traits.displayScale>0 ? traits.displayScale : UIScreen.mainScreen.scale;
    uint32_t side=(uint32_t)ceil(points*scale);
    NSString *key=[NSString stringWithFormat:@"%@/%.2f/%u/%d",name,scale,side,original];
    UIImage *cached=[cache objectForKey:key];
    if (cached) return cached;
    if(original && ([name isEqual:@"offline"] || [name isEqual:@"vanilla"])) {
        UIImage *png=XyoImage([NSString stringWithFormat:@"launcher/%@.png",name]);
        if(!png)return nil;
        UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(points,points)];
        UIImage *small=[renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx){[png drawInRect:CGRectMake(0,0,points,points)];}];
        [cache setObject:small forKey:key];return small;
    }
    NSURL *url=[XyoResources() URLForResource:name withExtension:@"svg" subdirectory:original?@"launcher":@"icons"];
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
    UIImage *image=[[UIImage imageWithCGImage:bitmap scale:scale orientation:UIImageOrientationUp] imageWithRenderingMode:original?UIImageRenderingModeAlwaysOriginal:UIImageRenderingModeAlwaysTemplate];
    CGImageRelease(bitmap);
    [cache setObject:image forKey:key];
    return image;
}

UIImage *XyoIcon(NSString *name, CGFloat size, UITraitCollection *traits){return Asset(name,size,traits,NO);}
UIImage *XyoArtwork(NSString *name, CGFloat size, UITraitCollection *traits){return Asset(name,size,traits,YES);}
