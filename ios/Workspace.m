#ifdef XYO_JAVA
#import <UIKit/UIKit.h>
extern void XyoManageLayouts(UIViewController *host);
#import "java/JavaVM.h"
#import "java/JavaAssets.h"
#endif
#import "Workspace.h"
#import <os/proc.h>
#import <QuickLook/QuickLook.h>

static NSUserDefaults *Prefs(void){return NSUserDefaults.standardUserDefaults;}
static NSFileManager *Files(void){return NSFileManager.defaultManager;}
static NSURL *Docs(void){return [Files() URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;}
static NSURL *InstanceRoot(void){return [Docs() URLByAppendingPathComponent:@"Instances" isDirectory:YES];}
static NSString *Clean(NSString *s){return [[XyoText(s) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] precomposedStringWithCanonicalMapping];}
static BOOL ValidComponent(NSString *s){
    return s.length && ![s hasPrefix:@"."] && [s lengthOfBytesUsingEncoding:NSUTF8StringEncoding]<=120 &&
      [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\:"]].location==NSNotFound &&
      [s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;
}
static NSString *AvailableName(NSString *base,NSArray<NSString *> *taken){
    if(!ValidComponent(base)) return nil;
    NSLocale *locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; NSMutableSet *used=[NSMutableSet set];
    for(NSString *s in taken)[used addObject:[s.precomposedStringWithCanonicalMapping lowercaseStringWithLocale:locale]];
    for(NSUInteger n=0;;n++){NSString *name=n?[NSString stringWithFormat:@"%@-(%lu)",base,(unsigned long)n]:base;
        if(![used containsObject:[name lowercaseStringWithLocale:locale]])return name;}
}
static NSString *ResourceName(void){NSString *s=[Prefs() stringForKey:@"resourceFolder"];return ValidComponent(s)?s:@"Resources";}
static NSInteger DeviceRAM(void){return (NSInteger)(NSProcessInfo.processInfo.physicalMemory/(1024*1024));}
static NSInteger MaxRAM(void){
    static NSInteger limit;static dispatch_once_t once;
    dispatch_once(&once,^{
        // Leave memory for UIKit, the native VM, sound, driver, textures and iOS.
        NSInteger available=(NSInteger)(os_proc_available_memory()/(1024*1024));
        NSInteger budget=MIN(DeviceRAM()*2/3,available>0?available*7/10:DeviceRAM()/2);
        limit=MAX(256,budget/64*64);
    });
    return limit;
}
static NSInteger DefaultRAM(void){NSInteger value=[Prefs() integerForKey:@"defaultRAM"];return MIN(MaxRAM(),value>=256?value:1024);}
static NSInteger SelectedRAM(UISlider *s){return MIN(MaxRAM(),MAX(256,lroundf(s.value/64.0f)*64));}
static UISlider *RAMSlider(UIStackView *stack,NSString *name,NSInteger initial){
    UILabel *caption=XyoLabel(@"",YES);caption.font=[UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightSemibold];
    UISlider *slider=[UISlider new];slider.minimumValue=256;slider.maximumValue=MaxRAM();
    slider.minimumTrackTintColor=[UIColor colorWithRed:.53 green:.87 blue:.82 alpha:1];
    slider.value=initial;slider.accessibilityLabel=name;
    void (^update)(UISlider *)=^(UISlider *control){
        NSInteger mb=SelectedRAM(control);control.value=mb;
        NSString *value=[NSString stringWithFormat:@"%ld MB",(long)mb];
        caption.text=[NSString stringWithFormat:@"%@  ·  %@",name,value];control.accessibilityValue=value;
    };
    update(slider);
    [slider addAction:[UIAction actionWithHandler:^(UIAction *action){update(action.sender);}] forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:caption];[stack addArrangedSubview:slider];
    [stack addArrangedSubview:XyoLabel([NSString stringWithFormat:@"256 – %ld MB  ·  Máy có %.1f GB RAM. Đã chừa bộ nhớ cho iOS và đồ họa.",(long)MaxRAM(),DeviceRAM()/1024.0],NO)];
    return slider;
}
static NSString *Provider(NSString *kind){return @{@"offline":@"Offline",@"microsoft":@"Microsoft Account",@"elyby":@"Ely.by"}[kind]?:kind;}
static NSDictionary *ReadInstance(NSURL *dir){
    NSNumber *sym=nil;[dir getResourceValue:&sym forKey:NSURLIsSymbolicLinkKey error:nil];if(sym.boolValue)return nil;
    NSURL *url=[dir URLByAppendingPathComponent:@"instance.json"]; NSData *data=[NSData dataWithContentsOfURL:url];
    id row=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
    if(![row isKindOfClass:NSDictionary.class] || ![row[@"id"] isKindOfClass:NSString.class] || !XyoText(row[@"version"]).length)return nil;
    NSMutableDictionary *v=[row mutableCopy];v[@"name"]=dir.lastPathComponent;return v;
}
static NSArray *Instances(void){
    NSMutableArray *rows=[NSMutableArray array];for(NSURL *dir in [Files() contentsOfDirectoryAtURL:InstanceRoot() includingPropertiesForKeys:@[NSURLIsSymbolicLinkKey] options:NSDirectoryEnumerationSkipsHiddenFiles error:nil]){
        NSDictionary *v=ReadInstance(dir);if(v)[rows addObject:v];
    }
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [b[@"created"] compare:a[@"created"]];}];return rows;
}
static BOOL WriteRecord(NSDictionary *record,NSURL *directory,NSError **err){
    NSData *data=[NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:err];
    return data && [data writeToURL:[directory URLByAppendingPathComponent:@"instance.json"] options:NSDataWritingAtomic error:err];
}

@interface XyoForm : UIViewController
@property(nonatomic,strong) UIStackView *fields;
@end
@implementation XyoForm
- (void)loadView{
    [super loadView];self.view.backgroundColor=UIColor.systemBackgroundColor;UIScrollView *scroll=[UIScrollView new];scroll.translatesAutoresizingMaskIntoConstraints=NO;
    scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeInteractive;[self.view addSubview:scroll];
    _fields=[UIStackView new];_fields.axis=UILayoutConstraintAxisVertical;_fields.spacing=10;_fields.translatesAutoresizingMaskIntoConstraints=NO;[scroll addSubview:_fields];
    UILayoutGuide *safe=self.view.safeAreaLayoutGuide,*guide=scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],[scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],[scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],[scroll.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor],
      [_fields.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-36],[_fields.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:18],[_fields.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-18],[_fields.topAnchor constraintEqualToAnchor:guide.topAnchor constant:12],[_fields.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor constant:-18]]];
}
@end

