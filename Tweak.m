#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <math.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/nlist.h>
#import <string.h>
#import <stdint.h>
#import <sys/mman.h>
#import <unistd.h>

static BOOL g_longLines = NO;
static int g_hookCount = 0;
static UIWindow *gWindow = nil;
static UILabel *gStatus = nil;
static UISwitch *gSw = nil;

static NSString *const kLongLinesKey = @"8bp_longlines_enabled";

@interface BPM : NSObject
+ (void)toggle;
+ (void)toggleLines:(UISwitch *)s;
+ (void)applyHooks;
@end

@implementation BPM
+ (void)toggle {
    if (gWindow) gWindow.hidden = !gWindow.hidden;
}

+ (void)save {
    [[NSUserDefaults standardUserDefaults] setBool:g_longLines forKey:kLongLinesKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (void)toggleLines:(UISwitch *)s {
    g_longLines = s.isOn;
    [self save];
    if (gStatus) gStatus.text = [NSString stringWithFormat:@"Linhas longas: %@ | hooks: %d", g_longLines ? @"ON" : @"OFF", g_hookCount];
    NSLog(@"[8BPMOD] longLines=%d", g_longLines);
}

+ (void)applyHooks {
    extern void applyRuntimeHooks(void);
    applyRuntimeHooks();
    if (gStatus) gStatus.text = [NSString stringWithFormat:@"Linhas longas: %@ | hooks: %d", g_longLines ? @"ON" : @"OFF", g_hookCount];
}
@end

static BOOL selContains(SEL sel, const char *needle) {
    const char *n = sel_getName(sel);
    if (!n) return NO;
    char low[256]; size_t i = 0;
    for (; n[i] && i < 255; i++) { char c = n[i]; low[i] = (c >= 'A' && c <= 'Z') ? (c + 32) : c; }
    low[i] = 0;
    char nd[128]; size_t j = 0;
    for (; needle[j] && j < 127; j++) { char c = needle[j]; nd[j] = (c >= 'A' && c <= 'Z') ? (c + 32) : c; }
    nd[j] = 0;
    return strstr(low, nd) != NULL;
}

static void swizzleBool(Class cls, SEL sel, BOOL force) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || (enc[0] != 'B' && enc[0] != 'c')) return;
    IMP orig = method_getImplementation(m);
    if (!orig) return;
    IMP repl = imp_implementationWithBlock(^BOOL(id self_) {
        if (g_longLines) return force;
        return ((BOOL(*)(id,SEL))orig)(self_, sel);
    });
    method_setImplementation(m, repl);
    g_hookCount++;
    NSLog(@"[8BPMOD] hooked BOOL %s::%s -> %d", class_getName(cls), sel_getName(sel), force);
}

static void swizzleFloat(Class cls, SEL sel, float forceVal) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc || enc[0] != 'f') return;
    IMP orig = method_getImplementation(m);
    if (!orig) return;
    IMP repl = imp_implementationWithBlock(^float(id self_) {
        if (g_longLines) return forceVal;
        return ((float(*)(id,SEL))orig)(self_, sel);
    });
    method_setImplementation(m, repl);
    g_hookCount++;
    NSLog(@"[8BPMOD] hooked float %s::%s -> %f", class_getName(cls), sel_getName(sel), forceVal);
}

void applyRuntimeHooks(void) {
    @try {
        unsigned int count = 0;
        Class *classes = objc_copyClassList(&count);
        int before = g_hookCount;
        for (unsigned int i = 0; i < count; i++) {
            Class cls = classes[i];
            const char *cn = class_getName(cls);
            if (!cn) continue;
            // filtro leve: evita varrer tudo sem necessidade
            // ainda varremos, mas só aplicamos em selectors alvo
            unsigned int mc = 0;
            Method *methods = class_copyMethodList(cls, &mc);
            for (unsigned int j = 0; j < mc; j++) {
                SEL sel = method_getName(methods[j]);
                const char *enc = method_getTypeEncoding(methods[j]);
                if (!enc) continue;
                if (selContains(sel, "set")) continue;
                if ((selContains(sel, "wideguideline") || selContains(sel, "cueballtrajectory") || selContains(sel, "showguideline")) &&
                    !selContains(sel, "noguidelines")) {
                    if (enc[0] == 'B' || enc[0] == 'c') { swizzleBool(cls, sel, YES); }
                } else if (selContains(sel, "noguidelines")) {
                    if (enc[0] == 'B' || enc[0] == 'c') { swizzleBool(cls, sel, NO); }
                } else if (selContains(sel, "guidelinerange") || selContains(sel, "guidelinelength")) {
                    if (enc[0] == 'f') { swizzleFloat(cls, sel, 99999.0f); }
                }
            }
            if (methods) free(methods);
        }
        if (classes) free(classes);
        NSLog(@"[8BPMOD] runtime hooks applied: +%d total=%d", g_hookCount - before, g_hookCount);
    } @catch (NSException *e) {
        NSLog(@"[8BPMOD] applyRuntimeHooks error: %@", e);
    }
}

