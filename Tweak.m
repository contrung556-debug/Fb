// FBQuickTweak v3
// Chạm nút = bật/tắt tự cuộn | Nhấn giữ = menu | Kéo = di chuyển nút
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

static double Rand01(void) { return arc4random_uniform(10000) / 10000.0; }

#pragma mark - Cài đặt

static NSUserDefaults *Defs(void) { return NSUserDefaults.standardUserDefaults; }
static double CfgMin(void)      { return [Defs() doubleForKey:@"fbq.min"]; }
static double CfgMax(void)      { return [Defs() doubleForKey:@"fbq.max"]; }
static double CfgChance(void)   { return [Defs() doubleForKey:@"fbq.chance"]; }
static NSInteger CfgLimit(void) { return [Defs() integerForKey:@"fbq.limit"]; }

static NSString *TodayKey(void) {
    NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"yyyyMMdd";
    return [f stringFromDate:NSDate.date];
}
static NSInteger LikesToday(void) {
    if (![[Defs() stringForKey:@"fbq.day"] isEqualToString:TodayKey()]) {
        [Defs() setObject:TodayKey() forKey:@"fbq.day"]; [Defs() setInteger:0 forKey:@"fbq.likes"];
    }
    return [Defs() integerForKey:@"fbq.likes"];
}
static void BumpLikes(void)  { [Defs() setInteger:LikesToday() + 1 forKey:@"fbq.likes"]; }
static void ResetLikes(void) { [Defs() setInteger:0 forKey:@"fbq.likes"]; }

static NSInteger CfgFriendLimit(void) { return [Defs() integerForKey:@"fbq.flimit"]; }
static NSInteger FriendsToday(void) {
    if (![[Defs() stringForKey:@"fbq.fday"] isEqualToString:TodayKey()]) {
        [Defs() setObject:TodayKey() forKey:@"fbq.fday"]; [Defs() setInteger:0 forKey:@"fbq.friends"];
    }
    return [Defs() integerForKey:@"fbq.friends"];
}
static void BumpFriends(void) { [Defs() setInteger:FriendsToday() + 1 forKey:@"fbq.friends"]; }

#pragma mark - Helpers

static NSString *Norm(NSString *s) { return [[s precomposedStringWithCanonicalMapping] lowercaseString] ?: @""; }

static UIWindow *HostWindow(void) {
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        if (sc.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) return w;
    }
    return nil;
}

