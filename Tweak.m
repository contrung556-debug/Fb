// FBQuickTweak v2
// Chạm nút nổi = bật/tắt tự cuộn | Nhấn giữ = mở menu (cài đặt, Dump cây view) | Kéo = di chuyển nút
#import <UIKit/UIKit.h>

static double Rand01(void) { return arc4random_uniform(10000) / 10000.0; }

#pragma mark - Cài đặt (lưu trong NSUserDefaults)

static NSUserDefaults *Defs(void) { return NSUserDefaults.standardUserDefaults; }
static double CfgMin(void)    { return [Defs() doubleForKey:@"fbq.min"]; }
static double CfgMax(void)    { return [Defs() doubleForKey:@"fbq.max"]; }
static double CfgChance(void) { return [Defs() doubleForKey:@"fbq.chance"]; }   // 0..100 (%)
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

#pragma mark - Helpers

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

#pragma mark - Dump cây view (để tìm đúng nút trong bản Facebook của bạn)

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

    NSArray *els = v.accessibilityElements;
    for (id e in els) {
        if ([e isKindOfClass:UIView.class]) continue;
        CGRect fr = [e accessibilityFrame];
        [out appendFormat:@"%@  ↳elem %@ [%.0f,%.0f %.0fx%.0f] label=\"%@\" id=\"%@\"\n", pad,
            NSStringFromClass([e class]), fr.origin.x, fr.origin.y, fr.size.width, fr.size.height,
            Clip([e accessibilityLabel]), Clip([e accessibilityIdentifier])];
    }
    for (UIView *s in v.subviews) DumpView(s, depth + 1, out, count, skip);
}

static NSURL *WriteDump(UIView *skip) {
    UIWindow *w = HostWindow(); if (!w) return nil;
    NSMutableString *out = [NSMutableString stringWithFormat:@"FBQuick dump %@\nBundle: %@  v%@\n\n",
        NSDate.date, NSBundle.mainBundle.bundleIdentifier,
        NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]];
    NSUInteger count = 0;
    DumpView(w, 0, out, &count, skip);
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"fbq_dump_%d.txt", (int)NSDate.date.timeIntervalSince1970]];
    [out writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    return [NSURL fileURLWithPath:path];
}

#pragma mark - Nhận diện nút Thích

static NSString *Norm(NSString *s) { return [[s precomposedStringWithCanonicalMapping] lowercaseString] ?: @""; }

// Nút Thích của Facebook: id="cell-ufi-like-button", label dạng "Thích, 1.351 cảm xúc"
static BOOL IsLikeCandidate(NSString *ident, NSString *label, UIAccessibilityTraits traits) {
    if (traits & UIAccessibilityTraitSelected) return NO;
    NSString *l = Norm(label);
    for (NSString *bad in @[@"đã thích", @"bỏ thích", @"liked", @"unlike"])
        if ([l hasPrefix:Norm(bad)]) return NO;
    if ([ident isEqualToString:@"cell-ufi-like-button"]) return YES;
    return [l hasPrefix:Norm(@"thích")] || [l hasPrefix:@"like"];
}

#pragma mark - Controller

@interface FBQController : NSObject
@property (nonatomic) BOOL running, likeMode;
@property (nonatomic) NSUInteger generation;
@property (nonatomic, strong) UIButton *button;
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
    [Defs() registerDefaults:@{ @"fbq.min": @4.0, @"fbq.max": @9.0, @"fbq.chance": @35.0, @"fbq.limit": @40 }];
    [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *t) {
        UIWindow *w = HostWindow(); if (!w) return;
        if (!self.button) [self buildButton];
        if (self.button.superview != w) [w addSubview:self.button];
        [w bringSubviewToFront:self.button];
    }];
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

#pragma mark Menu

- (void)showMenu {
    self.running = NO;
    NSString *msg = [NSString stringWithFormat:@"Like hôm nay: %ld/%ld", (long)LikesToday(), (long)CfgLimit()];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"FBQuick" message:msg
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
    [a addAction:[UIAlertAction actionWithTitle:(self.likeMode ? @"Tắt tự Like" : @"Bật tự Like")
                                          style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        self.likeMode = !self.likeMode; [self refreshTitle];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Dump cây view (gửi cho dev)" style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *x) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            NSURL *url = WriteDump(self.button); if (!url) return;
            UIActivityViewController *s = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
            [TopVC() presentViewController:s animated:YES completion:nil];
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đặt lại bộ đếm Like" style:UIAlertActionStyleDestructive
                                        handler:^(UIAlertAction *x) { ResetLikes(); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [TopVC() presentViewController:a animated:YES completion:nil];
}

#pragma mark Vòng lặp

- (void)scheduleNext {
    if (!self.running) return;
    NSUInteger gen = self.generation;
    NSTimeInterval d = CfgMin() + (CfgMax() - CfgMin()) * Rand01();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.running || gen != self.generation) return;
        [self tick];
        [self scheduleNext];
    });
}

- (void)tick {
    UIWindow *win = HostWindow(); if (!win) return;
    UIScrollView *sv = BestScrollView(win); if (!sv) return;
    if (sv.isTracking || sv.isDragging || sv.isDecelerating) return;

    CGFloat h = sv.bounds.size.height;
    CGFloat step = sv.isPagingEnabled ? h : h * (0.6 + 0.3 * Rand01());
    CGFloat maxY = sv.contentSize.height + sv.adjustedContentInset.bottom - h;
    CGFloat y = MIN(sv.contentOffset.y + step, maxY);
    if (y <= sv.contentOffset.y + 1) return;

    [UIView animateWithDuration:0.6 delay:0 options:UIViewAnimationOptionCurveEaseInOut
                     animations:^{ sv.contentOffset = CGPointMake(sv.contentOffset.x, y); }
                     completion:nil];

    if (self.likeMode && Rand01() * 100.0 < CfgChance() && LikesToday() < CfgLimit()) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.9 + Rand01()) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ if (self.running) [self tryLike]; });
    }
}

#pragma mark Like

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

- (void)tryLike {
    UIWindow *win = HostWindow(); if (!win) return;
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    CollectViews(win, all);

    // Toạ độ theo window (UIAccessibilityConvertFrameToScreenCoordinates trả về sai trong Facebook)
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