static void buildMenu(UIWindow *key) {
    if (gWindow) return;
    UIWindowScene *scene = nil;
    if (@available(iOS 13.0, *)) scene = key.windowScene;

    CGRect frame = CGRectMake(20, 120, 250, 210);
    if (@available(iOS 13.0, *)) {
        if (scene) gWindow = [[UIWindow alloc] initWithWindowScene:scene];
        else gWindow = [[UIWindow alloc] initWithFrame:frame];
    } else {
        gWindow = [[UIWindow alloc] initWithFrame:frame];
    }
    gWindow.frame = frame;
    gWindow.windowLevel = UIWindowLevelAlert + 1;
    gWindow.backgroundColor = [[UIColor colorWithRed:0.08 green:0.09 blue:0.11 alpha:0.94] colorWithAlphaComponent:0.94];
    gWindow.layer.cornerRadius = 14;
    gWindow.clipsToBounds = YES;
    gWindow.hidden = YES;
    gWindow.userInteractionEnabled = YES;

    UIViewController *vc = [UIViewController new];
    gWindow.rootViewController = vc;
    UIView *v = vc.view;
    v.userInteractionEnabled = YES;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 10, 180, 26)];
    title.text = @"Calculadora"; // disfarce
    title.textColor = [UIColor colorWithRed:0.45 green:0.82 blue:1.0 alpha:1];
    title.font = [UIFont boldSystemFontOfSize:17];
    [v addSubview:title];

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(12, 30, 220, 16)];
    sub.text = @"8BP Mod v0.5 • sandbox do jogo";
    sub.textColor = [UIColor colorWithWhite:0.72 alpha:1];
    sub.font = [UIFont systemFontOfSize:10];
    [v addSubview:sub];

    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 62, 140, 24)];
    lbl.text = @"Linhas longas";
    lbl.textColor = UIColor.whiteColor;
    lbl.font = [UIFont systemFontOfSize:15];
    [v addSubview:lbl];

    gSw = [[UISwitch alloc] initWithFrame:CGRectMake(180, 58, 60, 30)];
    gSw.on = g_longLines;
    [gSw addTarget:[BPM class] action:@selector(toggleLines:) forControlEvents:UIControlEventValueChanged];
    [v addSubview:gSw];

    UIButton *apply = [UIButton buttonWithType:UIButtonTypeSystem];
    apply.frame = CGRectMake(12, 100, 226, 34);
    apply.backgroundColor = [UIColor colorWithRed:0.12 green:0.55 blue:0.95 alpha:0.95];
    apply.layer.cornerRadius = 8;
    [apply setTitle:@"Aplicar hooks" forState:UIControlStateNormal];
    [apply setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [apply addTarget:[BPM class] action:@selector(applyHooks) forControlEvents:UIControlEventTouchUpInside];
    [v addSubview:apply];

    gStatus = [[UILabel alloc] initWithFrame:CGRectMake(12, 142, 226, 56)];
    gStatus.numberOfLines = 0;
    gStatus.font = [UIFont systemFontOfSize:11];
    gStatus.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    gStatus.text = [NSString stringWithFormat:@"Linhas longas: %@ | hooks: %d\nToque C= para abrir/fechar.", g_longLines ? @"ON" : @"OFF", g_hookCount];
    [v addSubview:gStatus];

    // botão flutuante (disfarce calculadora)
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake([UIScreen mainScreen].bounds.size.width - 62, 140, 48, 48);
    btn.backgroundColor = [UIColor colorWithRed:0.14 green:0.14 blue:0.16 alpha:0.95];
    btn.layer.cornerRadius = 12;
    btn.layer.borderWidth = 1;
    btn.layer.borderColor = [UIColor colorWithRed:0.45 green:0.82 blue:1.0 alpha:0.8].CGColor;
    [btn setTitle:@"C=" forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [btn setTitleColor:[UIColor colorWithRed:0.45 green:0.82 blue:1.0 alpha:1] forState:UIControlStateNormal];
    [btn addTarget:[BPM class] action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    [key addSubview:btn];

    gWindow.hidden = NO; // mostra ao abrir pra confirmar que carregou
    NSLog(@"[8BPMOD] menu ready v0.5");
}

static volatile BOOL g_blockExit = NO;
static void (*orig_exit)(int) = NULL;
static void (*orig_abort)(void) = NULL;
static void (*orig__exit)(int) = NULL;

static void my_exit(int code) {
    if (g_blockExit) { NSLog(@"[8BPMOD] blocked exit(%d)", code); while(1){sleep(3600);} }
    if (orig_exit) orig_exit(code);
}
static void my_abort(void) {
    if (g_blockExit) { NSLog(@"[8BPMOD] blocked abort()"); while(1){sleep(3600);} }
    if (orig_abort) orig_abort();
}
static void my__exit(int code) {
    if (g_blockExit) { NSLog(@"[8BPMOD] blocked _exit(%d)", code); while(1) { sleep(3600); } }
    if (orig__exit) orig__exit(code);
}

static void rebind_symbol(const char *name, void *replacement, void **original) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const struct mach_header_64 *header = (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (!header || header->magic != MH_MAGIC_64) continue;
        intptr_t slide = _dyld_get_image_vmaddr_slide(i);

        struct load_command *lc = (struct load_command *)((uint8_t *)header + sizeof(struct mach_header_64));
        struct symtab_command *symtab = NULL;
        struct segment_command_64 *linkedit = NULL;
        struct segment_command_64 *data_seg = NULL;
        struct nlist_64 *symtab_ptr = NULL;
        char *strtab_ptr = NULL;

        for (uint32_t j = 0; j < header->ncmds; j++) {
            if (lc->cmd == LC_SYMTAB) symtab = (struct symtab_command *)lc;
            else if (lc->cmd == LC_SEGMENT_64) {
                struct segment_command_64 *seg = (struct segment_command_64 *)lc;
                if (strcmp(seg->segname, "__LINKEDIT") == 0) linkedit = seg;
                if (strcmp(seg->segname, "__DATA") == 0 || strcmp(seg->segname, "__DATA_CONST") == 0) {
                    // scan this data segment for lazy/nonlazy pointers
                }
            }
            lc = (struct load_command *)((uint8_t *)lc + lc->cmdsize);
        }
        if (!symtab || !linkedit) continue;
        uintptr_t linkedit_base = (uintptr_t)slide + linkedit->vmaddr - linkedit->fileoff;
        symtab_ptr = (struct nlist_64 *)(linkedit_base + symtab->symoff);
        strtab_ptr = (char *)(linkedit_base + symtab->stroff);

        // walk load commands again for sections
        lc = (struct load_command *)((uint8_t *)header + sizeof(struct mach_header_64));
        for (uint32_t j = 0; j < header->ncmds; j++) {
            if (lc->cmd == LC_SEGMENT_64) {
                struct segment_command_64 *seg = (struct segment_command_64 *)lc;
                struct section_64 *sec = (struct section_64 *)((uint8_t *)seg + sizeof(struct segment_command_64));
                for (uint32_t k = 0; k < seg->nsects; k++) {
                    uint32_t type = sec[k].flags & SECTION_TYPE;
                    if (type != S_LAZY_SYMBOL_POINTERS && type != S_NON_LAZY_SYMBOL_POINTERS) continue;
                    uint32_t *indirect = (uint32_t *)(linkedit_base + sec[k].reserved1);
                    void **bindings = (void **)((uintptr_t)slide + sec[k].addr);
                    uint32_t nslots = (uint32_t)(sec[k].size / sizeof(void *));
                    for (uint32_t sidx = 0; sidx < nslots; sidx++) {
                        uint32_t sym_index = indirect[sidx];
                        if (sym_index == INDIRECT_SYMBOL_ABS || sym_index == INDIRECT_SYMBOL_LOCAL ||
                            sym_index == (INDIRECT_SYMBOL_LOCAL | INDIRECT_SYMBOL_ABS)) continue;
                        if (sym_index >= symtab->nsyms) continue;
                        uint32_t strx = symtab_ptr[sym_index].n_un.n_strx;
                        if (strx == 0) continue;
                        const char *symname = strtab_ptr + strx;
                        if (!symname) continue;
                        // symbols look like "_exit"
                        if (strcmp(symname, name) == 0 || (symname[0] == '_' && strcmp(symname + 1, name) == 0)) {
                            if (original && !*original) *original = bindings[sidx];
                            vm_prot_t prot = VM_PROT_READ | VM_PROT_WRITE;
                            mprotect((void *)((uintptr_t)bindings & ~0xFFFUL), 0x4000, prot);
                            bindings[sidx] = replacement;
                            NSLog(@"[8BPMOD] rebound %s in image %u slot %u", name, i, sidx);
                        }
                    }
                }
            }
            lc = (struct load_command *)((uint8_t *)lc + lc->cmdsize);
        }
    }
}

static void installSideloadBypass(void) {
    @try {
        // ativa bloqueio de exit após 5s (deixa boot normal)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            g_blockExit = YES;
            NSLog(@"[8BPMOD] exit-block armed");
        });

        Class ac = objc_getClass("UIAlertController");
        if (ac) {
            SEL sel = @selector(alertControllerWithTitle:message:preferredStyle:);
            Method m = class_getClassMethod(ac, sel);
            if (m) {
                IMP orig = method_getImplementation(m);
                IMP repl = imp_implementationWithBlock(^id(id cls, NSString *title, NSString *message, long style) {
                    NSString *msg = [(message ?: @"") lowercaseString];
                    NSString *ttl = [(title ?: @"") lowercaseString];
                    BOOL bad = ([msg containsString:@"unofficial"] || [msg containsString:@"cannot be installed"] ||
                                [msg containsString:@"not installed from"] ||
                                ([msg containsString:@"app store"] && ([msg containsString:@"install"] || [msg containsString:@"official"])) ||
                                [ttl containsString:@"unofficial"]);
                    if (bad) {
                        NSLog(@"[8BPMOD] blocked sideload alert: %@ | %@", title, message);
                        g_blockExit = YES;
                        return ((id(*)(id,SEL,NSString*,NSString*,long))orig)(cls, sel, @"", @"", style);
                    }
                    return ((id(*)(id,SEL,NSString*,NSString*,long))orig)(cls, sel, title, message, style);
                });
                method_setImplementation(m, repl);
                NSLog(@"[8BPMOD] sideload alert hook installed");
            }
        }

        // rebind C-level exit/abort/_exit
        rebind_symbol("exit", (void *)my_exit, (void **)&orig_exit);
        rebind_symbol("_exit", (void *)my__exit, (void **)&orig__exit);
        rebind_symbol("abort", (void *)my_abort, (void **)&orig_abort);
        // also resolve originals if not rebound
        if (!orig_exit) orig_exit = (void(*)(int))dlsym(RTLD_DEFAULT, "exit");
        if (!orig__exit) orig__exit = (void(*)(int))dlsym(RTLD_DEFAULT, "_exit");
        if (!orig_abort) orig_abort = (void(*)(void))dlsym(RTLD_DEFAULT, "abort");
        Class ui = objc_getClass("UIApplication");
        if (ui) {
            SEL t1 = NSSelectorFromString(@"terminateWithSuccess");
            Method m1 = class_getInstanceMethod(ui, t1);
            if (m1) {
                IMP o1 = method_getImplementation(m1);
                method_setImplementation(m1, imp_implementationWithBlock(^void(id self_) {
                    if (g_blockExit) { NSLog(@"[8BPMOD] blocked terminateWithSuccess"); return; }
                    ((void(*)(id,SEL))o1)(self_, t1);
                }));
                NSLog(@"[8BPMOD] hooked terminateWithSuccess");
            }
        }
    } @catch (NSException *e) {
        NSLog(@"[8BPMOD] sideloadBypass error: %@", e);
    }
}