@interface XyoCenteredCard : UIViewController
@property(nonatomic,strong,readonly) UIView *card;
- (void)dismissModal;
@end
@implementation XyoCenteredCard
- (void)loadView{
    [super loadView];
    self.view.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:0.60];
    self.view.accessibilityViewIsModal=YES;

    UIControl *backdrop=[UIControl new];
    backdrop.translatesAutoresizingMaskIntoConstraints=NO;
    [backdrop addTarget:self action:@selector(dismissModal) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:backdrop];

    UIView *card=_card=[UIView new];
    card.backgroundColor=UIColor.secondarySystemBackgroundColor;
    card.layer.cornerRadius=18;
    card.layer.cornerCurve=kCACornerCurveContinuous;
    card.layer.borderWidth=1;
    card.layer.borderColor=[UIColor colorWithWhite:1 alpha:0.10].CGColor;
    card.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:card];

    UILayoutGuide *safe=self.view.safeAreaLayoutGuide;
    UILayoutGuide *available=[UILayoutGuide new];
    [self.view addLayoutGuide:available];
    NSLayoutConstraint *bottom=[available.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor];
    bottom.priority=UILayoutPriorityDefaultHigh;
    CGFloat width=self.preferredContentSize.width>0 ? self.preferredContentSize.width : 420;
    NSLayoutConstraint *cardW=[card.widthAnchor constraintEqualToConstant:width];
    cardW.priority=999;
    [NSLayoutConstraint activateConstraints:@[
        [backdrop.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [backdrop.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [available.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [available.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [available.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [available.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor],
        [available.bottomAnchor constraintLessThanOrEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor],bottom,
        cardW,[card.widthAnchor constraintLessThanOrEqualToAnchor:safe.widthAnchor constant:-28],
        [card.heightAnchor constraintEqualToAnchor:available.heightAnchor multiplier:0.86],
        [card.centerXAnchor constraintEqualToAnchor:available.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:available.centerYAnchor]
    ]];
}
- (void)dismissModal {[self dismissViewControllerAnimated:YES completion:nil];}
- (BOOL)accessibilityPerformEscape {[self dismissModal];return YES;}
@end

@interface XyoModalCard : XyoCenteredCard
@property(nonatomic,strong) UIStackView *fields;
@end
@implementation XyoModalCard
- (void)loadView {
    [super loadView];
    UIView *card=self.card;
    UIScrollView *scroll=[UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints=NO;
    scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeInteractive;
    scroll.showsVerticalScrollIndicator=NO;
    [card addSubview:scroll];

    _fields=[UIStackView new];
    _fields.axis=UILayoutConstraintAxisVertical;
    _fields.spacing=9;
    _fields.translatesAutoresizingMaskIntoConstraints=NO;
    [scroll addSubview:_fields];

    UILayoutGuide *guide=scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [scroll.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [scroll.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [scroll.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],

        [_fields.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor],
        [_fields.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
        [_fields.topAnchor constraintEqualToAnchor:guide.topAnchor],
        [_fields.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor],
        [_fields.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor]
    ]];
}
@end

@interface XyoNavigationCard : XyoCenteredCard
@property(nonatomic,strong) UINavigationController *pages;
@property(nonatomic,copy) XyoAction cancel;
@end
@implementation XyoNavigationCard
- (void)viewDidLoad {
    [super viewDidLoad];
    self.card.clipsToBounds=YES;
    [self addChildViewController:self.pages];
    UIView *page=self.pages.view;
    page.translatesAutoresizingMaskIntoConstraints=NO;
    [self.card addSubview:page];
    [NSLayoutConstraint activateConstraints:@[
        [page.leadingAnchor constraintEqualToAnchor:self.card.leadingAnchor],
        [page.trailingAnchor constraintEqualToAnchor:self.card.trailingAnchor],
        [page.topAnchor constraintEqualToAnchor:self.card.topAnchor],
        [page.bottomAnchor constraintEqualToAnchor:self.card.bottomAnchor]
    ]];
    [self.pages didMoveToParentViewController:self];
}
- (void)dismissModal {
    if (self.cancel) self.cancel();
    else [super dismissModal];
}
@end

void XyoPresentNavigationCard(UIViewController *host, UIViewController *root, CGFloat width, XyoAction cancel) {
    UINavigationController *existing=host.navigationController;
    if ([existing.parentViewController isKindOfClass:XyoNavigationCard.class]) {
        [host.view endEditing:YES];
        [existing pushViewController:root animated:NO];
        return;
    }
    XyoNavigationCard *panel=[XyoNavigationCard new];
    panel.pages=[[UINavigationController alloc] initWithRootViewController:root];
    panel.preferredContentSize=CGSizeMake(width,0);
    panel.cancel=cancel;
    panel.modalPresentationStyle=UIModalPresentationOverFullScreen;
    panel.modalTransitionStyle=UIModalTransitionStyleCrossDissolve;
    [host presentViewController:panel animated:!UIAccessibilityIsReduceMotionEnabled() && ![Prefs() boolForKey:@"reduceMotion"] completion:nil];
}
static UITextField *Field(UIStackView *stack,NSString *label,NSString *value){
    [stack addArrangedSubview:XyoLabel(label,YES)];UITextField *f=[UITextField new];f.borderStyle=UITextBorderStyleRoundedRect;f.text=value;f.accessibilityLabel=label;f.clearButtonMode=UITextFieldViewModeWhileEditing;
    f.autocorrectionType=UITextAutocorrectionTypeNo;f.autocapitalizationType=UITextAutocapitalizationTypeNone;
    [f.heightAnchor constraintGreaterThanOrEqualToConstant:42].active=YES;[stack addArrangedSubview:f];return f;
}

@interface FolderBrowser : UITableViewController <QLPreviewControllerDataSource>
@property(nonatomic,strong) NSURL *folder,*preview;
@end
@implementation FolderBrowser { NSArray<NSURL *> *_items; }
- (void)viewDidLoad{
    [super viewDidLoad];self.title=self.folder.lastPathComponent;
    NSError *error=nil;_items=[[Files() contentsOfDirectoryAtURL:self.folder includingPropertiesForKeys:@[NSURLIsDirectoryKey,NSURLIsSymbolicLinkKey] options:NSDirectoryEnumerationSkipsHiddenFiles error:&error] sortedArrayUsingComparator:^NSComparisonResult(NSURL *a,NSURL *b){return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];}];
    if(!_items.count)self.tableView.tableHeaderView=XyoLabel(error.localizedDescription?:@"Thư mục trống",NO);
    if (self.navigationController.viewControllers.firstObject==self)
        self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Đóng" style:UIBarButtonItemStyleDone target:self action:@selector(close)];
}
- (void)close{[self dismissViewControllerAnimated:YES completion:nil];}
- (NSInteger)tableView:(UITableView *)v numberOfRowsInSection:(NSInteger)s{return _items.count;}
- (UITableViewCell *)tableView:(UITableView *)v cellForRowAtIndexPath:(NSIndexPath *)p{
    UITableViewCell *c=[v dequeueReusableCellWithIdentifier:@"file"]?:[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"file"];
    c.textLabel.text=_items[p.row].lastPathComponent;return c;
}
- (void)tableView:(UITableView *)v didSelectRowAtIndexPath:(NSIndexPath *)p{
    NSURL *url=_items[p.row];NSNumber *dir=nil,*link=nil;[url getResourceValue:&dir forKey:NSURLIsDirectoryKey error:nil];[url getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil];
    if(link.boolValue)return;
    if(dir.boolValue){FolderBrowser *child=[FolderBrowser new];child.folder=url;[self.navigationController pushViewController:child animated:YES];}
    else if([QLPreviewController canPreviewItem:url]){self.preview=url;QLPreviewController *q=[QLPreviewController new];q.dataSource=self;[self.navigationController pushViewController:q animated:YES];}
}
- (NSInteger)numberOfPreviewItemsInPreviewController:(QLPreviewController *)c{return 1;}
- (id<QLPreviewItem>)previewController:(QLPreviewController *)c previewItemAtIndex:(NSInteger)i{return self.preview;}
@end
static void OpenFolder(UIViewController *host,NSURL *url){
    NSError *err=nil;if(![Files() createDirectoryAtURL:url withIntermediateDirectories:YES attributes:nil error:&err]){XyoMessage(host,@"Thư mục",err.localizedDescription);return;}
    FolderBrowser *f=[FolderBrowser new];f.folder=url;
    XyoPresentNavigationCard(host,f,520,nil);
}

@interface AccountPicker : UIViewController
@property(nonatomic,copy) void (^choice)(NSString *);
@end
@implementation AccountPicker
- (void)viewDidLoad{
    [super viewDidLoad];self.view.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.60];self.view.accessibilityViewIsModal=YES;
    UIStackView *s=[UIStackView new];s.axis=UILayoutConstraintAxisVertical;s.spacing=7;s.layoutMargins=UIEdgeInsetsMake(12,16,12,16);s.layoutMarginsRelativeArrangement=YES;
    s.backgroundColor=UIColor.secondarySystemBackgroundColor;s.layer.cornerRadius=18;s.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:s];
    NSLayoutConstraint *w=[s.widthAnchor constraintEqualToConstant:330];w.priority=999;
    [NSLayoutConstraint activateConstraints:@[w,[s.widthAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.widthAnchor constant:-20],[s.centerXAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerXAnchor],[s.centerYAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerYAnchor]]];
    [s addArrangedSubview:XyoLabel(@"Thêm tài khoản",YES)]; __weak AccountPicker *weak=self;
    for(NSString *key in @[@"offline",@"microsoft",@"elyby"]){
        [s addArrangedSubview:XyoButton(Provider(key),nil,XyoArtwork(key,26,self.traitCollection),^{AccountPicker *v=weak;void (^chosen)(NSString *)=v.choice;[v dismissViewControllerAnimated:YES completion:^{if(chosen)chosen(key);}];})];
    }
    [s addArrangedSubview:XyoButton(@"Hủy",nil,nil,^{[weak dismissViewControllerAnimated:YES completion:nil];})];
}
@end

@implementation XyoWorkspace {
    BOOL _signingIn;
    NSURL *_folderRoot,*_subfolder;
    NSTimer *_logTimer;
    NSString *_consoleID;
    NSDictionary<NSString *,NSDictionary *> *_consoleStart;
#ifdef XYO_JAVA
    XyoJavaAssets *_downloader;
    NSString *_runID,*_lastStatus,*_stage;
    NSDictionary *_pendingDeletion,*_nextInstance;
    NSURL *_runLogs;
    BOOL _playAfterDownload;
    XyoPlayMode _playMode;
    NSString *_playAccountKey;
    int _bucket;
    BOOL _javaRunning;
#endif
}
- (instancetype)init {
    if((self=[super init])){
        (void)MaxRAM();
#ifdef XYO_JAVA
        // A previous launch can leave a marker after iOS ends the process.
        // Historical logs remain on disk and are never replayed on startup.
        [Prefs() removeObjectForKey:@"javaLaunchInFlight"];
#endif
    }
    return self;
}
- (NSArray<NSDictionary *> *)allInstances{return Instances();}
- (NSArray *)accounts{return [Prefs() arrayForKey:@"playerAccounts"]?:@[];}
- (NSString *)providerName:(NSString *)kind{return Provider(kind);}
- (NSDictionary *)account {
    NSString *wanted=[Prefs() stringForKey:@"activePlayer"];
    for(NSDictionary *a in self.accounts)if([a[@"key"] isEqual:wanted])return a;
    return nil;
}
- (NSString *)playProfileLabel {
    NSDictionary *a=self.account;
    if(!a)return @"Khách";
    return [NSString stringWithFormat:@"%@ · %@",a[@"name"],Provider(a[@"type"])];
}
- (NSString *)playTitle {
    return self.account || [Prefs() stringForKey:@"activePlayer"].length?@"Chơi":@"Chơi demo";
}
- (void)logoutActiveAccount {
    NSDictionary *active=self.account;
    if(!active) return;
    [Prefs() removeObjectForKey:@"activePlayer"];
    if(self.refresh) self.refresh();
}
- (void)showHelp {
    NSString *info=@"Xyo Launcher · Minecraft Java Edition trên iOS\n\n• Chọn một instance ở thanh ngang góc dưới phải để mở Log, Mod, Shader, Resourcepack và Cài đặt instance.\n• Chọn biểu tượng xếp lớp trên Trang chủ để xem danh sách, mở hoặc xóa instance.\n• Nhấn ảnh đại diện góc trên phải để quản lý tài khoản và cài đặt.";
    XyoMessage(self.host,@"Trợ giúp",info);
}
- (NSDictionary *)homeInstance {
    NSArray *all=Instances();NSDictionary *best=nil;double last=0;
    for(NSDictionary *row in all){
        if([row[@"id"] isEqual:[Prefs() stringForKey:@"preferredInstance"]])return row;
        double date=MAX([row[@"created"] doubleValue],[row[@"lastPlayed"] doubleValue]);
        if(!best || date>last){best=row;last=date;}
    }return best;
}
- (NSDictionary *)currentInstance {
    NSArray *all=Instances();
    if(self.selectedInstance[@"id"]){
        for(NSDictionary *row in all)if([row[@"id"] isEqual:self.selectedInstance[@"id"]]){self.selectedInstance=row;return row;}
    }
    return self.homeInstance;
}
- (BOOL)recordSuccessfulPlay:(NSString *)instanceID {
    for(NSDictionary *row in Instances())if([row[@"id"] isEqual:instanceID]){
        NSMutableDictionary *updated=row.mutableCopy;NSNumber *now=@(NSDate.date.timeIntervalSince1970);
        updated[@"lastPlayed"]=now;
        NSMutableArray *history=[row[@"history"] mutableCopy]?:[NSMutableArray array];
        [history addObject:@{@"at":now,@"account":self.account[@"key"]?:@"",@"version":row[@"version"]}];
        updated[@"history"]=history;
        BOOL saved=WriteRecord(updated,[InstanceRoot() URLByAppendingPathComponent:row[@"name"]],nil);
        if(saved)[Prefs() setObject:instanceID forKey:@"preferredInstance"];return saved;
    }return NO;
}
- (void)add:(UIStackView *)s title:(NSString *)t detail:(NSString *)d icon:(UIImage *)icon action:(XyoAction)a{
    [s addArrangedSubview:XyoButton(t,d,icon,a)];
}
- (void)populateInstanceFolder:(NSString *)subName label:(NSString *)label emptyNote:(NSString *)emptyNote icon:(NSString *)iconName instance:(NSDictionary *)inst stack:(UIStackView *)s {
    NSURL *root=[[InstanceRoot() URLByAppendingPathComponent:inst[@"name"] isDirectory:YES] URLByAppendingPathComponent:subName isDirectory:YES];
    NSError *error=nil;
    [Files() createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:&error];
    if(![_folderRoot isEqual:root]){_folderRoot=root;_subfolder=root;}
    if(![Files() fileExistsAtPath:_subfolder.path])_subfolder=root;
    NSURL *folder=_subfolder;
    NSArray<NSURL *> *items=[[Files() contentsOfDirectoryAtURL:folder includingPropertiesForKeys:@[NSURLIsDirectoryKey,NSURLIsSymbolicLinkKey,NSURLFileSizeKey] options:NSDirectoryEnumerationSkipsHiddenFiles error:&error] sortedArrayUsingComparator:^NSComparisonResult(NSURL *a,NSURL *b){return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];}];
    __weak XyoWorkspace *weak=self;
    NSString *path=[folder.path substringFromIndex:Docs().path.length+1];
    UILabel *summary=XyoLabel([NSString stringWithFormat:@"%@   ·   %lu mục",path,(unsigned long)items.count],NO);
    summary.font=[UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];[s addArrangedSubview:summary];
    if(![folder isEqual:root]){
        [self add:s title:@"Quay lại" detail:nil icon:nil action:^{
            XyoWorkspace *w=weak;if(!w)return;w->_subfolder=folder.URLByDeletingLastPathComponent;if(w.refresh)w.refresh();
        }];
    }
    if(error){[s addArrangedSubview:XyoLabel([@"[XYO-F101] " stringByAppendingString:error.localizedDescription],NO)];return;}
    if(!items.count)[s addArrangedSubview:XyoLabel(emptyNote,NO)];
    for(NSURL *item in items){
        NSDictionary *v=[item resourceValuesForKeys:@[NSURLIsDirectoryKey,NSURLIsSymbolicLinkKey,NSURLFileSizeKey] error:nil];
        if(!v || [v[NSURLIsSymbolicLinkKey] boolValue])continue;
        if([v[NSURLIsDirectoryKey] boolValue]){
            [self add:s title:item.lastPathComponent detail:@"Thư mục" icon:XyoIcon(iconName,20,self.host.traitCollection) action:^{
                XyoWorkspace *w=weak;if(!w)return;w->_subfolder=item;if(w.refresh)w.refresh();
            }];
        } else {
            NSString *size=[NSByteCountFormatter stringFromByteCount:[v[NSURLFileSizeKey] longLongValue] countStyle:NSByteCountFormatterCountStyleFile];
            UILabel *name=XyoLabel(item.lastPathComponent,NO);name.lineBreakMode=NSLineBreakByTruncatingMiddle;name.numberOfLines=1;
            UILabel *info=XyoLabel(size,NO);[info setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            UIImageView *icon=[[UIImageView alloc] initWithImage:XyoIcon(iconName,21,self.host.traitCollection)];
            UIStackView *line=[[UIStackView alloc] initWithArrangedSubviews:@[icon,name,info]];
            line.spacing=12;line.alignment=UIStackViewAlignmentCenter;
            line.layoutMargins=UIEdgeInsetsMake(12,12,12,14);line.layoutMarginsRelativeArrangement=YES;
            line.backgroundColor=[UIColor.whiteColor colorWithAlphaComponent:.075];line.layer.cornerRadius=12;
            [s addArrangedSubview:line];
        }
    }
    [self add:s title:@"Làm mới" detail:nil icon:nil action:^{if(weak.refresh)weak.refresh();}];
}
static NSArray<NSString *> *ConsoleNames(void){return @[@"xyo.log",@"java-console.log",@"latest.log"];}
- (void)beginConsole:(NSDictionary *)instance {
    NSURL *dir=[[InstanceRoot() URLByAppendingPathComponent:instance[@"name"]] URLByAppendingPathComponent:@"logs"];
    NSMutableDictionary *start=[NSMutableDictionary dictionary];
    for(NSString *name in ConsoleNames()){
        NSDictionary *info=[Files() attributesOfItemAtPath:[dir URLByAppendingPathComponent:name].path error:nil];
        if(info)start[name]=info;
    }
    _consoleStart=start.copy;_consoleID=instance[@"id"];
}
static NSString *LastLines(NSURL *url,unsigned long long first) {
    NSFileHandle *h=[NSFileHandle fileHandleForReadingFromURL:url error:nil];
    if(!h)return @"";
    unsigned long long len=0;[h seekToEndReturningOffset:&len error:nil];
    if(len<=first){[h closeFile];return @"";}
    [h seekToOffset:MAX(first,len>16000?len-16000:0) error:nil];
    NSData *d=[h readDataUpToLength:16000 error:nil];[h closeFile];
    if(!d.length)return @"";
    for(NSUInteger n=0;n<MIN((NSUInteger)4,d.length);n++){
        NSString *s=[[NSString alloc] initWithBytes:(const uint8_t*)d.bytes+n length:d.length-n encoding:NSUTF8StringEncoding];
        if(s)return s;
    }
    return @"[XYO-F102] Nhật ký không đúng định dạng UTF-8.";
}
- (void)populateConsole:(NSDictionary *)inst stack:(UIStackView *)s {
    __weak XyoWorkspace *weak=self;
    NSURL *logs=[[InstanceRoot() URLByAppendingPathComponent:inst[@"name"]] URLByAppendingPathComponent:@"logs"];
    NSString *action=self.playTitle;
#ifdef XYO_JAVA
    BOOL same=[_runID isEqual:inst[@"id"]];
    if([Prefs() boolForKey:[@"paused." stringByAppendingString:inst[@"id"]]])action=@"Tải tiếp và chơi";
    if(_downloader)action=same?(_playAfterDownload?@"Đang chuẩn bị":@"Chơi sau khi tải"):@"Đang tải bản khác";
    else if(_javaRunning)action=@"Đang chạy Java";
#endif
    UIButton *b=XyoButton(action,nil,[action isEqual:@"Chơi"]?XyoIcon(@"play",20,self.host.traitCollection):nil,^{[weak play:inst];});
    UILabel *status=XyoLabel([NSString stringWithFormat:@"%@ MB  ·  %@",inst[@"ram"],self.playProfileLabel],NO);
    status.font=[UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    status.textColor=[UIColor colorWithWhite:.88 alpha:1];status.numberOfLines=2;status.lineBreakMode=NSLineBreakByTruncatingTail;
    [b.widthAnchor constraintEqualToConstant:166].active=YES;
    UIStackView *bar=[[UIStackView alloc] initWithArrangedSubviews:@[status,b]];bar.spacing=10;bar.alignment=UIStackViewAlignmentCenter;
    [b setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [s addArrangedSubview:bar];
    UITextView *box=[UITextView new];box.editable=NO;box.selectable=YES;
    box.font=[UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    box.backgroundColor=[UIColor colorWithWhite:0 alpha:.45];box.textColor=[UIColor colorWithWhite:.92 alpha:1];box.layer.cornerRadius=13;
    box.textContainerInset=UIEdgeInsetsMake(13,12,13,12);
    [box.heightAnchor constraintEqualToConstant:MAX(115,self.host.view.bounds.size.height-231)].active=YES;
    [s addArrangedSubview:box];
#ifdef XYO_JAVA
    b.enabled=!_javaRunning && (!_downloader || (same && !_playAfterDownload));
    if(same && [_lastStatus hasPrefix:@"[XYO-"]){
        status.text=_lastStatus;
        status.textColor=[_lastStatus hasPrefix:@"[XYO-D101]"]?UIColor.systemYellowColor:UIColor.systemOrangeColor;
    }
#endif
    if(![_consoleID isEqual:inst[@"id"]]){[_logTimer invalidate];box.text=@"";return;}
    NSDictionary *start=_consoleStart;
    void (^update)(void)=^{
        NSMutableArray *parts=[NSMutableArray array];
        NSMutableDictionary<NSString *,NSDate *> *modified=[NSMutableDictionary dictionary];
        NSMutableDictionary *offsets=[NSMutableDictionary dictionary];
        for(NSString *name in ConsoleNames()){
            NSURL *url=[logs URLByAppendingPathComponent:name];
            NSDictionary *values=[Files() attributesOfItemAtPath:url.path error:nil];
            NSDictionary *previous=start[name];
            // Log4j rotates latest.log. The other two files append across launches.
            BOOL sameFile=[previous[NSFileSystemFileNumber] isEqual:values[NSFileSystemFileNumber]] &&
                [previous[NSFileCreationDate] isEqual:values[NSFileCreationDate]];
            unsigned long long first=sameFile && previous.fileSize<=values.fileSize?previous.fileSize:0;
            if(values.fileSize>first && values.fileModificationDate){
                modified[name]=values.fileModificationDate;offsets[name]=@(first);
            }
        }
        for(NSString *name in [modified keysSortedByValueUsingSelector:@selector(compare:)]){
            NSString *log=LastLines([logs URLByAppendingPathComponent:name],[offsets[name] unsignedLongLongValue]);
            if([name isEqual:@"java-console.log"] && modified[@"latest.log"]){
                // Log4j emits the same event again as XML to stderr. Keep the
                // readable text in latest.log and retain launcher/JNI output.
                NSRange xml=[log rangeOfString:@"<log4j:Event "];
                if(xml.location!=NSNotFound)log=[log substringToIndex:xml.location];
                if([log containsString:@"</log4j:"])continue;
            }
            if(log.length)[parts addObject:log];
        }
        NSString *text=parts.count?[parts componentsJoinedByString:@"\n"]:@"";
        if(![box.text isEqual:text]){
            BOOL end=box.contentOffset.y+box.bounds.size.height>=box.contentSize.height-30;
            box.text=text;
            if(end && text.length)[box scrollRangeToVisible:NSMakeRange(text.length-1,1)];
        }
    };
    [_logTimer invalidate];update();
    _logTimer=[NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t){
        if(!box.window){[t invalidate];return;}update();
    }];

}
- (void)populate:(NSInteger)page stack:(UIStackView *)s {
    __weak XyoWorkspace *weak=self;
    if(page==XyoPageVersions){
        [self add:s title:@"Tạo instance mới" detail:@"Chọn phiên bản Vanilla (Release, Snapshot, Beta, Alpha, thử nghiệm)" icon:XyoArtwork(@"vanilla",28,self.host.traitCollection) action:^{[weak newInstance];}];
        NSArray *rows=Instances();
        if(!rows.count)[s addArrangedSubview:XyoLabel(@"Chưa có instance. Hãy chọn phiên bản để bắt đầu.",NO)];
        for(NSDictionary *r in rows){
            NSString *description=[NSString stringWithFormat:@"Minecraft %@  ·  %@ MB%@",r[@"version"],r[@"ram"],
                [r[@"id"] isEqual:[Prefs() stringForKey:@"preferredInstance"]]?@"  ·  Trang chủ":@""];
            UIButton *open=XyoButton(r[@"name"],description,XyoArtwork(@"vanilla",26,self.host.traitCollection),^{
                weak.selectedInstance=r;
                [weak prepareSelection:r];
                if(weak.navigate)weak.navigate(XyoPageInstanceLog);
            });
            UIButtonConfiguration *cfg=UIButtonConfiguration.tintedButtonConfiguration;
            cfg.baseForegroundColor=[UIColor colorWithRed:1 green:.59 blue:.59 alpha:1];
            cfg.baseBackgroundColor=[UIColor colorWithRed:.78 green:.18 blue:.22 alpha:1];
            cfg.image=XyoIcon(@"minus-circle",20,self.host.traitCollection);cfg.imagePadding=6;
            cfg.title=@"Xóa";cfg.cornerStyle=UIButtonConfigurationCornerStyleMedium;
            UIButton *del=[UIButton buttonWithConfiguration:cfg primaryAction:[UIAction actionWithHandler:^(UIAction *a){
                [weak confirmDeleteInstance:r];
            }]];
            del.accessibilityLabel=[@"Xóa instance " stringByAppendingString:r[@"name"]];
            [del.widthAnchor constraintEqualToConstant:90].active=YES;
            [del.heightAnchor constraintGreaterThanOrEqualToConstant:48].active=YES;
            UIStackView *line=[[UIStackView alloc] initWithArrangedSubviews:@[open,del]];
            line.spacing=10;line.alignment=UIStackViewAlignmentFill;
            [s addArrangedSubview:line];
        }
        NSUInteger saved=[Prefs() integerForKey:@"bookmarks"];NSArray *legacy=@[@"1.21.1",@"1.20.1",@"1.19.4"];
        for(NSDictionary *item in rows){
            NSUInteger idx=[legacy indexOfObject:item[@"version"]];
            if(idx!=NSNotFound)saved&=~(1UL<<idx);
        }
        if(saved&7){
            [s addArrangedSubview:XyoLabel(@"Phiên bản đã lưu",YES)];
            for(NSUInteger i=0;i<3;i++)if(saved&(1<<i)){
                NSString *v=legacy[i];
                [self add:s title:v detail:@"Vanilla" icon:XyoArtwork(@"vanilla",23,self.host.traitCollection) action:^{[weak configureVersion:v];}];
            }
        }
    }else if(page==XyoPageSettings){
#ifdef XYO_JAVA
        [self add:s title:@"Bố cục điều khiển" detail:@"Chọn, sắp xếp, gán phím và nhập hoặc xuất JSON" icon:XyoIcon(@"sliders-horizontal",24,self.host.traitCollection) action:^{XyoManageLayouts(weak.host);}];
        [s addArrangedSubview:XyoLabel(@"Bộ dựng hình Java",YES)];
        UISegmentedControl *driver=[[UISegmentedControl alloc] initWithItems:@[@"Vulkan · Zink",@"OpenGL · CPU"]];
        driver.selectedSegmentIndex=[[Prefs() stringForKey:@"javaRenderer"] isEqual:@"softpipe"]?1:0;
        driver.accessibilityLabel=@"Bộ dựng hình";
        UILabel *note=XyoLabel(@"",NO);
        void (^describe)(NSInteger)=^(NSInteger choice){
            note.text=choice?@"Mesa Softpipe xử lý OpenGL trên CPU. Chỉ dùng để kiểm tra khi gặp lỗi đồ họa.":
                @"Khuyên dùng. Zink chuyển lệnh OpenGL của game sang Vulkan, MoltenVK vẽ bằng Metal.";
        };
        describe(driver.selectedSegmentIndex);
        [driver addAction:[UIAction actionWithHandler:^(UIAction *a){
            NSInteger choice=((UISegmentedControl *)a.sender).selectedSegmentIndex;
            [Prefs() setObject:choice?@"softpipe":@"zink" forKey:@"javaRenderer"];describe(choice);
        }] forControlEvents:UIControlEventValueChanged];
        [s addArrangedSubview:driver];[s addArrangedSubview:note];
        [s addArrangedSubview:XyoLabel(@"Độ phân giải khi chơi",YES)];
        UISegmentedControl *resolution=[[UISegmentedControl alloc] initWithItems:@[@"720 × 334",@"960 × 444",@"1280 × 592"]];
        NSInteger width=[Prefs() integerForKey:@"javaWidth"];
        resolution.selectedSegmentIndex=width==720?0:width==1280?2:1;
        resolution.accessibilityLabel=@"Độ phân giải game";
        [resolution addAction:[UIAction actionWithHandler:^(UIAction *a){
            NSInteger i=((UISegmentedControl *)a.sender).selectedSegmentIndex;
            [Prefs() setInteger:i==0?720:i==2?1280:960 forKey:@"javaWidth"];
        }] forControlEvents:UIControlEventValueChanged];
        [s addArrangedSubview:resolution];
        UISwitch *speed=[UISwitch new];
        speed.on=![Prefs() objectForKey:@"javaFastFrames"] || [Prefs() boolForKey:@"javaFastFrames"];speed.accessibilityLabel=@"Ưu tiên FPS";
        UILabel *title=XyoLabel(@"Ưu tiên FPS  ·  1.21.1",YES);
        UIStackView *profile=[[UIStackView alloc] initWithArrangedSubviews:@[title,speed]];
        profile.alignment=UIStackViewAlignmentCenter;profile.spacing=12;
        [speed addAction:[UIAction actionWithHandler:^(UIAction *a){
            BOOL on=((UISwitch *)a.sender).isOn;
            [Prefs() setBool:on forKey:@"javaFastFrames"];resolution.enabled=!on;resolution.selectedSegmentIndex=on?0:width==720?0:width==1280?2:1;
        }] forControlEvents:UIControlEventValueChanged];
        resolution.enabled=!speed.isOn;if(speed.isOn)resolution.selectedSegmentIndex=0;
        [s addArrangedSubview:profile];
        [s addArrangedSubview:XyoLabel(@"720 × 334 · 2 chunk · Tính địa hình bằng ARM64. Giảm hiệu ứng quanh người chơi và tắt nội suy ảnh động. Tắt Ưu tiên FPS để phục hồi cài đặt cũ.",NO)];
        UISwitch *jit=[UISwitch new];
        jit.on=[Prefs() boolForKey:@"javaExternalJIT"];
        jit.accessibilityLabel=@"Thử JIT bên ngoài";
        UIStackView *jitRow=[[UIStackView alloc] initWithArrangedSubviews:@[XyoLabel(@"Thử JIT bên ngoài  ·  1.21.1",YES),jit]];
        jitRow.alignment=UIStackViewAlignmentCenter;jitRow.spacing=12;
        [jit addAction:[UIAction actionWithHandler:^(UIAction *a){
            [Prefs() setBool:((UISwitch *)a.sender).isOn forKey:@"javaExternalJIT"];
        }] forControlEvents:UIControlEventValueChanged];
        [s addArrangedSubview:jitRow];
        [s addArrangedSubview:XyoLabel(@"Chỉ dùng HotSpot 21 nếu iOS đã cho phép JIT trước khi bấm Chơi. Nếu thiếu quyền, Xyo tự dùng Zero. Xem máy ảo đang chạy trong Console.",NO)];
        [s addArrangedSubview:XyoLabel(@"Áp dụng ở lần khởi động game tiếp theo.",NO)];
#endif
        [self add:s title:@"Điều khiển và bàn phím" detail:@"Nút trên màn hình, bàn phím Bluetooth và độ nhạy" icon:XyoIcon(@"sliders-horizontal",24,self.host.traitCollection) action:^{[weak settings:YES];}];
        [self add:s title:@"Java và tài nguyên" detail:[NSString stringWithFormat:@"%ld MB · Documents/%@",(long)DefaultRAM(),ResourceName()] icon:XyoIcon(@"stack",24,self.host.traitCollection) action:^{[weak settings:NO];}];
        [self add:s title:@"Tài khoản chơi" detail:self.playProfileLabel icon:XyoIcon(@"user-circle",24,self.host.traitCollection) action:^{if(weak.navigate)weak.navigate(XyoPageAccounts);}];
    }else if(page==XyoPageAccounts){
        [self add:s title:@"Thêm tài khoản" detail:nil icon:XyoIcon(@"plus-circle",22,self.host.traitCollection) action:^{[weak addAccount];}];
        for(NSDictionary *a in self.accounts){
            BOOL selected=[a[@"key"] isEqual:self.account[@"key"]];
            UIButton *b=XyoButton(a[@"name"],[NSString stringWithFormat:@"%@%@",Provider(a[@"type"]),selected?@" · Đang dùng":@""],XyoArtwork(a[@"type"],26,self.host.traitCollection),^{[Prefs() setObject:a[@"key"] forKey:@"activePlayer"];if(weak.refresh)weak.refresh();});
            if(selected)b.accessibilityTraits|=UIAccessibilityTraitSelected;
            [s addArrangedSubview:b];
        }
    }else if(page>=XyoPageInstanceLog && page<=XyoPageInstanceSettings){
        NSDictionary *inst=self.currentInstance;
        if(!inst){
            [s addArrangedSubview:XyoLabel(@"Chưa có instance nào được chọn.",NO)];
            [self add:s title:@"Tạo instance mới" detail:nil icon:XyoIcon(@"plus-circle",22,self.host.traitCollection) action:^{[weak newInstance];}];
            return;
        }
        NSURL *instDir=[InstanceRoot() URLByAppendingPathComponent:inst[@"name"] isDirectory:YES];
        if(page==XyoPageInstanceLog){
            [self populateConsole:inst stack:s];
        }else if(page==XyoPageInstanceMods){
            [self populateInstanceFolder:@"mods" label:@"Mod" emptyNote:@"Chưa có mod. Dùng ứng dụng Tệp để sao chép tệp .jar vào thư mục trên." icon:@"puzzle-piece" instance:inst stack:s];
        }else if(page==XyoPageInstanceShaders){
            [self populateInstanceFolder:@"shaderpacks" label:@"Shader" emptyNote:@"Chưa có shader. Dùng ứng dụng Tệp để sao chép gói shader .zip vào thư mục trên." icon:@"sparkle" instance:inst stack:s];
        }else if(page==XyoPageInstanceResourcepacks){
            [self populateInstanceFolder:@"resourcepacks" label:@"Resourcepack" emptyNote:@"Chưa có gói tài nguyên. Dùng ứng dụng Tệp để sao chép gói .zip vào thư mục trên." icon:@"package" instance:inst stack:s];
        }else if(page==XyoPageInstanceSettings){
            [self add:s title:@"Đặt làm instance Trang chủ" detail:[inst[@"id"] isEqual:[Prefs() stringForKey:@"preferredInstance"]]?@"Đang là mặc định ở Trang chủ":@"Nhấn để hiển thị ở Trang chủ" icon:XyoIcon(@"check-circle",22,self.host.traitCollection) action:^{[Prefs() setObject:inst[@"id"] forKey:@"preferredInstance"];if(weak.refresh)weak.refresh();}];
            [self add:s title:@"Chỉnh sửa RAM & Java" detail:[NSString stringWithFormat:@"%@ MB · %@",inst[@"ram"],[inst[@"java"] isEqual:@"manual"]?@"Java thủ công":@"Java tự động"] icon:XyoIcon(@"sliders-horizontal",22,self.host.traitCollection) action:^{[weak editInstance:inst];}];
            [self add:s title:@"Mở thư mục instance" detail:[@"Documents/Instances/" stringByAppendingString:inst[@"name"]] icon:XyoIcon(@"bookmarks",22,self.host.traitCollection) action:^{OpenFolder(weak.host,instDir);}];
            [self add:s title:@"Xóa instance" detail:@"Xóa thư mục và cấu hình instance này" icon:XyoIcon(@"minus-circle",22,self.host.traitCollection) action:^{[weak confirmDeleteInstance:inst];}];
        }
    }
}
- (void)editInstance:(NSDictionary *)inst {
    XyoModalCard *modal=[XyoModalCard new];
    modal.modalPresentationStyle=UIModalPresentationOverFullScreen;
    modal.modalTransitionStyle=UIModalTransitionStyleCrossDissolve;
    [modal loadViewIfNeeded];
    UIStackView *s=modal.fields;
    [s addArrangedSubview:XyoLabel([NSString stringWithFormat:@"Cài đặt · %@",inst[@"name"]],YES)];
    UISlider *ram=RAMSlider(s,@"RAM cấp phát",[inst[@"ram"] integerValue]);
    [s addArrangedSubview:XyoLabel(@"Java",YES)];
    UISegmentedControl *java=[[UISegmentedControl alloc] initWithItems:@[@"Tự động",@"Thủ công"]];
    java.selectedSegmentIndex=[inst[@"java"] isEqual:@"manual"]?1:0;
    [s addArrangedSubview:java];
    NSString *manual=[Prefs() stringForKey:@"javaManual"]?:@"";
    __weak XyoModalCard *wm=modal; __weak XyoWorkspace *weak=self;
    [s addArrangedSubview:XyoButton(@"Lưu thay đổi",nil,XyoIcon(@"check-circle",20,self.host.traitCollection),^{
        if(java.selectedSegmentIndex && !manual.length){XyoMessage(wm,@"Java thủ công",@"Hãy nhập đường dẫn Java trong Cài đặt, hoặc chọn Tự động.");return;}
        NSMutableDictionary *updated=inst.mutableCopy;
        updated[@"ram"]=@(SelectedRAM(ram));
        updated[@"java"]=java.selectedSegmentIndex?@"manual":@"auto";
        NSError *err=nil;
        NSURL *dir=[InstanceRoot() URLByAppendingPathComponent:inst[@"name"] isDirectory:YES];
        if(!WriteRecord(updated,dir,&err)){XyoMessage(wm,@"Lưu cấu hình",err.localizedDescription);return;}
        weak.selectedInstance=updated;
        [wm dismissViewControllerAnimated:YES completion:^{if(weak.refresh)weak.refresh();}];
    })];
    [s addArrangedSubview:XyoButton(@"Hủy",nil,nil,^{[wm dismissViewControllerAnimated:YES completion:nil];})];
    [self.host presentViewController:modal animated:YES completion:nil];
}
- (void)removeInstance:(NSDictionary *)inst {
    NSURL *dir=[InstanceRoot() URLByAppendingPathComponent:inst[@"name"] isDirectory:YES];
    NSError *error=nil;
    if(!ValidComponent(inst[@"name"]) || ![ReadInstance(dir)[@"id"] isEqual:inst[@"id"]] ||
       ![Files() removeItemAtURL:dir error:&error]){
        XyoMessage(self.host,@"[XYO-F103] Không thể xóa instance",error.localizedDescription?:@"Thư mục đã thay đổi. Vui lòng mở lại danh sách.");
        if(self.refresh)self.refresh();
        return;
    }
    if([inst[@"id"] isEqual:[Prefs() stringForKey:@"preferredInstance"]])[Prefs() removeObjectForKey:@"preferredInstance"];
    if([inst[@"id"] isEqual:self.selectedInstance[@"id"]])self.selectedInstance=nil;
    [Prefs() removeObjectForKey:[@"paused." stringByAppendingString:inst[@"id"]]];
#ifdef XYO_JAVA
    if([inst[@"id"] isEqual:_nextInstance[@"id"]])_nextInstance=nil;
    if([inst[@"id"] isEqual:_runID]){
        _runID=nil;_lastStatus=nil;_runLogs=nil;
        if(self.transfer)self.transfer(nil,nil,-1,(XyoTransferMetrics){0},nil);
    }
#endif
    if(self.navigate)self.navigate(XyoPageVersions);
    if(self.refresh)self.refresh();
}
#ifdef XYO_JAVA
- (BOOL)checkEmptyInstanceRemoval {
    if(![NSProcessInfo.processInfo.arguments containsObject:@"-XyoReviewSettings"] || _javaRunning || _downloader)return NO;
    NSString *uuid=NSUUID.UUID.UUIDString;
    NSURL *dir=[InstanceRoot() URLByAppendingPathComponent:uuid isDirectory:YES];
    if(![Files() createDirectoryAtURL:dir withIntermediateDirectories:NO attributes:nil error:nil])return NO;
    NSDictionary *record=@{@"id":uuid,@"name":uuid,@"version":@"ui-test",@"ram":@1024,@"created":@0};
    if(!WriteRecord(record,dir,nil))return NO;
    [self removeInstance:record];
    return ![Files() fileExistsAtPath:dir.path];
}
#endif
- (void)confirmDeleteInstance:(NSDictionary *)inst {
    NSString *message=@"Thế giới, mod, shader, gói tài nguyên và nhật ký riêng của instance sẽ bị xóa. Tài nguyên dùng chung vẫn được giữ.";
    UIAlertController *a=[UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Xóa “%@”?",inst[@"name"]] message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    __weak XyoWorkspace *weak=self;
    [a addAction:[UIAlertAction actionWithTitle:@"Xóa" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act){
        XyoWorkspace *w=weak;if(!w)return;
#ifdef XYO_JAVA
        if([w->_runID isEqual:inst[@"id"]]){
            if(w->_javaRunning){XyoMessage(w.host,@"[XYO-F104]",@"Hãy đóng game trước khi xóa instance này.");return;}
            if(w->_downloader){
                w->_pendingDeletion=inst;
                [w->_downloader cancel];
                return;
            }
        }
#endif
        [w removeInstance:inst];
    }]];
    [self.host presentViewController:a animated:YES completion:nil];
}
- (void)addAccount {
    if(_signingIn){XyoMessage(self.host,@"Tài khoản",@"Đang xác thực. Vui lòng chờ kết quả.");return;}
    AccountPicker *p=[AccountPicker new];p.modalPresentationStyle=UIModalPresentationOverFullScreen;p.modalTransitionStyle=UIModalTransitionStyleCrossDissolve;
    __weak XyoWorkspace *weak=self;p.choice=^(NSString *kind){[weak signIn:kind];};[self.host presentViewController:p animated:YES completion:nil];
}
- (void)accept:(NSDictionary *)a secrets:(NSDictionary *)secret error:(NSString *)error {
    _signingIn=NO;
    if(!a && !error)return;
    if(error || !a){XyoMessage(self.host,@"Đăng nhập",error?:@"Chưa nhận được hồ sơ.");return;}
    NSString *key=[NSString stringWithFormat:@"%@/%@",a[@"type"],a[@"uuid"]];
    if(secret && !XyoSaveSession(key,secret)){XyoMessage(self.host,@"Đăng nhập",@"iPhone chưa lưu được phiên đăng nhập vào Keychain.");return;}
    NSMutableArray *all=self.accounts.mutableCopy;NSUInteger i=[all indexOfObjectPassingTest:^BOOL(NSDictionary *x,NSUInteger n,BOOL *stop){return [x[@"key"] isEqual:key];}];
    NSMutableDictionary *profile=a.mutableCopy;profile[@"key"]=key;if(i==NSNotFound)[all addObject:profile];else all[i]=profile;
    [Prefs() setObject:all forKey:@"playerAccounts"];[Prefs() setObject:key forKey:@"activePlayer"];if(self.refresh)self.refresh();
}
- (void)signIn:(NSString *)kind {
    __weak XyoWorkspace *weak=self;XyoAuthResult result=^(NSDictionary *a,NSDictionary *s,NSString *e){[weak accept:a secrets:s error:e];};
    if(_signingIn)return;
    if([kind isEqual:@"microsoft"]){_signingIn=YES;XyoLoginMicrosoft(self.host,result);return;}
    BOOL offline=[kind isEqual:@"offline"];
    UIAlertController *a=[UIAlertController alertControllerWithTitle:Provider(kind) message:offline?@"Tên Minecraft gồm 3–16 chữ cái, chữ số hoặc dấu gạch dưới.":@"Đăng nhập trực tiếp với máy chủ Ely.by." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=offline?@"Tên người chơi":@"Tên đăng nhập hoặc email";f.autocapitalizationType=UITextAutocapitalizationTypeNone;f.autocorrectionType=UITextAutocorrectionTypeNo;}];
    if(!offline)[a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Mật khẩu";f.secureTextEntry=YES;f.textContentType=UITextContentTypePassword;}];
    [a addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *wa=a;
    UIAlertAction *submit=[UIAlertAction actionWithTitle:offline?@"Thêm":@"Đăng nhập" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        NSString *name=Clean(wa.textFields.firstObject.text),*pw=wa.textFields.lastObject.text?:@"";
        if(offline){char *idstr=xyo_offline_uuid(name.UTF8String);if(!idstr){dispatch_async(dispatch_get_main_queue(),^{result(nil,nil,@"Tên Minecraft không hợp lệ.");});return;}
            NSString *uuid=@(idstr);xyo_free_string(idstr);result(@{@"uuid":uuid,@"name":name,@"type":kind},nil,nil);
        }else if(name.length && pw.length){self->_signingIn=YES;XyoLoginEly(name,pw,result);}
        else dispatch_async(dispatch_get_main_queue(),^{result(nil,nil,@"Hãy nhập tên và mật khẩu Ely.by.");});
    }];
    submit.enabled=NO; [a addAction:submit];
    for(UITextField *field in a.textFields){
        [field addAction:[UIAction actionWithHandler:^(UIAction *action){
            NSString *name=Clean(wa.textFields.firstObject.text);
            if(offline){
                char *uuid=xyo_offline_uuid(name.UTF8String);
                submit.enabled=uuid!=NULL;
                xyo_free_string(uuid);
            }else submit.enabled=name.length>0 && wa.textFields.lastObject.text.length>0;
        }] forControlEvents:UIControlEventEditingChanged];
    }
    [self.host presentViewController:a animated:YES completion:nil];
}
- (void)newInstance {
    __weak XyoWorkspace *weak=self;XyoPresentCatalog(self.host,^(NSString *version){[weak configureVersion:version];});
}
- (void)configureVersion:(NSString *)version {
    XyoModalCard *modal=[XyoModalCard new];
    modal.modalPresentationStyle=UIModalPresentationOverFullScreen;
    modal.modalTransitionStyle=UIModalTransitionStyleCrossDissolve;
    [modal loadViewIfNeeded];
    UIStackView *s=modal.fields;

    UIStackView *hdr=[UIStackView new]; hdr.alignment=UIStackViewAlignmentCenter; hdr.spacing=10;
    UIImageView *art=[[UIImageView alloc] initWithImage:XyoArtwork(@"vanilla",28,self.host.traitCollection)];
    art.contentMode=UIViewContentModeScaleAspectFit;
    [art.widthAnchor constraintEqualToConstant:28].active=YES; [art.heightAnchor constraintEqualToConstant:28].active=YES;
    [hdr addArrangedSubview:art];
    [hdr addArrangedSubview:XyoLabel([@"Tạo instance · Vanilla " stringByAppendingString:version],YES)];
    [s addArrangedSubview:hdr];

    UITextField *name=Field(s,@"Tên instance",version);UILabel *path=XyoLabel(@"",NO);path.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];[s addArrangedSubview:path];
    NSArray *taken=[Files() contentsOfDirectoryAtPath:InstanceRoot().path error:nil]?:@[];
    __weak UITextField *wn=name;void (^preview)(void)=^{NSString *next=AvailableName(Clean(wn.text),taken);path.text=next?[@"Documents/Instances/" stringByAppendingString:next]:@"Nhập tên thư mục hợp lệ.";};
    [name addAction:[UIAction actionWithHandler:^(UIAction *a){preview();}] forControlEvents:UIControlEventEditingChanged];preview();
    UISlider *ram=RAMSlider(s,@"RAM cấp phát",DefaultRAM());
    [s addArrangedSubview:XyoLabel(@"Java",YES)];
    UISegmentedControl *java=[[UISegmentedControl alloc] initWithItems:@[@"Tự động",@"Thủ công"]];java.selectedSegmentIndex=0;[s addArrangedSubview:java];
    NSString *manual=[Prefs() stringForKey:@"javaManual"]?:@"";UILabel *javaPath=XyoLabel(@"Theo yêu cầu của phiên bản Minecraft.",NO);javaPath.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];[s addArrangedSubview:javaPath];
    __weak UISegmentedControl *wj=java;
    [java addAction:[UIAction actionWithHandler:^(UIAction *a){javaPath.text=wj.selectedSegmentIndex==1?(manual.length?manual:@"Chưa khai báo Java thủ công trong Cài đặt."):@"Theo yêu cầu của phiên bản Minecraft.";} ] forControlEvents:UIControlEventValueChanged];
    __weak XyoModalCard *wm=modal; __weak XyoWorkspace *weak=self;
    [s addArrangedSubview:XyoButton(@"Tạo instance",nil,XyoIcon(@"plus-circle",20,self.host.traitCollection),^{
        NSString *base=Clean(wn.text);NSInteger mem=SelectedRAM(ram);
        if(!ValidComponent(base)){XyoMessage(wm,@"Kiểm tra cấu hình",[NSString stringWithFormat:@"Nhập tên hợp lệ và RAM từ 256 đến %ld MB.",(long)MaxRAM()]);return;}
        if(wj.selectedSegmentIndex && !manual.length){XyoMessage(wm,@"Java thủ công",@"Hãy nhập đường dẫn Java trong Cài đặt, hoặc chọn Tự động.");return;}
        NSError *err=nil;if(![Files() createDirectoryAtURL:InstanceRoot() withIntermediateDirectories:YES attributes:nil error:&err]){XyoMessage(wm,@"Tạo instance",err.localizedDescription);return;}
        NSURL *dir=nil;NSString *unique=nil;
        for(;;){NSArray *names=[Files() contentsOfDirectoryAtPath:InstanceRoot().path error:&err];if(!names){XyoMessage(wm,@"Thư mục",err.localizedDescription);return;}
            unique=AvailableName(base,names);dir=[InstanceRoot() URLByAppendingPathComponent:unique isDirectory:YES];
            if([Files() createDirectoryAtURL:dir withIntermediateDirectories:NO attributes:nil error:&err])break;
            if(![err.domain isEqual:NSCocoaErrorDomain] || err.code!=NSFileWriteFileExistsError){XyoMessage(wm,@"Thư mục",err.localizedDescription);return;}}
        NSDictionary *row=@{@"id":NSUUID.UUID.UUIDString,@"name":unique,@"version":version,@"ram":@(mem),@"java":wj.selectedSegmentIndex?@"manual":@"auto",@"created":@(NSDate.date.timeIntervalSince1970),@"resources":ResourceName()};
        if(!WriteRecord(row,dir,&err)){if([Files() contentsOfDirectoryAtPath:dir.path error:nil].count==0)[Files() removeItemAtURL:dir error:nil];XyoMessage(wm,@"Lưu instance",err.localizedDescription);return;}
        [Prefs() setObject:row[@"id"] forKey:@"preferredInstance"];
        weak.selectedInstance=row;
        [wm dismissViewControllerAnimated:YES completion:^{if(weak.navigate)weak.navigate(XyoPageHome);if(weak.refresh)weak.refresh();[weak prepareSelection:row];}];
    })];
    [s addArrangedSubview:XyoButton(@"Hủy",nil,nil,^{[wm dismissViewControllerAnimated:YES completion:nil];})];
    [self.host presentViewController:modal animated:YES completion:nil];
}
- (void)presentForm:(XyoForm *)f {
    __weak XyoForm *weak=f;
    UIAction *close=[UIAction actionWithTitle:@"Đóng" image:nil identifier:nil handler:^(UIAction *a){[weak dismissViewControllerAnimated:YES completion:nil];}];
    f.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithPrimaryAction:close];
    XyoPresentNavigationCard(self.host,f,520,nil);
}
#ifdef XYO_JAVA
- (void)saveStatus:(NSString *)message {
    _lastStatus=message;
    NSString *line=[NSString stringWithFormat:@"[%@] %@\n",[NSDateFormatter localizedStringFromDate:NSDate.date dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterMediumStyle],message];
    NSURL *log=[_runLogs URLByAppendingPathComponent:@"xyo.log"];
    NSData *data=[line dataUsingEncoding:NSUTF8StringEncoding];
    NSFileHandle *h=[NSFileHandle fileHandleForWritingToURL:log error:nil];
    if(h){[h seekToEndReturningOffset:NULL error:nil];[h writeData:data error:nil];[h closeFile];}
    else [data writeToURL:log options:NSDataWritingAtomic error:nil];
}
#endif
- (void)prepareSelection:(NSDictionary *)r {
#ifdef XYO_JAVA
    if(!r || _javaRunning || [Prefs() boolForKey:[@"paused." stringByAppendingString:r[@"id"]]])return;
    if(_downloader){
        if(![_runID isEqual:r[@"id"]])_nextInstance=r;
        return;
    }
    // A finished instance can be browsed immediately. Play always rechecks hashes.
    NSURL *report=[[InstanceRoot() URLByAppendingPathComponent:r[@"name"]] URLByAppendingPathComponent:@"logs/java-assets.json"];
    NSData *data=[NSData dataWithContentsOfURL:report];
    id saved=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
    if([saved isKindOfClass:NSDictionary.class] && [saved[@"version"] isEqual:r[@"version"]] &&
       [saved[@"verified"] integerValue]>0 && [saved[@"verified"] isEqual:saved[@"files"]] &&
       [saved[@"resourceDirectory"] isEqual:r[@"resources"]]){
        NSString *version=r[@"version"];
        NSURL *root=[Docs() URLByAppendingPathComponent:r[@"resources"]];
        if(ValidComponent(version) && [Files() fileExistsAtPath:[root URLByAppendingPathComponent:
           [NSString stringWithFormat:@"versions/%@/%@.jar",version,version]].path])return;
    }
    [self prepare:r launch:NO];
#endif
}
- (void)play:(NSDictionary *)r {
    if(!r){[self newInstance];return;}

#ifdef XYO_JAVA
    if(_javaRunning)return;
    if(_signingIn){XyoMessage(self.host,@"[XYO-A407]",@"Chờ đăng nhập hoàn tất rồi nhấn Chơi.");return;}
    if([Prefs() stringForKey:@"activePlayer"].length && !self.account){
        XyoMessage(self.host,@"[XYO-A406]",@"Hồ sơ đã chọn không còn tồn tại. Hãy chọn lại trong Tài khoản.");return;
    }
    XyoPlayMode mode=XyoAccountMode(self.account);
    if(mode==XyoPlayUnavailable){
        XyoMessage(self.host,@"[XYO-A408]",@"Hồ sơ không hợp lệ. Hãy chọn lại tài khoản.");return;
    }
    self.selectedInstance=r;
    if(_downloader){
        if([_runID isEqual:r[@"id"]]){
            if(!_playAfterDownload){
                [self beginConsole:r];[self saveStatus:@"Sẽ khởi động sau khi tải xong."];
            }
            _playMode=mode;
            _playAccountKey=[self.account[@"key"] copy]?:@"";
            _playAfterDownload=YES;
            if(self.navigate)self.navigate(XyoPageInstanceLog);
            if(self.refresh)self.refresh();
        }else{
            XyoMessage(self.host,@"[XYO-D126]",@"Tạm dừng lượt tải hiện tại trước khi chơi instance này.");
        }
        return;
    }
    _playMode=mode;
    [self prepare:r launch:YES];
#else
    XyoMessage(self.host,@"[XYO-J300]",@"Bản build này chưa bao gồm máy ảo Java.");
#endif
}
#ifdef XYO_JAVA
- (void)nextPreparation {
    NSDictionary *next=_nextInstance;_nextInstance=nil;
    if(next && [ReadInstance([InstanceRoot() URLByAppendingPathComponent:next[@"name"]])[@"id"] isEqual:next[@"id"]])
        [self prepareSelection:next];
}
- (void)prepare:(NSDictionary *)r launch:(BOOL)launch {
    NSURL *dir=[InstanceRoot() URLByAppendingPathComponent:r[@"name"] isDirectory:YES];
    if(![ReadInstance(dir)[@"id"] isEqual:r[@"id"]])return;
    _runID=r[@"id"];_bucket=-1;_stage=nil;
    _playAccountKey=launch?([self.account[@"key"] copy]?:@""):nil;
    _playAfterDownload=launch;
    if(launch)[self beginConsole:r];
    else {_consoleStart=nil;_consoleID=nil;}
    _runLogs=[dir URLByAppendingPathComponent:@"logs" isDirectory:YES];
    [Files() createDirectoryAtURL:_runLogs withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *folder=ValidComponent(r[@"resources"])?r[@"resources"]:ResourceName();
    NSURL *root=[Docs() URLByAppendingPathComponent:folder isDirectory:YES];
    NSString *pausedKey=[@"paused." stringByAppendingString:r[@"id"]];
    [Prefs() removeObjectForKey:pausedKey];
    _downloader=[XyoJavaAssets new];
    _downloader.preferCachedManifest=[self.account[@"type"] isEqual:@"offline"];
    __weak XyoJavaAssets *transfer=_downloader;
    BOOL wasIdleDisabled=UIApplication.sharedApplication.idleTimerDisabled;
    UIApplication.sharedApplication.idleTimerDisabled=YES;
    [self saveStatus:[NSString stringWithFormat:@"Tra phiên bản %@ trên Mojang…",r[@"version"]]];
    if(launch && self.navigate)self.navigate(XyoPageInstanceLog);
    if(self.refresh)self.refresh();
    [_downloader prepare:r[@"version"] resources:root instance:dir progress:^(NSString *stage,NSString *file,NSUInteger done,NSUInteger count,long long bytes,long long total){
        if(transfer.stopped)return;
        double fraction=total>0?(double)bytes/total:(count?(double)done/count:0);
        if(![self->_stage isEqual:stage]){self->_stage=stage;self->_bucket=-1;}
        NSString *name=[NSString stringWithFormat:@"%@  ·  %@",stage,r[@"name"]];
        XyoTransferMetrics metrics={done,count,bytes,total};
        if(self.transfer)self.transfer(name,file,fraction,metrics,^{[transfer cancel];});
        if((int)(fraction*20)>self->_bucket){
            self->_bucket=(int)(fraction*20);
            [self saveStatus:[NSString stringWithFormat:@"%@  %ld%%  ·  %@",stage,(long)floor(fraction*100),file]];
        }
    } finished:^(NSDictionary *plan,NSError *error){
        self->_downloader=nil;UIApplication.sharedApplication.idleTimerDisabled=wasIdleDisabled;
        if(self->_pendingDeletion){
            NSDictionary *pending=self->_pendingDeletion;self->_pendingDeletion=nil;
            [self removeInstance:pending];[self nextPreparation];return;
        }
        if(error){
            if(error.code==101)[Prefs() setBool:YES forKey:pausedKey];
            NSString *code=[NSString stringWithFormat:@"[XYO-D%ld] %@",(long)error.code,error.code==101?@"Đã tạm dừng":@"Không thể chuẩn bị game"];
            [self saveStatus:[NSString stringWithFormat:@"%@  ·  %@",code,error.localizedDescription]];
            if(self.transfer)self.transfer(code,error.localizedDescription,-1,(XyoTransferMetrics){0},nil);
            if(self.refresh)self.refresh();[self nextPreparation];return;
        }
        NSString *msg=[NSString stringWithFormat:@"Đã xác minh %@ tệp cho Minecraft %@",plan[@"files"],r[@"version"]];
        [self saveStatus:msg];
        NSDictionary *account=self.account;
        if(self->_playAfterDownload && (![self->_playAccountKey isEqual:account[@"key"]?:@""] ||
           ![self->_playAccountKey isEqual:[Prefs() stringForKey:@"activePlayer"]?:@""] || self->_signingIn)){
            self->_playAfterDownload=NO;
            NSString *text=@"Tài khoản đã đổi trong khi tải. Nhấn Chơi để dùng hồ sơ đang chọn.";
            [self saveStatus:[@"[XYO-A406] " stringByAppendingString:text]];
            if(self.transfer)self.transfer(@"[XYO-A406]",text,-1,(XyoTransferMetrics){0},nil);
            if(self.refresh)self.refresh();
            [self nextPreparation];return;
        }
        if(!account && self->_playAfterDownload){
            char *idstr=xyo_offline_uuid("Guest");
            if(idstr){account=@{@"type":@"guest",@"name":@"Guest",@"uuid":@(idstr)};xyo_free_string(idstr);}
        }
        if(!self->_playAfterDownload || !account){
            if(self.transfer)self.transfer(@"Đã chuẩn bị xong tài nguyên",msg,1,(XyoTransferMetrics){0},nil);
            if(self.refresh)self.refresh();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{
                if(self->_lastStatus==msg && self.transfer)self.transfer(nil,nil,-1,(XyoTransferMetrics){0},nil);
            });
            [self nextPreparation];return;
        }
        self->_javaRunning=YES;
        UIApplication.sharedApplication.idleTimerDisabled=YES;
        NSString *step=self->_playMode==XyoPlayMicrosoft?@"Kiểm tra quyền chơi Java":
                       self->_playMode==XyoPlayOffline?@"Đang khởi động Java cục bộ":@"Đang khởi động Demo";
        [self saveStatus:[NSString stringWithFormat:@"%@  ·  %@",step,self.playProfileLabel]];
        [Prefs() setObject:r[@"id"] forKey:@"javaLaunchInFlight"];
        if(self.transfer)self.transfer(nil,nil,-1,(XyoTransferMetrics){0},nil);
        if(self.refresh)self.refresh();
        XyoStartJava(plan,root,dir,account,self->_playMode,MIN(MaxRAM(),[r[@"ram"] integerValue]),^(NSString *result){
            self->_javaRunning=NO;
            UIApplication.sharedApplication.idleTimerDisabled=wasIdleDisabled;
            [Prefs() removeObjectForKey:@"javaLaunchInFlight"];
            [self saveStatus:result];
            NSString *code=[result componentsSeparatedByString:@" "].firstObject;
            NSString *message=[result substringFromIndex:MIN(result.length,code.length+1)];
            if(self.transfer)self.transfer(code,message,-1,(XyoTransferMetrics){0},nil);
            if(self.refresh)self.refresh();[self nextPreparation];
        });
    }];
}
#endif
- (void)settings:(BOOL)controls {
    XyoForm *f=[XyoForm new]; f.title=controls?@"Điều khiển và bàn phím":@"Java và tài nguyên";[f loadViewIfNeeded];UIStackView *s=f.fields;
    __weak XyoForm *wf=f; __weak XyoWorkspace *weak=self;
    if(controls){
        [s addArrangedSubview:XyoLabel(@"Phím khi chơi",YES)];
        UISegmentedControl *pad=[[UISegmentedControl alloc] initWithItems:@[@"Cảm ứng + bàn phím",@"Chỉ bàn phím"]];
        pad.selectedSegmentIndex=[Prefs() boolForKey:@"hideGamePad"]?1:0;
        [s addArrangedSubview:pad];
        [s addArrangedSubview:XyoLabel(@"Kết nối bàn phím Bluetooth trong Cài đặt iOS. Dùng WASD, Space, Shift, E, phím số và Esc. Vuốt để xoay góc nhìn.",NO)];
        [s addArrangedSubview:XyoLabel(@"Con trỏ trong menu và túi đồ",YES)];
        UISegmentedControl *pointer=[[UISegmentedControl alloc] initWithItems:@[@"Chạm trực tiếp",@"Bàn di chuột"]];
        pointer.selectedSegmentIndex=[Prefs() boolForKey:@"trackpadCursor"]?1:0;[s addArrangedSubview:pointer];
        [s addArrangedSubview:XyoLabel(@"Với bàn di chuột, rê để di chuyển, chạm để nhấp và giữ để kéo vật phẩm.",NO)];
        UISegmentedControl *motion=[[UISegmentedControl alloc] initWithItems:@[@"Mũi tên",@"Cần analog"]];
        motion.selectedSegmentIndex=[Prefs() boolForKey:@"gameAnalog"]?1:0;[s addArrangedSubview:motion];
        NSInteger value=[Prefs() integerForKey:@"sensitivity"]?:100;
        UILabel *caption=XyoLabel([NSString stringWithFormat:@"Độ nhạy · %ld%%",(long)value],YES);[s addArrangedSubview:caption];
        UISlider *sensitivity=[UISlider new];sensitivity.minimumValue=25;sensitivity.maximumValue=200;sensitivity.value=value;sensitivity.accessibilityLabel=@"Độ nhạy";
        [sensitivity addAction:[UIAction actionWithHandler:^(UIAction *a){UISlider *sl=a.sender;caption.text=[NSString stringWithFormat:@"Độ nhạy · %ld%%",lroundf(sl.value)];}] forControlEvents:UIControlEventValueChanged];[s addArrangedSubview:sensitivity];
        UISegmentedControl *hand=[[UISegmentedControl alloc] initWithItems:@[@"Tay phải",@"Tay trái"]];hand.selectedSegmentIndex=[Prefs() boolForKey:@"leftHand"];[s addArrangedSubview:hand];
        [s addArrangedSubview:XyoLabel(@"Đảo trục Y",YES)];UISwitch *invert=[UISwitch new];invert.on=[Prefs() boolForKey:@"invertY"];invert.accessibilityLabel=@"Đảo trục Y";[s addArrangedSubview:invert];
        [s addArrangedSubview:XyoButton(@"Lưu điều khiển",nil,nil,^{
            [Prefs() setBool:motion.selectedSegmentIndex==1 forKey:@"gameAnalog"];
            if(pointer.selectedSegmentIndex==1 && ![Prefs() boolForKey:@"trackpadCursor"])[Prefs() setBool:YES forKey:@"gamePointer"];
            [Prefs() setBool:pointer.selectedSegmentIndex==1 forKey:@"trackpadCursor"];
            [Prefs() setBool:pad.selectedSegmentIndex==1 forKey:@"hideGamePad"];[Prefs() setInteger:lroundf(sensitivity.value) forKey:@"sensitivity"];[Prefs() setBool:hand.selectedSegmentIndex==1 forKey:@"leftHand"];[Prefs() setBool:invert.on forKey:@"invertY"];[wf dismissViewControllerAnimated:YES completion:nil];})];
    }else{
        UISlider *ram=RAMSlider(s,@"RAM mặc định",DefaultRAM());
        UITextField *path=Field(s,@"Đường dẫn Java thủ công",[Prefs() stringForKey:@"javaManual"]?:@"");path.placeholder=@"Đường dẫn runtime hoặc tệp java";
        UITextField *folder=Field(s,@"Thư mục tài nguyên trong Documents",ResourceName());
        [s addArrangedSubview:XyoButton(@"Mở thư mục tài nguyên đã lưu",[@"Documents/" stringByAppendingString:ResourceName()],nil,^{OpenFolder(wf,[Docs() URLByAppendingPathComponent:ResourceName()]);})];
        [s addArrangedSubview:XyoButton(@"Mở thư mục instance",@"Documents/Instances",nil,^{OpenFolder(wf,InstanceRoot());})];
        [s addArrangedSubview:XyoButton(@"Lưu cấu hình",nil,nil,^{NSString *n=Clean(folder.text);
            if(!ValidComponent(n)||[n caseInsensitiveCompare:@"Instances"]==NSOrderedSame){XyoMessage(wf,@"Cấu hình chưa hợp lệ",[NSString stringWithFormat:@"RAM từ 256 đến %ld MB. Dùng một tên thư mục tài nguyên riêng.",(long)MaxRAM()]);return;}
            NSError *err=nil;if(![Files() createDirectoryAtURL:[Docs() URLByAppendingPathComponent:n] withIntermediateDirectories:YES attributes:nil error:&err]){XyoMessage(wf,@"Thư mục",err.localizedDescription);return;}
            [Prefs() setInteger:SelectedRAM(ram) forKey:@"defaultRAM"];[Prefs() setObject:Clean(path.text) forKey:@"javaManual"];[Prefs() setObject:n forKey:@"resourceFolder"];[wf dismissViewControllerAnimated:YES completion:^{if(weak.refresh)weak.refresh();}];})];
    }
    [self presentForm:f];
}
@end