static UIViewController *TopVC(void) {
    UIViewController *vc = HostWindow().rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

static void CollectViews(UIView *v, NSMutableArray<UIView *> *out) {
    if (v.hidden || v.alpha < 0.01) return;
    [out addObject:v];
    for (UIView *s in v.subviews) CollectViews(s, out);
}

static UIScrollView *BestScrollView(UIWindow *win) {
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    CollectViews(win, all);
    UIScrollView *best = nil; CGFloat bestArea = 0;
    for (UIView *v in all) {
        if (![v isKindOfClass:UIScrollView.class]) continue;
        UIScrollView *sv = (UIScrollView *)v;
        if (!sv.scrollEnabled) continue;
        if (sv.contentSize.height < sv.bounds.size.height * 1.2) continue;
        if (sv.contentSize.width > sv.bounds.size.width * 1.1) continue;
        CGRect r = CGRectIntersection([sv convertRect:sv.bounds toView:win], win.bounds);
        CGFloat area = r.size.width * r.size.height;
        if (area > bestArea) { bestArea = area; best = sv; }
    }
    return best;
}

#pragma mark - Video (AVPlayerLayer)

static void CollectPlayerLayers(CALayer *l, NSMutableArray<AVPlayerLayer *> *out) {
    if ([l isKindOfClass:AVPlayerLayer.class]) [out addObject:(AVPlayerLayer *)l];
    for (CALayer *s in l.sublayers) CollectPlayerLayers(s, out);
}

static CGFloat VisibleArea(UIWindow *win, CALayer *l) {
    CGRect r = CGRectIntersection([win.layer convertRect:l.bounds fromLayer:l], win.bounds);
    return r.size.width * r.size.height;
}

// Player đang chiếm nhiều diện tích màn hình nhất
static AVPlayer *VisiblePlayer(UIWindow *win) {
    NSMutableArray<AVPlayerLayer *> *ls = [NSMutableArray array];
    CollectPlayerLayers(win.layer, ls);
    AVPlayer *best = nil; CGFloat bestArea = 0;
    for (AVPlayerLayer *l in ls) {
        if (!l.player || l.hidden) continue;
        CGFloat a = VisibleArea(win, l);
        if (a > bestArea) { bestArea = a; best = l.player; }
    }
    return bestArea > 20000 ? best : nil;
}

#pragma mark - Ẩn bài tài trợ / gợi ý

static NSArray<NSString *> *Markers(void) {
    return @[@"được tài trợ", @"sponsored", @"gợi ý cho bạn", @"suggested for you", @"đề xuất cho bạn"];
}

// Chỉ xét nhãn ngắn nằm ở phần đầu bài viết để tránh ẩn nhầm bài có nội dung chứa chữ đó
static BOOL HasMarker(UIView *v, UIView *cell, int depth) {
    if (depth > 40) return NO;
    NSString *l = v.accessibilityLabel;
    if (l.length && l.length < 100) {
        CGRect r = [v convertRect:v.bounds toView:cell];
        if (r.origin.y < 90) {
            NSString *n = Norm(l);
            for (NSString *m in Markers()) if ([n containsString:m]) return YES;
        }
    }
    for (UIView *s in v.subviews) if (HasMarker(s, cell, depth + 1)) return YES;
    return NO;
}

static UICollectionView *FindFeed(UIView *v, int depth) {
    if (depth > 30) return nil;
    if ([v isKindOfClass:UICollectionView.class] && [v.accessibilityIdentifier isEqualToString:@"feed-table"])
        return (UICollectionView *)v;
    for (UIView *s in v.subviews) { UICollectionView *r = FindFeed(s, depth + 1); if (r) return r; }
    return nil;
}

static void HideSponsored(UIWindow *win, BOOL on) {
    UICollectionView *cv = FindFeed(win, 0); if (!cv) return;
    for (UICollectionViewCell *c in cv.visibleCells) {
        BOOL m = on && HasMarker(c, c, 0);
        if (c.hidden != m) c.hidden = m;
    }
}

#pragma mark - Dump

static NSString *Clip(NSString *s) {
    if (!s.length) return @"";
    s = [s stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    return s.length > 80 ? [[s substringToIndex:80] stringByAppendingString:@"…"] : s;
}

static void DumpView(UIView *v, int depth, NSMutableString *out, NSUInteger *count, UIView *skip) {
    if (v == skip || v.hidden || v.alpha < 0.01 || *count > 6000 || depth > 60) return;
    (*count)++;
    CGRect r = [v convertRect:v.bounds toView:v.window];
    NSString *pad = [@"" stringByPaddingToLength:(NSUInteger)depth * 2 withString:@" " startingAtIndex:0];
    NSMutableString *line = [NSMutableString stringWithFormat:@"%@%@ [%.0f,%.0f %.0fx%.0f]",
        pad, NSStringFromClass(v.class), r.origin.x, r.origin.y, r.size.width, r.size.height];
    if (v.isAccessibilityElement) [line appendString:@" AX"];
    if (v.accessibilityLabel.length) [line appendFormat:@" label=\"%@\"", Clip(v.accessibilityLabel)];
    if (v.accessibilityIdentifier.length) [line appendFormat:@" id=\"%@\"", Clip(v.accessibilityIdentifier)];
    if (v.accessibilityTraits & UIAccessibilityTraitSelected) [line appendString:@" SELECTED"];
    if ([v isKindOfClass:UIControl.class]) [line appendString:@" CONTROL"];
    [out appendFormat:@"%@\n", line];
    for (UIView *s in v.subviews) DumpView(s, depth + 1, out, count, skip);
}

static NSURL *WriteDump(UIView *skip) {
    UIWindow *w = HostWindow(); if (!w) return nil;
    NSMutableString *out = [NSMutableString stringWithFormat:@"FBQuick dump %@\nBundle: %@  v%@\n\n",
        NSDate.date, NSBundle.mainBundle.bundleIdentifier,
        NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]];
    NSUInteger count = 0;
    DumpView(w, 0, out, &count, skip);

    // Danh sách player video (chỉ ghi scheme/host/path, bỏ query chứa token)
    [out appendString:@"\n== PLAYER LAYERS ==\n"];
    NSMutableArray<AVPlayerLayer *> *ls = [NSMutableArray array];
    CollectPlayerLayers(w.layer, ls);
    for (AVPlayerLayer *l in ls) {
        AVPlayer *p = l.player; AVAsset *as = p.currentItem.asset;
        NSString *u = @"(không phải URL asset)";
        if ([as isKindOfClass:AVURLAsset.class]) {
            NSURL *url = ((AVURLAsset *)as).URL;
            u = [NSString stringWithFormat:@"%@://%@%@", url.scheme, url.host, url.path];
        }
        [out appendFormat:@"area=%.0f rate=%.2f dur=%.1f cur=%.1f asset=%@ url=%@\n",
            VisibleArea(w, l), p.rate, CMTimeGetSeconds(p.currentItem.duration), CMTimeGetSeconds(p.currentTime),
            NSStringFromClass(as.class), u];
    }
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"fbq_dump_%d.txt", (int)NSDate.date.timeIntervalSince1970]];
    [out writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    return [NSURL fileURLWithPath:path];
}

