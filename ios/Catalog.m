#import "Workspace.h"

NSString *XyoText(id v) { return [v isKindOfClass:NSString.class] ? v : @""; }
NSString *XyoGroup(NSString *key) {
    return @{@"all":@"Tất cả",@"release":@"Release",@"snapshot":@"Snapshot",@"beta":@"Beta",@"alpha":@"Alpha",@"april":@"Cá tháng tư",@"experiment":@"Thử nghiệm"}[key] ?: key;
}
UILabel *XyoLabel(NSString *text, BOOL heading) {
    UILabel *v=[UILabel new]; v.numberOfLines=0; v.text=text;
    v.font=[UIFont preferredFontForTextStyle:heading ? UIFontTextStyleHeadline : UIFontTextStyleSubheadline];
    v.adjustsFontForContentSizeCategory=YES; v.textColor=heading ? UIColor.labelColor : UIColor.secondaryLabelColor;
    if(heading) v.accessibilityTraits=UIAccessibilityTraitHeader;
    return v;
}
UIButton *XyoButton(NSString *title, NSString *detail, UIImage *image, XyoAction action) {
    UIButtonConfiguration *cfg=UIButtonConfiguration.grayButtonConfiguration;
    cfg.title=title; cfg.subtitle=detail.length?detail:nil; cfg.image=image;
    cfg.imagePadding=12; cfg.titlePadding=3; cfg.cornerStyle=UIButtonConfigurationCornerStyleMedium;
    cfg.titleAlignment=UIButtonConfigurationTitleAlignmentLeading;
    cfg.titleLineBreakMode=NSLineBreakByWordWrapping; cfg.subtitleLineBreakMode=NSLineBreakByWordWrapping;
    cfg.contentInsets=NSDirectionalEdgeInsetsMake(9,14,9,14);
    UIButton *b=[UIButton buttonWithConfiguration:cfg primaryAction:[UIAction actionWithHandler:^(UIAction *a){if(action) action();}]];
    b.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeading;
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:46].active=YES;
    return b;
}
void XyoMessage(UIViewController *host, NSString *title, NSString *text) {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:text preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [host presentViewController:a animated:YES completion:nil];
}

static NSURL *CacheURL(NSString *name) {
    NSURL *base=[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    return [base URLByAppendingPathComponent:[@"catalog-" stringByAppendingString:name]];
}
static NSString *Bundled(NSString *name) {
    return [NSString stringWithContentsOfURL:[XyoResources() URLForResource:name withExtension:@"json" subdirectory:@"launcher"] encoding:NSUTF8StringEncoding error:nil];
}
static NSArray *Rows(NSArray<NSString *> *pair) {
    if (pair.count!=2) return nil;
    char *p=xyo_catalog(pair[0].UTF8String,pair[1].UTF8String);
    if(!p) return nil;
    NSData *d=[NSData dataWithBytes:p length:strlen(p)]; xyo_free_string(p);
    return [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
}

@interface VersionCell : UICollectionViewCell
@property(nonatomic,strong) UIImageView *icon;
@property(nonatomic,strong) UILabel *version,*group;
@end
@implementation VersionCell
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])) {
        self.contentView.backgroundColor=[UIColor colorWithRed:0.13 green:0.14 blue:0.19 alpha:1];
        self.contentView.layer.cornerRadius=12;
        self.contentView.layer.cornerCurve=kCACornerCurveContinuous;
        self.contentView.layer.borderWidth=1;
        self.contentView.layer.borderColor=[UIColor colorWithWhite:1 alpha:0.08].CGColor;
        _icon=[UIImageView new]; _icon.image=XyoImage(@"launcher/vanilla.png"); _icon.contentMode=UIViewContentModeScaleAspectFit;
        [_icon.widthAnchor constraintEqualToConstant:26].active=YES; [_icon.heightAnchor constraintEqualToConstant:26].active=YES;
        _version=XyoLabel(@"",YES); _version.font=[UIFont monospacedSystemFontOfSize:13.5 weight:UIFontWeightSemibold]; _version.numberOfLines=1;
        _group=XyoLabel(@"",NO); _group.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
        UIStackView *words=[[UIStackView alloc] initWithArrangedSubviews:@[_version,_group]]; words.axis=UILayoutConstraintAxisVertical; words.spacing=2;
        UIStackView *s=[[UIStackView alloc] initWithArrangedSubviews:@[_icon,words]]; s.spacing=9; s.alignment=UIStackViewAlignmentCenter;
        s.translatesAutoresizingMaskIntoConstraints=NO; [self.contentView addSubview:s];
        [NSLayoutConstraint activateConstraints:@[[s.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:10],[s.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-8],[s.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor]]];
        self.isAccessibilityElement=YES; self.accessibilityTraits=UIAccessibilityTraitButton;
    } return self;
}
@end

