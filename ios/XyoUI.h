#import <UIKit/UIKit.h>

typedef struct { uint32_t page, release, bookmarks, reduced_motion; } XyoState;
typedef void (*XyoVisitor)(void *, uint32_t, uint32_t, const char *, const char *, const char *);
extern XyoState xyo_start(uint32_t release, uint32_t bookmarks, uint32_t reduced_motion);
extern XyoState xyo_activate(XyoState, uint32_t);
extern void xyo_render(XyoState, void *, XyoVisitor);
extern bool xyo_render_icon(const uint8_t *, size_t, uint32_t, uint8_t *, size_t);
UIImage *XyoIcon(NSString *name, CGFloat points, UITraitCollection *traits);

typedef NS_ENUM(NSUInteger, XyoKind) {
    XyoTab, XyoHeading, XyoHero, XyoSection, XyoRow, XyoPrimary, XyoDeveloper, XyoNote, XyoPanel
};

typedef NS_ENUM(uint32_t, XyoPage) {
    XyoPageHome = 0,
    XyoPageVersions = 1,
    XyoPageSettings = 2,
    XyoPageAccounts = 3,
    XyoPageBedrock = 4,
    XyoPageInstanceLog = 10,
    XyoPageInstanceMods = 11,
    XyoPageInstanceShaders = 12,
    XyoPageInstanceResourcepacks = 13,
    XyoPageInstanceSettings = 14
};

@interface XyoRail : UIView
@property(nonatomic, copy) void (^onSelect)(NSInteger);
- (void)beginTabs;
- (void)addTab:(NSInteger)action label:(NSString *)label symbol:(NSString *)symbol;
- (void)commitTabsSelecting:(NSInteger)action animated:(BOOL)animated;
- (NSArray<NSNumber *> *)tabActions;
@end

@interface XyoAccountMenu : UIView
@property(nonatomic, assign, readonly) BOOL isOpen;
@property(nonatomic, assign) BOOL reduceMotion;
@property(nonatomic, copy) void (^onAccounts)(void);
@property(nonatomic, copy) void (^onSettings)(void);
@property(nonatomic, copy) void (^onHelp)(void);
@property(nonatomic, copy) void (^onLogout)(void);
- (void)updateAccountName:(NSString *)name subtitle:(NSString *)subtitle provider:(NSString *)provider loggedIn:(BOOL)loggedIn;
- (void)openMenuFocusingIndex:(NSInteger)index;
- (void)closeMenuReturningFocus:(BOOL)returnFocus;
- (BOOL)handleKeyInput:(NSString *)input;
@end

@interface XyoInstanceDock : UIView
@property(nonatomic, assign) BOOL collapsed;
@property(nonatomic, assign) BOOL reduceMotion;
@property(nonatomic, copy) void (^onSelectInstance)(NSDictionary *instance);
@property(nonatomic, copy) void (^onCreateInstance)(void);
@property(nonatomic, copy) void (^onExpandRequest)(void);
- (void)reloadInstances:(NSArray<NSDictionary *> *)instances activeID:(NSString *)activeID;
- (void)setCollapsed:(BOOL)collapsed animated:(BOOL)animated;
@end

@interface XyoSplash : UIView
- (void)resume;
- (void)pause;
@end

// The exact same UI sources are linked into either the app or the framework.
static inline NSBundle *XyoResources(void) {
    return [NSBundle bundleForClass:XyoSplash.class];
}
static inline UIImage *XyoImage(NSString *path) {
    return [UIImage imageNamed:path inBundle:XyoResources() compatibleWithTraitCollection:nil];
}