#pragma mark - Nhận diện nút Thích

// Nút Thích: id="cell-ufi-like-button", label dạng "Thích, 1.351 cảm xúc"
static BOOL IsLikeCandidate(NSString *ident, NSString *label, UIAccessibilityTraits traits) {
    if (traits & UIAccessibilityTraitSelected) return NO;
    NSString *l = Norm(label);
    for (NSString *bad in @[@"đã thích", @"bỏ thích", @"liked", @"unlike"])
        if ([l hasPrefix:Norm(bad)]) return NO;
    if ([ident isEqualToString:@"cell-ufi-like-button"]) return YES;
    return [l hasPrefix:Norm(@"thích")] || [l hasPrefix:@"like"];
}

static NSInteger CountToday(NSString *dayKey, NSString *key) {
    if (![[Defs() stringForKey:dayKey] isEqualToString:TodayKey()]) {
        [Defs() setObject:TodayKey() forKey:dayKey]; [Defs() setInteger:0 forKey:key];
    }
    return [Defs() integerForKey:key];
}

static BOOL IsJoinGroupLabel(NSString *label) {
    NSString *l = Norm(label); if (!l.length) return NO;
    for (NSString *bad in @[@"hủy", @"huỷ", @"cancel", @"rời", @"leave", @"chờ", @"pending", @"đã ",
                            @"cuộc gọi", @"call", @"phòng", @"room", @"sự kiện", @"event", @"live", @"trực tiếp"])
        if ([l containsString:Norm(bad)]) return NO;
    return [l hasPrefix:Norm(@"tham gia")] || [l hasPrefix:@"join"];
}

static BOOL IsAddFriendLabel(NSString *label) {
    NSString *l = Norm(label); if (!l.length) return NO;
    for (NSString *bad in @[@"hủy", @"huỷ", @"cancel", @"đã gửi", @"sent", @"gỡ", @"remove"])
        if ([l containsString:Norm(bad)]) return NO;
    for (NSString *ok in @[@"thêm bạn bè", @"add friend", @"kết bạn"])
        if ([l hasPrefix:Norm(ok)]) return YES;
    return NO;
}

#pragma mark - Controller

@interface FBQController : NSObject
@property (nonatomic) BOOL running, likeMode, speedTouched;
@property (nonatomic) NSUInteger generation;
@property (nonatomic) CFTimeInterval lastScroll;
@property (nonatomic, strong) UIButton *button, *friendButton, *groupButton;
+ (instancetype)shared;
- (void)install;
@end

@implementation FBQController

+ (instancetype)shared {
    static FBQController *c; static dispatch_once_t t;
    dispatch_once(&t, ^{ c = [FBQController new]; });
    return c;
}

