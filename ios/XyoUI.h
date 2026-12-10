#import <UIKit/UIKit.h>

typedef struct { uint32_t page, release, bookmarks, reduced_motion; } XyoState;
typedef void (*XyoVisitor)(void *, uint32_t, uint32_t, const char *, const char *, const char *);
extern XyoState xyo_start(uint32_t release, uint32_t bookmarks, uint32_t reduced_motion);
extern XyoState xyo_activate(XyoState, uint32_t);
extern void xyo_render(XyoState, void *, XyoVisitor);
extern bool xyo_render_icon(const uint8_t *, size_t, uint32_t, uint8_t *, size_t);
UIImage *XyoIcon(NSString *name, CGFloat points, UITraitCollection *traits);

typedef NS_ENUM(NSUInteger, XyoKind) {
    XyoTab, XyoHeading, XyoHero, XyoSection, XyoRow, XyoPrimary, XyoDeveloper, XyoNote
};

@interface XyoRail : UIView
@property(nonatomic, copy) void (^onSelect)(NSInteger);
- (void)addTab:(NSInteger)index label:(NSString *)label symbol:(NSString *)symbol;
- (void)selectTab:(NSInteger)index animated:(BOOL)animated;
@end

@interface XyoSplash : UIView
- (void)resume;
- (void)pause;
@end
