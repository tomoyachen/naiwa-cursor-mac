// naiwa-cursor: apply / restore a Mousecape-format .cape without Mousecape.
//
//   naiwa-cursor apply  <file.cape>   apply once
//   naiwa-cursor listen <file.cape>   apply, then re-apply after wake, display
//                                     changes and user switches (LaunchAgent)
//   naiwa-cursor reset                restore the system cursors
//   naiwa-cursor status               print "applied" or "default"
//
// Uses the same private WindowServer calls as Mousecape (mousecloak). Build
// with scripts/build_tool.sh.

#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <ImageIO/ImageIO.h>
#import <sys/xattr.h>

typedef int CGSConnectionID;
extern CGSConnectionID CGSMainConnectionID(void);
extern CGError CGSRegisterCursorWithImages(CGSConnectionID cid, const char *name, bool setGlobally, bool instantly,
                                           CGSize size, CGPoint hotSpot, NSUInteger frameCount, CGFloat frameDuration,
                                           CFArrayRef images, int *seed);
extern CGError CGSCopyRegisteredCursorImages(CGSConnectionID cid, const char *name, CGSize *size, CGPoint *hotSpot,
                                             NSUInteger *frameCount, CGFloat *frameDuration, CFArrayRef *images);
extern CGError CGSRemoveRegisteredCursor(CGSConnectionID cid, const char *name, bool removeAll);
extern CGError CGSGetRegisteredCursorDataSize(CGSConnectionID cid, const char *name, size_t *size);
extern CGError CGSGetCursorScale(CGSConnectionID cid, float *scale);
extern CGError CGSSetCursorScale(CGSConnectionID cid, float scale);
extern CGError CoreCursorUnregisterAll(CGSConnectionID cid);
extern CGError CoreCursorSet(CGSConnectionID cid, int cursorNum);

// The "coregraphics" cursors are not restored by CoreCursorUnregisterAll, so
// the system originals are copied aside before the first apply.
static NSString *const kBackupPrefix = @"com.naiwa.cursor.backup.";
static NSArray<NSString *> *SystemCursors(void) {
    // ArrowS / IBeamS are the keys macOS 26+ actually draws from.
    return @[ @"com.apple.coregraphics.Arrow", @"com.apple.coregraphics.ArrowS",
              @"com.apple.coregraphics.IBeam", @"com.apple.coregraphics.IBeamS", @"com.apple.coregraphics.IBeamXOR",
              @"com.apple.coregraphics.Alias", @"com.apple.coregraphics.Copy", @"com.apple.coregraphics.Move",
              @"com.apple.coregraphics.ArrowCtx", @"com.apple.coregraphics.Wait", @"com.apple.coregraphics.Empty" ];
}

static BOOL IsRegistered(NSString *name) {
    size_t size = 0;
    return CGSGetRegisteredCursorDataSize(CGSMainConnectionID(), name.UTF8String, &size) == kCGErrorSuccess && size > 0;
}

static BOOL CopyCursor(NSString *from, NSString *to) {
    CGSize size; CGPoint hot; NSUInteger frames; CGFloat duration; CFArrayRef images = NULL;
    if (CGSCopyRegisteredCursorImages(CGSMainConnectionID(), from.UTF8String, &size, &hot, &frames, &duration, &images) ||
        !images || CFArrayGetCount(images) == 0) {
        if (images) CFRelease(images);
        return NO;
    }
    int seed = 0;
    CGError err = CGSRegisterCursorWithImages(CGSMainConnectionID(), to.UTF8String, true, true, size, hot, frames,
                                              duration, images, &seed);
    CFRelease(images);
    return err == kCGErrorSuccess;
}

static NSString *BackupName(NSString *name) { return [kBackupPrefix stringByAppendingString:name]; }

// ArrowS / IBeamS hold the same images as Arrow / IBeam, so either backup will do.
static NSString *UsableBackup(NSString *name) {
    NSString *backup = BackupName(name);
    if (!IsRegistered(backup) && [name hasSuffix:@"S"])
        backup = BackupName([name substringToIndex:name.length - 1]);
    return IsRegistered(backup) ? backup : nil;
}

static NSArray *ImagesFromRepresentations(NSArray *reps);
static NSString *BundledCape(void);