- (void)install {
    [Defs() registerDefaults:@{ @"fbq.min": @4.0, @"fbq.max": @9.0, @"fbq.chance": @35.0, @"fbq.limit": @40,
                                @"fbq.hide": @NO, @"fbq.friendBtn": @NO, @"fbq.groupBtn": @NO, @"fbq.glimit": @10, @"fbq.flimit": @15, @"fbq.reelsWait": @YES, @"fbq.speed": @1.0 }];
    [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
        UIWindow *w = HostWindow(); if (!w) return;
        if (!self.button) [self buildButton];
        if (self.button.superview != w) [w addSubview:self.button];
        [w bringSubviewToFront:self.button];
        if ([Defs() boolForKey:@"fbq.friendBtn"]) {
            if (!self.friendButton) [self buildFriendButton];
            if (self.friendButton.superview != w) [w addSubview:self.friendButton];
            [w bringSubviewToFront:self.friendButton];
        } else if (self.friendButton.superview) {
            [self.friendButton removeFromSuperview];
        }
        if ([Defs() boolForKey:@"fbq.groupBtn"]) {
            if (!self.groupButton) [self buildGroupButton];
            if (self.groupButton.superview != w) [w addSubview:self.groupButton];
            [w bringSubviewToFront:self.groupButton];
        } else if (self.groupButton.superview) {
            [self.groupButton removeFromSuperview];
        }
        HideSponsored(w, [Defs() boolForKey:@"fbq.hide"]);
        [self applySpeed:w];
    }];
}

- (void)applySpeed:(UIWindow *)w {
    double sp = [Defs() doubleForKey:@"fbq.speed"];
    if (fabs(sp - 1.0) < 0.01 && !self.speedTouched) return;
    NSMutableArray<AVPlayerLayer *> *ls = [NSMutableArray array];
    CollectPlayerLayers(w.layer, ls);
    for (AVPlayerLayer *l in ls) {
        AVPlayer *p = l.player;
        if (!p || p.timeControlStatus != AVPlayerTimeControlStatusPlaying) continue;
        if (fabs(p.rate - sp) > 0.01) p.rate = (float)sp;
    }
    self.speedTouched = fabs(sp - 1.0) > 0.01;
}

- (void)buildGroupButton {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(UIScreen.mainScreen.bounds.size.width - 64, 340, 48, 48);
    b.layer.cornerRadius = 24;
    b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
    [b setTitle:@"👥+" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16];
    [b addTarget:self action:@selector(joinGroupOnce) forControlEvents:UIControlEventTouchUpInside];
    [b addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)]];
    self.groupButton = b;
}

- (void)buildFriendButton {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(UIScreen.mainScreen.bounds.size.width - 64, 280, 48, 48);
    b.layer.cornerRadius = 24;
    b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
    [b setTitle:@"👤+" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16];
    [b addTarget:self action:@selector(addFriendOnce) forControlEvents:UIControlEventTouchUpInside];
    [b addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)]];
    self.friendButton = b;
}

- (void)buildButton {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(UIScreen.mainScreen.bounds.size.width - 64, 220, 48, 48);
    b.layer.cornerRadius = 24;
    b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
    [b addTarget:self action:@selector(onTap) forControlEvents:UIControlEventTouchUpInside];
    [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onLong:)]];
    [b addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)]];
    self.button = b;
    [self refreshTitle];
}

- (void)refreshTitle {
    NSString *t = self.running ? @"⏸" : @"▶︎";
    if (self.likeMode) t = [t stringByAppendingString:@"♥"];
    [self.button setTitle:t forState:UIControlStateNormal];
    self.button.titleLabel.font = [UIFont systemFontOfSize:self.likeMode ? 16 : 20];
}

- (void)setRunning:(BOOL)running {
    _running = running; self.generation++; [self refreshTitle];
    if (running) [self scheduleNext];
}

- (void)onTap { self.running = !self.running; }

- (void)onLong:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    [self showMenu];
}

- (void)onPan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view; CGPoint p = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + p.x, v.center.y + p.y);
    [g setTranslation:CGPointZero inView:v.superview];
}