__attribute__((constructor))
static void entry(void) {
    // nada pesado no constructor: só agenda UI
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try {
            @try {
                g_longLines = [[NSUserDefaults standardUserDefaults] boolForKey:kLongLinesKey];
            } @catch (__unused NSException *e) {
                g_longLines = NO;
            }
            NSLog(@"[8BPMOD] loaded v0.5 longLines=%d", g_longLines);
            installSideloadBypass();

            UIWindow *key = nil;
            if (@available(iOS 13.0, *)) {
                for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                    if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                    UIWindowScene *ws = (UIWindowScene *)scene;
                    if (ws.activationState != UISceneActivationStateForegroundActive) continue;
                    for (UIWindow *w in ws.windows) {
                        if (w.isKeyWindow) { key = w; break; }
                    }
                    if (key) break;
                }
                if (!key) {
                    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                        UIWindowScene *ws = (UIWindowScene *)scene;
                        for (UIWindow *w in ws.windows) { key = w; if (key) break; }
                        if (key) break;
                    }
                }
            }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            if (!key) key = [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
            if (key) buildMenu(key);
            else NSLog(@"[8BPMOD] no keyWindow yet");
        } @catch (NSException *e) {
            NSLog(@"[8BPMOD] entry error: %@", e);
        }
    });
}