// The cape being applied, or the bundled one, to tell our cursors from the system's.
static NSDictionary *gCursors;
static NSDictionary *CapeCursors(void) {
    if (!gCursors) gCursors = [NSDictionary dictionaryWithContentsOfFile:BundledCape()][@"Cursors"];
    return gCursors;
}

static NSData *Pixels(CGImageRef image, size_t w, size_t h) {
    NSMutableData *data = [NSMutableData dataWithLength:w * h * 4];
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(data.mutableBytes, w, h, 8, w * 4, srgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(srgb);
    if (!ctx) return nil;
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), image);
    CGContextRelease(ctx);
    return data;
}

// Whether `name` currently shows a naiwa cursor: same size and hot spot as in the
// cape, and either a fractional hot spot (macOS's are whole points; this also
// catches art from older versions) or the cape's image (compared at 32 px).
static BOOL ShowsOurCursor(NSString *name) {
    NSDictionary *c = CapeCursors()[name];
    NSArray *ours = ImagesFromRepresentations(c[@"Representations"]);
    if (ours.count == 0) return NO;
    CGSize size; CGPoint hot; NSUInteger frames; CGFloat duration; CFArrayRef images = NULL;
    if (CGSCopyRegisteredCursorImages(CGSMainConnectionID(), name.UTF8String, &size, &hot, &frames, &duration, &images) ||
        !images || CFArrayGetCount(images) == 0) {
        if (images) CFRelease(images);
        return NO;
    }
    double hx = [c[@"HotSpotX"] doubleValue], hy = [c[@"HotSpotY"] doubleValue];
    if (size.width != [c[@"PointsWide"] doubleValue] || size.height != [c[@"PointsHigh"] doubleValue] ||
        fabs(hot.x - hx) > 0.01 || fabs(hot.y - hy) > 0.01) {
        CFRelease(images);
        return NO;
    }
    if (hx != floor(hx) || hy != floor(hy)) {
        CFRelease(images);
        return YES;
    }
    NSData *a = Pixels((__bridge CGImageRef)ours[0], 32, 32);
    NSData *b = Pixels((CGImageRef)CFArrayGetValueAtIndex(images, 0), 32, 32);
    CFRelease(images);
    if (!a || !b) return NO;
    const uint8_t *pa = a.bytes, *pb = b.bytes;
    unsigned long diff = 0;
    for (NSUInteger i = 0; i < a.length; i++) diff += abs(pa[i] - pb[i]);
    return diff / a.length < 8;
}

// macOS registers some system cursors (e.g. Wait, Copy) only when first used, and
// never lets them be removed. One left showing our image can't be backed up or
// restored; it goes back to the system's only after logging out.
static NSArray<NSString *> *StuckCursors(void) {
    NSMutableArray *stuck = [NSMutableArray array];
    for (NSString *name in SystemCursors())
        if (ShowsOurCursor(name)) [stuck addObject:name];
    return stuck;
}

static void BackupSystemCursors(void) {
    for (NSString *name in SystemCursors())
        if (IsRegistered(name) && !IsRegistered(BackupName(name)) && !ShowsOurCursor(name))
            CopyCursor(name, BackupName(name));
}

static void RefreshCursor(void) {
    // Nudging the scale makes WindowServer redraw the cursor immediately.
    float scale = 1;
    CGSGetCursorScale(CGSMainConnectionID(), &scale);
    CGSSetCursorScale(CGSMainConnectionID(), scale + 0.3f);
    CGSSetCursorScale(CGSMainConnectionID(), scale);
}

static BOOL IsApplied(void) {
    for (NSString *name in SystemCursors())
        if (IsRegistered(BackupName(name))) return YES;
    return NO;
}

static BOOL Reset(void) {
    for (NSString *name in SystemCursors()) {
        NSString *backup = UsableBackup(name);
        if (backup) CopyCursor(backup, name);
    }
    // removeAll must be true, otherwise the registration is kept.
    for (NSString *name in SystemCursors())
        CGSRemoveRegisteredCursor(CGSMainConnectionID(), BackupName(name).UTF8String, true);
    BOOL ok = CoreCursorUnregisterAll(CGSMainConnectionID()) == kCGErrorSuccess;
    for (int i = 0; i < 45; i++) CoreCursorSet(CGSMainConnectionID(), i);
    RefreshCursor();
    return ok;
}