@interface VersionChooser : UIViewController <UICollectionViewDataSource,UICollectionViewDelegateFlowLayout,UISearchBarDelegate>
@property(nonatomic,copy) void (^picked)(NSString *);
@end
@implementation VersionChooser {
    UIView *_card;
    NSArray<NSDictionary *> *_rows, *_filtered;
    NSString *_group;
    UISearchBar *_search;
    UICollectionView *_grid;
    UIButton *_filter;
    UILabel *_status;
    NSString *_source;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:0.60];
    self.view.accessibilityViewIsModal=YES;

    UIControl *backdrop=[UIControl new];
    backdrop.translatesAutoresizingMaskIntoConstraints=NO;
    [backdrop addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:backdrop];

    _card=[UIView new];
    _card.backgroundColor=UIColor.secondarySystemBackgroundColor;
    _card.layer.cornerRadius=18;
    _card.layer.cornerCurve=kCACornerCurveContinuous;
    _card.layer.borderWidth=1;
    _card.layer.borderColor=[UIColor colorWithWhite:1 alpha:0.10].CGColor;
    _card.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:_card];

    UILabel *title=XyoLabel(@"Tạo instance · Chọn phiên bản",YES);
    UIButton *closeBtn=XyoButton(@"Hủy",nil,nil,^{ [self close]; });
    UIButtonConfiguration *cc=closeBtn.configuration;
    cc.contentInsets=NSDirectionalEdgeInsetsMake(6,12,6,12);
    closeBtn.configuration=cc;
    [closeBtn setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *header=[[UIStackView alloc] initWithArrangedSubviews:@[title,closeBtn]];
    header.alignment=UIStackViewAlignmentCenter; header.spacing=10;

    _search=[UISearchBar new]; _search.placeholder=@"Tìm phiên bản"; _search.delegate=self; _search.searchBarStyle=UISearchBarStyleMinimal;
    _filter=[UIButton buttonWithType:UIButtonTypeSystem]; _filter.showsMenuAsPrimaryAction=YES; _group=@"all";
    NSMutableArray *actions=[NSMutableArray array]; __weak VersionChooser *weak=self;
    for(NSString *key in @[@"all",@"release",@"snapshot",@"beta",@"alpha",@"experiment",@"april"]){
        [actions addObject:[UIAction actionWithTitle:XyoGroup(key) image:nil identifier:nil handler:^(UIAction *a){VersionChooser *s=weak; if(s){s->_group=key;[s refilter];}}]];
    }
    _filter.menu=[UIMenu menuWithTitle:@"Loại phiên bản" children:actions];
    _status=XyoLabel(@"Đang đọc danh mục…",NO);
    _status.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];

    UIStackView *bar=[[UIStackView alloc] initWithArrangedSubviews:@[_search,_filter]];
    bar.spacing=10; bar.alignment=UIStackViewAlignmentCenter;
    [_filter setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UICollectionViewFlowLayout *layout=[UICollectionViewFlowLayout new]; layout.minimumInteritemSpacing=8; layout.minimumLineSpacing=8;
    _grid=[[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _grid.backgroundColor=UIColor.clearColor;
    _grid.dataSource=self; _grid.delegate=self;
    _grid.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;
    [_grid registerClass:VersionCell.class forCellWithReuseIdentifier:@"version"];

    UIStackView *column=[[UIStackView alloc] initWithArrangedSubviews:@[header,bar,_status,_grid]];
    column.axis=UILayoutConstraintAxisVertical; column.spacing=8; column.translatesAutoresizingMaskIntoConstraints=NO;
    [_card addSubview:column];

    UILayoutGuide *g=self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *cardW=[_card.widthAnchor constraintEqualToConstant:520]; cardW.priority=999;
    NSLayoutConstraint *cardH=[_card.heightAnchor constraintEqualToAnchor:g.heightAnchor multiplier:0.88]; cardH.priority=999;
    [NSLayoutConstraint activateConstraints:@[
        [backdrop.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [backdrop.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        cardW, cardH,
        [_card.widthAnchor constraintLessThanOrEqualToAnchor:g.widthAnchor constant:-28],
        [_card.heightAnchor constraintLessThanOrEqualToAnchor:g.heightAnchor constant:-20],
        [_card.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [_card.centerYAnchor constraintEqualToAnchor:g.centerYAnchor],

        [column.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:16],
        [column.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-16],
        [column.topAnchor constraintEqualToAnchor:_card.topAnchor constant:14],
        [column.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor constant:-14]
    ]];
    [self refilter]; [self loadCatalog];
}
- (void)close {[self dismissViewControllerAnimated:YES completion:nil];}
- (void)loadCatalog {
    __weak VersionChooser *weak=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSArray *names=@[@"mojang",@"prism"];
        NSMutableArray *pair=[NSMutableArray array];
        for(NSString *n in names){[pair addObject:[NSString stringWithContentsOfURL:CacheURL(n) encoding:NSUTF8StringEncoding error:nil] ?: Bundled(n) ?: @""];}
        NSArray *rows=Rows(pair);
        if(!rows.count){pair=[@[Bundled(names[0]) ?: @"",Bundled(names[1]) ?: @""] mutableCopy];rows=Rows(pair);}
        dispatch_async(dispatch_get_main_queue(),^{VersionChooser *s=weak;if(s){s->_rows=rows;s->_source=@"Danh mục đã lưu";[s refilter];}});
        NSArray *urls=@[@"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json",@"https://meta.prismlauncher.org/v1/net.minecraft/index.json"];
        dispatch_group_t jobs=dispatch_group_create();
        NSMutableArray *updates=[@[NSNull.null,NSNull.null] mutableCopy];
        for(NSUInteger i=0;i<2;i++){
            dispatch_group_enter(jobs);
            NSURLRequest *req=[NSURLRequest requestWithURL:[NSURL URLWithString:urls[i]] cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:18];
            [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data,NSURLResponse *resp,NSError *err){
                if(!err && [(NSHTTPURLResponse *)resp statusCode]==200 && data.length<16000000){
                    NSString *v=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                    if(v){@synchronized(updates){updates[i]=v;}}
                }
                dispatch_group_leave(jobs);
            }] resume];
        }
        dispatch_group_notify(jobs,dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            NSInteger good=0; NSMutableArray *merged=pair.mutableCopy; NSArray *newRows=rows;
            for(NSUInteger i=0;i<2;i++){
                if(updates[i]==NSNull.null) continue;
                NSMutableArray *candidate=merged.mutableCopy;candidate[i]=updates[i];
                NSArray *validated=Rows(candidate); if(!validated.count) continue;
                [candidate[i] writeToURL:CacheURL(names[i]) atomically:YES encoding:NSUTF8StringEncoding error:nil];
                merged=candidate;newRows=validated;good++;
            }
            NSString *source=good==2?@"Đã cập nhật":(good?@"Một nguồn đang ngoại tuyến":@"Danh mục ngoại tuyến");
            dispatch_async(dispatch_get_main_queue(),^{VersionChooser *s=weak;if(s){s->_rows=newRows;s->_source=source;[s refilter];}});
        });
    });
}
- (void)refilter {
    NSString *q=[_search.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    _filtered=[_rows filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *v, NSDictionary *bindings){
        return ([self->_group isEqual:@"all"] || [v[@"group"] isEqual:self->_group]) && (!q.length || [v[@"id"] localizedCaseInsensitiveContainsString:q]);
    }]];
    [_filter setTitle:[NSString stringWithFormat:@"Loại · %@",XyoGroup(_group)] forState:UIControlStateNormal];
    if(_rows) _status.text=[NSString stringWithFormat:@"%lu phiên bản · %@",(unsigned long)_filtered.count,_source];
    [_grid reloadData];
}
- (void)searchBar:(UISearchBar *)s textDidChange:(NSString *)text { [self refilter]; }
- (NSInteger)collectionView:(UICollectionView *)v numberOfItemsInSection:(NSInteger)section{return _filtered.count;}
- (UICollectionViewCell *)collectionView:(UICollectionView *)v cellForItemAtIndexPath:(NSIndexPath *)path{
    VersionCell *c=[v dequeueReusableCellWithReuseIdentifier:@"version" forIndexPath:path]; NSDictionary *r=_filtered[path.item];
    c.version.text=r[@"id"]; c.group.text=XyoGroup(r[@"group"]); c.accessibilityLabel=[NSString stringWithFormat:@"%@, %@",c.version.text,c.group.text]; return c;
}
- (CGSize)collectionView:(UICollectionView *)v layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)path{
    CGFloat w=v.bounds.size.width; NSInteger cols=MAX(2,(NSInteger)((w+8)/155));
    return CGSizeMake(floor((w-(cols-1)*8)/cols),58);
}
- (void)collectionView:(UICollectionView *)v didSelectItemAtIndexPath:(NSIndexPath *)path{
    NSString *version=_filtered[path.item][@"id"];
    void (^picked)(NSString *)=self.picked;
    [self dismissViewControllerAnimated:YES completion:^{ if(picked) picked(version); }];
}
@end

void XyoPresentCatalog(UIViewController *host, void (^picked)(NSString *)){
    VersionChooser *v=[VersionChooser new]; v.picked=picked;
    v.modalPresentationStyle=UIModalPresentationOverFullScreen;
    v.modalTransitionStyle=UIModalTransitionStyleCrossDissolve;
    [host presentViewController:v animated:YES completion:nil];
}