- (void)toast:(NSString *)text {
    UIWindow *w = HostWindow(); if (!w) return;
    UILabel *l = [UILabel new];
    l.text = text; l.textAlignment = NSTextAlignmentCenter;
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    l.textColor = UIColor.whiteColor;
    l.backgroundColor = [UIColor colorWithWhite:0 alpha:0.75];
    l.layer.cornerRadius = 10; l.clipsToBounds = YES;
    CGFloat wd = MIN(w.bounds.size.width - 40, [l sizeThatFits:CGSizeMake(300, 28)].width + 24);
    l.frame = CGRectMake((w.bounds.size.width - wd) / 2, w.bounds.size.height - 150, wd, 28);
    [w addSubview:l];
    [UIView animateWithDuration:0.4 delay:1.6 options:0 animations:^{ l.alpha = 0; }
                     completion:^(BOOL f) { [l removeFromSuperview]; }];
}

#pragma mark Menu

- (void)addToggle:(NSString *)title key:(NSString *)key to:(UIAlertController *)a {
    NSString *t = [NSString stringWithFormat:@"%@: %@", title, [Defs() boolForKey:key] ? @"BẬT" : @"TẮT"];
    [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [Defs() setBool:![Defs() boolForKey:key] forKey:key];
    }]];
}

- (void)showMenu {
    self.running = NO;
    NSString *msg = [NSString stringWithFormat:@"Like hôm nay: %ld/%ld", (long)LikesToday(), (long)CfgLimit()];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"FBQuick" message:msg
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = self.button;
    a.popoverPresentationController.sourceRect = self.button.bounds;

    [a addAction:[UIAlertAction actionWithTitle:(self.likeMode ? @"Tự Like: BẬT" : @"Tự Like: TẮT")
                                          style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        self.likeMode = !self.likeMode; [self refreshTitle];
    }]];
    [self addToggle:@"Ẩn bài tài trợ/gợi ý" key:@"fbq.hide" to:a];
    [self addToggle:@"Reels: chờ hết video rồi lướt" key:@"fbq.reelsWait" to:a];
    [self addToggle:@"Nút kết bạn nổi (👤+)" key:@"fbq.friendBtn" to:a];
    [self addToggle:@"Nút tham gia nhóm nổi (👥+)" key:@"fbq.groupBtn" to:a];

    double sp = [Defs() doubleForKey:@"fbq.speed"];
    [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"Tốc độ video: %gx (đổi)", sp]
                                          style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSArray *opts = @[@1.0, @1.25, @1.5, @2.0, @0.75];
        NSUInteger i = 0;
        for (NSUInteger k = 0; k < opts.count; k++) if (fabs([opts[k] doubleValue] - sp) < 0.01) i = k;
        double nx = [opts[(i + 1) % opts.count] doubleValue];
        [Defs() setDouble:nx forKey:@"fbq.speed"];
        [self toast:[NSString stringWithFormat:@"Tốc độ video: %gx", nx]];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cài đặt số (thời gian, xác suất, giới hạn)…"
                                          style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self showNumbers]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Dump cây view (gửi cho dev)" style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *x) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            NSURL *url = WriteDump(self.button); if (!url) return;
            UIActivityViewController *s = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
            s.popoverPresentationController.sourceView = self.button;
            [TopVC() presentViewController:s animated:YES completion:nil];
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đặt lại bộ đếm Like" style:UIAlertActionStyleDestructive
                                        handler:^(UIAlertAction *x) { ResetLikes(); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [TopVC() presentViewController:a animated:YES completion:nil];
}

- (void)showNumbers {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Cài đặt số" message:nil
                                                        preferredStyle:UIAlertControllerStyleAlert];
    NSArray *fields = @[
        @[@"Chờ tối thiểu (giây)", [NSString stringWithFormat:@"%g", CfgMin()]],
        @[@"Chờ tối đa (giây)",    [NSString stringWithFormat:@"%g", CfgMax()]],
        @[@"Xác suất Like (%)",    [NSString stringWithFormat:@"%g", CfgChance()]],
        @[@"Giới hạn Like/ngày",   [NSString stringWithFormat:@"%ld", (long)CfgLimit()]],
    ];
    for (NSArray *f in fields) {
        [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.placeholder = f[0]; tf.text = f[1]; tf.keyboardType = UIKeyboardTypeDecimalPad;
        }];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        double mn = MAX(1.0, a.textFields[0].text.doubleValue);
        double mx = MAX(mn + 0.5, a.textFields[1].text.doubleValue);
        double ch = MIN(100.0, MAX(0.0, a.textFields[2].text.doubleValue));
        NSInteger lim = MIN(500, MAX(0, a.textFields[3].text.integerValue));
        [Defs() setDouble:mn forKey:@"fbq.min"]; [Defs() setDouble:mx forKey:@"fbq.max"];
        [Defs() setDouble:ch forKey:@"fbq.chance"]; [Defs() setInteger:lim forKey:@"fbq.limit"];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [TopVC() presentViewController:a animated:YES completion:nil];
}