static NSArray *ImagesFromRepresentations(NSArray *reps) {
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSMutableArray *images = [NSMutableArray array];
    for (NSData *data in reps) {
        CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
        if (!src) continue;
        CGImageRef img = CGImageSourceCreateImageAtIndex(src, 0, NULL);
        CFRelease(src);
        if (!img) continue;
        CGImageRef tagged = CGImageCreateCopyWithColorSpace(img, srgb);
        [images addObject:(__bridge_transfer id)(tagged ?: CGImageRetain(img))];
        CGImageRelease(img);
    }
    CGColorSpaceRelease(srgb);
    return images;
}

static BOOL Apply(NSString *path) {
    NSDictionary *cape = [NSDictionary dictionaryWithContentsOfFile:path];
    NSDictionary *cursors = cape[@"Cursors"];
    if (![cursors isKindOfClass:NSDictionary.class] || cursors.count == 0) {
        fprintf(stderr, "not a valid .cape file: %s\n", path.UTF8String);
        return NO;
    }
    gCursors = cursors;
    Reset();
    BackupSystemCursors();
    NSUInteger failed = 0, skipped = 0;
    for (NSString *name in cursors) {
        // Without a backup this system cursor could never be restored, so leave it
        // alone; `listen` picks it up on a later apply once macOS has registered it.
        if ([SystemCursors() containsObject:name] && !UsableBackup(name) && !ShowsOurCursor(name)) {
            skipped++;
            continue;
        }
        NSDictionary *c = cursors[name];
        NSArray *images = ImagesFromRepresentations(c[@"Representations"]);
        int seed = 0;
        CGError err = images.count == 0 ? kCGErrorFailure :
            CGSRegisterCursorWithImages(CGSMainConnectionID(), name.UTF8String, true, true,
                                        CGSizeMake([c[@"PointsWide"] doubleValue], [c[@"PointsHigh"] doubleValue]),
                                        CGPointMake([c[@"HotSpotX"] doubleValue], [c[@"HotSpotY"] doubleValue]),
                                        [c[@"FrameCount"] unsignedIntegerValue] ?: 1,
                                        [c[@"FrameDuration"] doubleValue] ?: 1.0,
                                        (__bridge CFArrayRef)images, &seed);
        if (err != kCGErrorSuccess) {
            fprintf(stderr, "failed: %s (error %d)\n", name.UTF8String, err);
            failed++;
        }
    }
    RefreshCursor();
    printf("applied %s: %lu/%lu cursors", [cape[@"CapeName"] description].UTF8String,
           (unsigned long)(cursors.count - failed - skipped), (unsigned long)cursors.count);
    if (skipped) printf(" (%lu system cursors not registered yet, skipped)", (unsigned long)skipped);
    printf("\n");
    return failed == 0;
}

// ---- cursor size (x1 / x2 / x3), kept in the install dir and re-applied by `listen` ----

static NSString *InstallDir(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/NaiwaCursor"];
}

static NSString *ScaleFile(void) { return [InstallDir() stringByAppendingPathComponent:@"scale"]; }
static NSString *OriginalScaleFile(void) { return [InstallDir() stringByAppendingPathComponent:@"scale.orig"]; }

static float ReadScale(NSString *file, float fallback) {
    float s = [[NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:nil] floatValue];
    return s >= 1 && s <= 4 ? s : fallback;
}

static int SavedScale(void) { return (int)ReadScale(ScaleFile(), 1); }

static float CurrentScale(void) {
    float s = 1;
    CGSGetCursorScale(CGSMainConnectionID(), &s);
    return s;
}

static void ApplyWithScale(NSString *cape) {
    Apply(cape);
    CGSSetCursorScale(CGSMainConnectionID(), SavedScale());
}

static NSString *gCapePath;

static void DisplayChanged(CGDirectDisplayID display, CGDisplayChangeSummaryFlags flags, void *info) {
    if (flags & kCGDisplayBeginConfigurationFlag) return;
    ApplyWithScale(gCapePath);
}

static int Listen(NSString *path) {
    gCapePath = path;
    [NSApplication sharedApplication];
    ApplyWithScale(path);
    CGDisplayRegisterReconfigurationCallback(DisplayChanged, NULL);
    NSNotificationCenter *nc = NSWorkspace.sharedWorkspace.notificationCenter;
    for (NSNotificationName n in @[ NSWorkspaceDidWakeNotification, NSWorkspaceSessionDidBecomeActiveNotification,
                                     NSWorkspaceScreensDidWakeNotification ]) {
        [nc addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            ApplyWithScale(gCapePath);
        }];
    }
    [[NSRunLoop mainRunLoop] run];
    return 0;
}

