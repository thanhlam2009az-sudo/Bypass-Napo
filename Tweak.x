// ZakaNoKey - bypass man hinh nhap key cho NAPO-ESP-FF-DS (bundle: kgf.napo.vip.ff.ds)
//
// Y tuong: app nay obfuscate (class/selector/string deu dung luc runtime) nen patch
// tinh rat de crash. Thay vao do minh lam viec o tang runtime:
//   1. Tim class co class-method +sharedHackView (menu ESP that cua app)
//   2. Lay instance roi dat lam rootViewController -> bo qua toan bo man hinh key
//   3. Swizzle cac method BOOL lien quan toi auth tren class do -> luon tra YES
//      (chi nhung ten kieu isAuthorized/isValid/isPremium..., KHONG dung toi isExpired)
//
// Khong can biet ten class that (no duoc sinh ra luc runtime, ten la chuoi hex).

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma mark - helpers

static UIWindow *ZakaMainWindow(void) {
    UIWindow *fallback = nil;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (!fallback) fallback = w;
        if (w.isKeyWindow) return w;
    }
    return fallback;
}

static BOOL ZakaShouldForceYes(NSString *selName) {
    NSString *low = [selName lowercaseString];

    // Khong bao gio ep YES cho may cai nay, ep la hong logic
    NSArray *blocklist = @[@"expire", @"logout", @"invalid", @"error", @"fail",
                           @"running", @"hidden", @"isstarting", @"stopping"];
    for (NSString *b in blocklist) {
        if ([low containsString:b]) return NO;
    }

    NSArray *allow = @[@"isvalid", @"validate", @"authorized", @"authorised",
                       @"islogged", @"loggedin", @"islogin", @"license",
                       @"licensed", @"premium", @"isvip", @"unlock", @"isactive",
                       @"activated", @"isauthenticated", @"hasaccess", @"allowed"];
    for (NSString *a in allow) {
        if ([low containsString:a]) return YES;
    }
    return NO;
}

// Ep moi method BOOL "co ve la check quyen" cua class tra ve YES
static void ZakaForceBoolMethods(Class cls) {
    if (!cls) return;
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    for (unsigned int i = 0; i < count; i++) {
        Method m = methods[i];
        SEL sel = method_getName(m);
        const char *types = method_getTypeEncoding(m);
        if (!types || (types[0] != 'B' && types[0] != 'c')) continue;

        NSString *name = NSStringFromSelector(sel);
        if (!ZakaShouldForceYes(name)) continue;

        IMP imp = imp_implementationWithBlock(^BOOL(id _self) { return YES; });
        method_setImplementation(m, imp);
        NSLog(@"[ZakaNoKey] forced YES -> -[%@ %@]", NSStringFromClass(cls), name);
    }
    free(methods);
}

static Class ZakaFindClassWithClassMethod(SEL sel) {
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    Class found = Nil;
    for (unsigned int i = 0; i < count; i++) {
        Class cls = classes[i];
        if (!cls) continue;
        if (class_getClassMethod(cls, sel)) { found = cls; break; }
        // phong xa: co khi la instance method
        if (class_getInstanceMethod(cls, sel)) { found = cls; break; }
    }
    free(classes);
    return found;
}

static id ZakaCallGetter(Class cls, SEL sel) {
    if (!cls) return nil;
    if (class_getClassMethod(cls, sel)) {
        id (*fn)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
        return fn((id)cls, sel);
    }
    if (class_getInstanceMethod(cls, sel)) {
        id obj = ((id (*)(id, SEL))objc_msgSend)((id)[cls alloc], sel_registerName("init"));
        id (*fn)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
        return fn(obj, sel);
    }
    return nil;
}