#pragma mark Vòng lặp

- (void)scheduleNext {
    if (!self.running) return;
    NSUInteger gen = self.generation;
    UIWindow *w = HostWindow();
    UIScrollView *sv = w ? BestScrollView(w) : nil;
    BOOL reels = [Defs() boolForKey:@"fbq.reelsWait"] && sv.isPagingEnabled;
    NSTimeInterval d = reels ? 0.4 : CfgMin() + (CfgMax() - CfgMin()) * Rand01();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.running || gen != self.generation) return;
        [self tickReels:reels];
        [self scheduleNext];
    });
}

- (void)tickReels:(BOOL)reels {
    UIWindow *win = HostWindow(); if (!win) return;
    UIScrollView *sv = BestScrollView(win); if (!sv) return;
    if (sv.isTracking || sv.isDragging || sv.isDecelerating) return;

    CFTimeInterval now = CACurrentMediaTime();
    if (reels) {                                   // đợi video chạy gần hết mới lướt
        if (now - self.lastScroll < 1.5) return;
        AVPlayer *p = VisiblePlayer(win);
        double dur = p ? CMTimeGetSeconds(p.currentItem.duration) : NAN;
        if (isfinite(dur) && dur > 0) {
            if (dur - CMTimeGetSeconds(p.currentTime) > 0.9) return;
        } else if (now - self.lastScroll < MAX(CfgMin(), 6.0)) {
            return;                                // không đọc được độ dài video -> dùng theo thời gian
        }
    }

    CGFloat h = sv.bounds.size.height;
    CGFloat step = sv.isPagingEnabled ? h : h * (0.6 + 0.3 * Rand01());
    CGFloat maxY = sv.contentSize.height + sv.adjustedContentInset.bottom - h;
    CGFloat y = MIN(sv.contentOffset.y + step, maxY);
    if (y <= sv.contentOffset.y + 1) return;
    self.lastScroll = now;

    [UIView animateWithDuration:0.6 delay:0 options:UIViewAnimationOptionCurveEaseInOut
                     animations:^{ sv.contentOffset = CGPointMake(sv.contentOffset.x, y); }
                     completion:nil];

    if (self.likeMode && !reels && Rand01() * 100.0 < CfgChance() && LikesToday() < CfgLimit()) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.9 + Rand01()) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ if (self.running) [self tryLike]; });
    }
}

#pragma mark Kết bạn (mỗi lần chạm = 1 người)

- (void)addFriendOnce {
    [self tapOnce:^BOOL(NSString *l) { return IsAddFriendLabel(l); }
        notFound:@"Không thấy nút Thêm bạn bè trên màn hình" done:@"Đã gửi lời mời"
          dayKey:@"fbq.fday" countKey:@"fbq.friends" limit:CfgFriendLimit()];
}

- (void)joinGroupOnce {
    [self tapOnce:^BOOL(NSString *l) { return IsJoinGroupLabel(l); }
        notFound:@"Không thấy nút Tham gia trên màn hình" done:@"Đã bấm tham gia"
          dayKey:@"fbq.gday" countKey:@"fbq.groups" limit:[Defs() integerForKey:@"fbq.glimit"]];
}