// ---- install / uninstall (per user, no admin rights) ------------------------

static NSString *const kLabel = @"com.naiwa.cursor";

static NSString *AgentPlist(void) {
    return [NSHomeDirectory() stringByAppendingFormat:@"/Library/LaunchAgents/%@.plist", kLabel];
}

static NSString *BundledCape(void) {
    NSString *inBundle = [NSBundle.mainBundle pathForResource:@"Naiwa" ofType:@"cape"];
    if (inBundle) return inBundle;
    NSString *exeDir = NSBundle.mainBundle.executablePath.stringByDeletingLastPathComponent;
    return [exeDir stringByAppendingPathComponent:@"Naiwa.cape"];
}

static int Launchctl(NSArray<NSString *> *args) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/bin/launchctl"];
    task.arguments = args;
    task.standardOutput = task.standardError = [NSFileHandle fileHandleWithNullDevice];
    if (![task launchAndReturnError:nil]) return -1;
    [task waitUntilExit];
    return task.terminationStatus;
}

static NSString *GuiDomain(void) { return [NSString stringWithFormat:@"gui/%u", getuid()]; }

static void ClearQuarantine(NSString *path) {
    removexattr(path.fileSystemRepresentation, "com.apple.quarantine", XATTR_NOFOLLOW);
    for (NSString *sub in [NSFileManager.defaultManager enumeratorAtPath:path])
        removexattr([path stringByAppendingPathComponent:sub].fileSystemRepresentation, "com.apple.quarantine", XATTR_NOFOLLOW);
}

static NSString *UserAppPath(void) { return [NSHomeDirectory() stringByAppendingPathComponent:@"Applications/奶蛙光标.app"]; }

// Keep a copy of the app in ~/Applications so users can find it again (Spotlight / Launchpad)
// to change the size or restore, wherever they first opened it from.
static void CopyAppToUserApplications(void) {
    NSString *bundle = NSBundle.mainBundle.bundlePath.stringByStandardizingPath;
    if (![bundle.pathExtension isEqualToString:@"app"] || [bundle isEqualToString:UserAppPath()]) return;
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:UserAppPath().stringByDeletingLastPathComponent withIntermediateDirectories:YES
                   attributes:nil error:nil];
    [fm removeItemAtPath:UserAppPath() error:nil];
    if ([fm copyItemAtPath:bundle toPath:UserAppPath() error:nil]) ClearQuarantine(UserAppPath());
}

