#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <math.h>

static BOOL g_longLines = YES;
static UIWindow *gWindow = nil;

@interface BPM : NSObject
+ (void)toggle;
+ (void)toggleLines:(UISwitch *)s;
@end
@implementation BPM
+ (void)toggle { if (gWindow) gWindow.hidden = !gWindow.hidden; }
+ (void)toggleLines:(UISwitch *)s { g_longLines = s.isOn; NSLog(@"[8BPMOD] longLines=%d", g_longLines); }
@end

static void buildMenu(UIWindow *key) {
    if (gWindow) return;
    UIWindowScene *scene = key.windowScene;
    if (scene) gWindow = [[UIWindow alloc] initWithWindowScene:scene];
    else gWindow = [[UIWindow alloc] initWithFrame:CGRectMake(20,120,230,190)];
    gWindow.frame = CGRectMake(20,120,230,190);
    gWindow.windowLevel = UIWindowLevelAlert + 1;
    gWindow.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.78];
    gWindow.layer.cornerRadius = 12;
    gWindow.clipsToBounds = YES;
    gWindow.hidden = YES;
    gWindow.rootViewController = [UIViewController new];
    UIView *v = gWindow.rootViewController.view;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(10,10,210,24)];
    title.text = @"8BP Mod";
    title.textColor = [UIColor colorWithRed:0.4 green:0.8 blue:1.0 alpha:1];
    title.font = [UIFont boldSystemFontOfSize:16];
    [v addSubview:title];

    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(10,56,130,24)];
    lbl.text = @"Long Lines";
    lbl.textColor = UIColor.whiteColor;
    [v addSubview:lbl];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(160,52,60,30)];
    sw.on = g_longLines;
    [sw addTarget:[BPM class] action:@selector(toggleLines:) forControlEvents:UIControlEventValueChanged];
    [v addSubview:sw];

    UILabel *note = [[UILabel alloc] initWithFrame:CGRectMake(10,92,210,86)];
    note.numberOfLines = 0;
    note.font = [UIFont systemFontOfSize:11];
    note.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    note.text = @"Hooks runtime por nome (guideline/trajectory/range). Se a versão mudar nome interno, ajusta pelo frida_find_guidelines.js.";
    [v addSubview:note];

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake(key.bounds.size.width - 58, 120, 44, 44);
    btn.backgroundColor = [UIColor colorWithRed:0.1 green:0.6 blue:1.0 alpha:0.95];
    btn.layer.cornerRadius = 22;
    [btn setTitle:@"M" forState:UIControlStateNormal];
    [btn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [btn addTarget:[BPM class] action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    [key addSubview:btn];
}

%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            buildMenu(self);
        });
    });
}
%end

static BOOL selContains(SEL sel, const char *needle) {
    const char *n = sel_getName(sel);
    if (!n) return NO;
    char low[256]; size_t i=0; for(; n[i] && i<255; i++){ char c=n[i]; low[i]=(c>='A'&&c<='Z')?c+32:c; } low[i]=0;
    char nd[128]; size_t j=0; for(; needle[j] && j<127; j++){ char c=needle[j]; nd[j]=(c>='A'&&c<='Z')?c+32:c; } nd[j]=0;
    return strstr(low, nd) != NULL;
}

static void hookBool(Class cls, SEL sel, BOOL force) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || enc[0] != 'B' && enc[0] != 'c') return; // bool/char
    BOOL (*orig)(id, SEL) = NULL;
    MSHookMessageEx(cls, sel, (IMP)imp_implementationWithBlock(^BOOL(id self_) {
        if (g_longLines) return force;
        return orig ? orig(self_, sel) : force;
    }), (IMP *)&orig);
    NSLog(@"[8BPMOD] hooked BOOL %@::%s -> %d", cls, sel_getName(sel), force);
}

static void hookFloat(Class cls, SEL sel, float forceVal) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || enc[0] != 'f') return;
    float (*orig)(id, SEL) = NULL;
    MSHookMessageEx(cls, sel, (IMP)imp_implementationWithBlock(^float(id self_) {
        if (g_longLines) return forceVal;
        return orig ? orig(self_, sel) : forceVal;
    }), (IMP *)&orig);
    NSLog(@"[8BPMOD] hooked float %@::%s -> %f", cls, sel_getName(sel), forceVal);
}

static void applyRuntimeHooks(void) {
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    int hooked = 0;
    for (unsigned int i = 0; i < count; i++) {
        Class cls = classes[i];
        const char *cname = class_getName(cls);
        if (!cname) continue;
        unsigned int mc = 0;
        Method *methods = class_copyMethodList(cls, &mc);
        for (unsigned int j = 0; j < mc; j++) {
            SEL sel = method_getName(methods[j]);
            const char *n = sel_getName(sel);
            if (!n) continue;
            // force guideline/trajectory on
            if ((selContains(sel, "wideguideline") || selContains(sel, "cueballtrajectory") || selContains(sel, "showguideline")) &&
                !selContains(sel, "set") && !selContains(sel, "noGuidelines")) {
                const char *enc = method_getTypeEncoding(methods[j]);
                if (enc && (enc[0]=='B' || enc[0]=='c')) { hookBool(cls, sel, YES); hooked++; }
            }
            // disable "noGuidelines"
            if (selContains(sel, "noguidelines") && !selContains(sel, "set")) {
                const char *enc = method_getTypeEncoding(methods[j]);
                if (enc && (enc[0]=='B' || enc[0]=='c')) { hookBool(cls, sel, NO); hooked++; }
            }
            // extend range/length
            if ((selContains(sel, "guidelinerange") || selContains(sel, "guidelinelength")) && !selContains(sel, "set")) {
                const char *enc = method_getTypeEncoding(methods[j]);
                if (enc && enc[0]=='f') { hookFloat(cls, sel, 99999.0f); hooked++; }
            }
        }
        if (methods) free(methods);
    }
    if (classes) free(classes);
    NSLog(@"[8BPMOD] runtime hooks applied: %d", hooked);
}

%ctor {
    NSLog(@"[8BPMOD] loaded v0.2");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        applyRuntimeHooks();
    });
}