// Bấm đúng 1 nút (ở trên cùng màn hình) khớp bộ lọc; có giới hạn theo ngày.
- (void)tapOnce:(BOOL (^)(NSString *))matcher notFound:(NSString *)notFound done:(NSString *)done
         dayKey:(NSString *)dayKey countKey:(NSString *)countKey limit:(NSInteger)limit {
    if (CountToday(dayKey, countKey) >= limit) {
        [self toast:[NSString stringWithFormat:@"Đủ %ld lượt hôm nay", (long)limit]]; return;
    }
    UIWindow *win = HostWindow(); if (!win) return;
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    CollectViews(win, all);

    CGRect zone = UIEdgeInsetsInsetRect(win.bounds, UIEdgeInsetsMake(100, 0, 60, 0));
    UIView *best = nil; CGFloat bestY = CGFLOAT_MAX;
    for (UIView *v in all) {
        if (v == self.button || v == self.friendButton || v == self.groupButton) continue;
        if (!(v.isAccessibilityElement || [v isKindOfClass:UIControl.class])) continue;
        if (!matcher(v.accessibilityLabel)) continue;
        CGRect r = [v convertRect:v.bounds toView:win];
        CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
        if (!CGRectContainsPoint(zone, c)) continue;
        if (c.y < bestY) { bestY = c.y; best = v; }
    }
    if (!best) { [self toast:notFound]; return; }

    NSString *before = best.accessibilityLabel;
    BOOL ok = [best accessibilityActivate];
    if (!ok && [best isKindOfClass:UIControl.class])
        [(UIControl *)best sendActionsForControlEvents:UIControlEventTouchUpInside];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        BOOL changed = best.window == nil || best.hidden ||
                       ![before isEqualToString:best.accessibilityLabel ?: @""];
        if (changed) {
            NSInteger n = CountToday(dayKey, countKey) + 1;
            [Defs() setInteger:n forKey:countKey];
            [self toast:[NSString stringWithFormat:@"%@ ✓ (%ld/%ld)", done, (long)n, (long)limit]];
        } else {
            [self toast:@"Đã bấm nhưng chưa đổi trạng thái"];
        }
        NSLog(@"[FBQ] tapOnce activate=%d changed=%d label=%@", ok, changed, before);
    });
}

#pragma mark Like

- (void)tryLike {
    UIWindow *win = HostWindow(); if (!win) return;
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    CollectViews(win, all);

    CGRect zone = UIEdgeInsetsInsetRect(win.bounds, UIEdgeInsetsMake(110, 0, 90, 0));
    UIView *best = nil; CGFloat bestDist = CGFLOAT_MAX;
    for (UIView *v in all) {
        if (v == self.button) continue;
        if (!(v.isAccessibilityElement || v.accessibilityIdentifier.length)) continue;
        if (!IsLikeCandidate(v.accessibilityIdentifier, v.accessibilityLabel, v.accessibilityTraits)) continue;
        CGRect r = [v convertRect:v.bounds toView:win];
        CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
        if (!CGRectContainsPoint(zone, c)) continue;
        CGFloat dist = fabs(c.y - CGRectGetMidY(win.bounds));
        if (dist < bestDist) { bestDist = dist; best = v; }
    }
    if (!best) { [self toast:@"Không thấy nút Thích"]; return; }

    NSString *before = best.accessibilityLabel;
    BOOL ok = [best accessibilityActivate];
    if (!ok && [best isKindOfClass:UIControl.class])
        [(UIControl *)best sendActionsForControlEvents:UIControlEventTouchUpInside];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        BOOL changed = ![before isEqualToString:best.accessibilityLabel ?: @""] ||
                       (best.accessibilityTraits & UIAccessibilityTraitSelected);
        if (changed) {
            BumpLikes();
            [self toast:[NSString stringWithFormat:@"Đã Like ✓ (%ld/%ld)", (long)LikesToday(), (long)CfgLimit()]];
        } else {
            [self toast:@"Đã bấm nhưng chưa đổi trạng thái"];
        }
        NSLog(@"[FBQ] like activate=%d changed=%d label=%@", ok, changed, before);
    });
}

@end

#pragma mark - Entry

__attribute__((constructor)) static void FBQInit(void) {
    __block id obs = [NSNotificationCenter.defaultCenter
        addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
            [NSNotificationCenter.defaultCenter removeObserver:obs];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                [[FBQController shared] install];
            });
        }];
}