static BOOL Install(int scale, NSString **error) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *dir = InstallDir(), *exe = [dir stringByAppendingPathComponent:@"naiwa-cursor"],
             *cape = [dir stringByAppendingPathComponent:@"Naiwa.cape"];
    NSString *srcCape = BundledCape();
    if (![fm fileExistsAtPath:srcCape]) { *error = [@"找不到主题文件：" stringByAppendingString:srcCape]; return NO; }

    Launchctl(@[ @"bootout", [GuiDomain() stringByAppendingFormat:@"/%@", kLabel] ]);
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    // Remember the user's own pointer size once, so uninstall can put it back.
    if (![fm fileExistsAtPath:OriginalScaleFile()])
        [[NSString stringWithFormat:@"%g", IsApplied() ? 1 : CurrentScale()] writeToFile:OriginalScaleFile()
                                                                            atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [[NSString stringWithFormat:@"%d", scale] writeToFile:ScaleFile() atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [fm createDirectoryAtPath:AgentPlist().stringByDeletingLastPathComponent withIntermediateDirectories:YES
                   attributes:nil error:nil];
    NSError *err = nil;
    for (NSArray *pair in @[ @[ NSBundle.mainBundle.executablePath, exe ], @[ srcCape, cape ] ]) {
        [fm removeItemAtPath:pair[1] error:nil];
        if (![fm copyItemAtPath:pair[0] toPath:pair[1] error:&err]) { *error = err.localizedDescription; return NO; }
        // A downloaded copy carries the quarantine flag, which would stop launchd from running it.
        ClearQuarantine(pair[1]);
    }
    CopyAppToUserApplications();

    NSDictionary *agent = @{
        @"Label" : kLabel,
        @"ProgramArguments" : @[ exe, @"listen", cape ],
        @"RunAtLoad" : @YES,
        @"KeepAlive" : @{ @"SuccessfulExit" : @NO },
        @"ProcessType" : @"Interactive",
        @"StandardErrorPath" : [dir stringByAppendingPathComponent:@"naiwa-cursor.log"],
    };
    if (![agent writeToURL:[NSURL fileURLWithPath:AgentPlist()] error:&err]) {
        *error = err.localizedDescription;
        return NO;
    }
    Reset();  // so the wait below sees the login item's own apply, not the previous one
    if (Launchctl(@[ @"bootstrap", GuiDomain(), AgentPlist() ]) != 0) { *error = @"无法启动登录项（launchctl bootstrap 失败）"; return NO; }
    for (int i = 0; i < 30 && !IsApplied(); i++) usleep(100000);
    if (!IsApplied()) { *error = [@"光标没有生效，日志：" stringByAppendingString:[dir stringByAppendingPathComponent:@"naiwa-cursor.log"]]; return NO; }
    CGSSetCursorScale(CGSMainConnectionID(), scale);
    return YES;
}

static void Uninstall(void) {
    Launchctl(@[ @"bootout", [GuiDomain() stringByAppendingFormat:@"/%@", kLabel] ]);
    [NSFileManager.defaultManager removeItemAtPath:AgentPlist() error:nil];
    float original = ReadScale(OriginalScaleFile(), 1);
    Reset();
    CGSSetCursorScale(CGSMainConnectionID(), original);
    [NSFileManager.defaultManager removeItemAtPath:InstallDir() error:nil];
    [NSFileManager.defaultManager removeItemAtPath:UserAppPath() error:nil];
}

static NSString *StuckMessage(NSArray<NSString *> *stuck) {
    NSDictionary *names = @{ @"com.apple.coregraphics.Wait" : @"程序无响应", @"com.apple.coregraphics.Copy" : @"拷贝",
                             @"com.apple.coregraphics.Move" : @"移动", @"com.apple.coregraphics.Alias" : @"替身" };
    NSMutableArray *shown = [NSMutableArray array];
    for (NSString *name in stuck) [shown addObject:names[name] ?: name.pathExtension];
    return [NSString stringWithFormat:@"「%@」光标被 macOS 锁定，无法直接还原，注销并重新登录后会恢复成系统光标。",
                                      [shown componentsJoinedByString:@"」「"]];
}

static BOOL IsInstalled(void) { return [NSFileManager.defaultManager fileExistsAtPath:AgentPlist()]; }

// ---- double-click UI --------------------------------------------------------

static NSModalResponse Ask(NSString *title, NSString *text, NSArray<NSString *> *buttons, NSView *accessory) {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = text;
    alert.accessoryView = accessory;
    for (NSString *b in buttons) [alert addButtonWithTitle:b];
    [NSApp activateIgnoringOtherApps:YES];
    return [alert runModal];
}

static int RunGUI(void) {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    BOOL installed = IsInstalled() || IsApplied();

    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 240, 28)];
    NSTextField *label = [NSTextField labelWithString:@"光标大小："];
    label.frame = NSMakeRect(0, 4, 80, 20);
    NSPopUpButton *size = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(80, 0, 150, 28) pullsDown:NO];
    [size addItemsWithTitles:@[ @"×1（标准）", @"×2", @"×3" ]];
    [size selectItemAtIndex:installed ? SavedScale() - 1 : 0];
    [box addSubview:label];
    [box addSubview:size];

    NSString *text = installed
        ? @"奶蛙光标已安装，每次登录会自动生效。可以在下面调整大小后点「应用」。\n\n「恢复系统光标」会还原 macOS 默认光标和原来的指针大小，并删除所有安装的文件。"
        : @"把鼠标指针换成奶蛙。只影响当前用户，不需要管理员密码，以后每次登录自动生效。\n\n随时可以再打开本应用调整大小或恢复系统光标。";
    NSArray *buttons = installed ? @[ @"应用", @"恢复系统光标", @"取消" ] : @[ @"应用奶蛙光标", @"取消" ];
    NSModalResponse r = Ask(@"奶蛙光标", text, buttons, box);
    NSInteger i = r - NSAlertFirstButtonReturn;
    NSString *choice = i >= 0 && i < (NSInteger)buttons.count ? buttons[i] : @"取消";
    if ([choice isEqualToString:@"取消"]) return 0;
    if ([choice isEqualToString:@"恢复系统光标"]) {
        Uninstall();
        NSArray *stuck = StuckCursors();
        if (stuck.count)
            Ask(@"还差一步：注销并重新登录", [StuckMessage(stuck) stringByAppendingString:@"\n\n其余光标已恢复，安装的文件都已删除。"], @[ @"好" ], nil);
        else
            Ask(@"已恢复系统光标", @"奶蛙光标已卸载，安装的文件都已删除。\n如果还留着下载的安装包，可以直接删掉。", @[ @"好" ], nil);
        return 0;
    }
    NSString *error = nil;
    if (Install((int)size.indexOfSelectedItem + 1, &error)) {
        Ask(@"奶蛙光标已应用 🐸", @"以后每次登录都会自动生效。\n\n想调整大小或换回系统光标时，在启动台或 Spotlight 里搜索「奶蛙光标」打开即可（已放到你的「应用程序」文件夹）。", @[ @"好" ], nil);
        return 0;
    }
    Ask(@"应用失败", error ?: @"未知错误", @[ @"好" ], nil);
    return 1;
}