static UIViewController *ZakaWrapViewController(id obj) {
    if (!obj) return nil;
    if ([obj isKindOfClass:[UIViewController class]]) return (UIViewController *)obj;

    if ([obj isKindOfClass:[UIView class]]) {
        UIViewController *vc = [[UIViewController alloc] init];
        UIView *v = (UIView *)obj;
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [vc.view addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [v.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
            [v.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor],
            [v.topAnchor constraintEqualToAnchor:vc.view.topAnchor],
            [v.bottomAnchor constraintEqualToAnchor:vc.view.bottomAnchor],
        ]];
        return vc;
    }
    return nil;
}

#pragma mark - bypass

static UIViewController *gInstalled = nil;

static void ZakaInstallHackView(int attempt);

static void ZakaScheduleRetry(int attempt) {
    if (attempt > 20) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        ZakaInstallHackView(attempt + 1);
    });
}

static void ZakaInstallHackView(int attempt) {
    UIWindow *win = ZakaMainWindow();
    if (!win) { ZakaScheduleRetry(attempt); return; }

    // da cai roi va van dang hien thi -> thoi
    if (gInstalled && win.rootViewController &&
        [win.rootViewController isKindOfClass:[UINavigationController class]] &&
        ((UINavigationController *)win.rootViewController).viewControllers.firstObject == gInstalled) {
        return;
    }

    SEL sharedSel = NSSelectorFromString(@"sharedHackView");
    Class cls = ZakaFindClassWithClassMethod(sharedSel);
    if (!cls) {
        NSLog(@"[ZakaNoKey] chua tim thay class co sharedHackView (lan %d)", attempt);
        ZakaScheduleRetry(attempt);
        return;
    }

    NSLog(@"[ZakaNoKey] tim thay class: %@", NSStringFromClass(cls));
    ZakaForceBoolMethods(cls);
    for (Class c = cls; c && c != [NSObject class]; c = class_getSuperclass(c)) {
        ZakaForceBoolMethods(c);
    }

    id hack = ZakaCallGetter(cls, sharedSel);
    if (!hack) {
        // thu class method khac neu co
        SEL alt = NSSelectorFromString(@"hackViewClass");
        Class altCls = ZakaFindClassWithClassMethod(alt);
        if (altCls) {
            id obj = ZakaCallGetter(altCls, alt);
            if ([obj isKindOfClass:[UIViewController class]]) hack = obj;
        }
    }

    UIViewController *vc = ZakaWrapViewController(hack);
    if (!vc) {
        NSLog(@"[ZakaNoKey] sharedHackView tra nil (dang bi gate) - thu lai");
        ZakaScheduleRetry(attempt);
        return;
    }

    gInstalled = vc;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.navigationBar.hidden = YES;
    [win setRootViewController:nav];
    [win makeKeyAndVisible];
    NSLog(@"[ZakaNoKey] da dat hack view lam root - xong");
}

// Neu app tu day man hinh login len de (vi root bi doi), dat lai
static void ZakaSwizzlePresent(void) {
    Class cls = [UIViewController class];
    SEL orig = @selector(presentViewController:animated:completion:);
    SEL repl = @selector(zaka_presentViewController:animated:completion:);
    Method m1 = class_getInstanceMethod(cls, orig);
    Method m2 = class_getInstanceMethod(cls, repl);
    if (m1 && m2) method_exchangeImplementations(m1, m2);
}

@interface UIViewController (ZakaNoKey)
@end

@implementation UIViewController (ZakaNoKey)
- (void)zaka_presentViewController:(UIViewController *)vc animated:(BOOL)animated completion:(void (^)(void))completion {
    [self zaka_presentViewController:vc animated:animated completion:completion];
    if (!gInstalled) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            ZakaInstallHackView(0);
        });
    }
}
@end

#pragma mark - entry

__attribute__((constructor)) static void ZakaNoKeyInit(void) {
    NSLog(@"[ZakaNoKey] loaded");
    ZakaSwizzlePresent();

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *n) {
        ZakaInstallHackView(0);
    }];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        ZakaInstallHackView(0);
    });
}