static int ParseScale(const char *arg) {
    int s = arg ? atoi(arg) : 0;
    return s >= 1 && s <= 3 ? s : 0;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *cmd = argc > 1 ? @(argv[1]) : @"";
        NSString *path = argc > 2 ? [@(argv[2]) stringByStandardizingPath] : nil;
        if ([cmd isEqualToString:@"apply"] && path) return Apply(path) ? 0 : 1;
        if ([cmd isEqualToString:@"listen"] && path) return Listen(path);
        if ([cmd isEqualToString:@"reset"]) {
            BOOL ok = Reset();
            NSArray *stuck = StuckCursors();
            if (stuck.count) fprintf(stderr, "%s\n", StuckMessage(stuck).UTF8String);
            return ok && stuck.count == 0 ? 0 : 1;
        }
        if ([cmd isEqualToString:@"status"]) { puts(IsApplied() ? "applied" : "default"); return 0; }
        if ([cmd isEqualToString:@"install"]) {
            int scale = IsInstalled() ? SavedScale() : 1;  // re-install keeps the chosen size
            if (argc > 2) {
                if (strcmp(argv[2], "--scale") != 0 || !(scale = ParseScale(argc > 3 ? argv[3] : NULL))) {
                    fprintf(stderr, "usage: naiwa-cursor install [--scale 1|2|3]\n");
                    return 2;
                }
            }
            NSString *error = nil;
            if (Install(scale, &error)) { printf("✅ 奶蛙光标已应用（大小 ×%d），登录后会自动生效。\n", scale); return 0; }
            fprintf(stderr, "❌ 应用失败：%s\n", error.UTF8String);
            return 1;
        }
        if ([cmd isEqualToString:@"scale"]) {
            if (argc == 2) { printf("×%d\n", SavedScale()); return 0; }
            int scale = ParseScale(argv[2]);
            if (!scale) { fprintf(stderr, "usage: naiwa-cursor scale [1|2|3]\n"); return 2; }
            if (!IsInstalled()) { fprintf(stderr, "请先安装：naiwa-cursor install --scale %d\n", scale); return 1; }
            [[NSString stringWithFormat:@"%d", scale] writeToFile:ScaleFile() atomically:YES encoding:NSUTF8StringEncoding error:nil];
            CGSSetCursorScale(CGSMainConnectionID(), scale);
            printf("✅ 光标大小已设为 ×%d\n", scale);
            return 0;
        }
        if ([cmd isEqualToString:@"uninstall"]) {
            Uninstall();
            NSArray *stuck = StuckCursors();
            if (stuck.count) { printf("⚠️ %s\n", StuckMessage(stuck).UTF8String); return 1; }
            puts("✅ 已恢复系统默认光标。");
            return 0;
        }
        if (argc == 1 || [cmd hasPrefix:@"-psn"]) return RunGUI();  // opened from Finder
        fprintf(stderr, "usage: naiwa-cursor [install [--scale 1|2|3] | scale [1|2|3] | uninstall | status |\n"
                        "                     apply <cape> | listen <cape> | reset]\n"
                        "       no arguments: show the install / restore dialog\n");
        return 2;
    }
}
