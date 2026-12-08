// naiwa-cursor: apply / restore a Mousecape-format .cape without Mousecape.
//
//   naiwa-cursor apply  <file.cape>   apply once
//   naiwa-cursor listen <file.cape>   apply, then re-apply after wake, display
//                                     changes and user switches (LaunchAgent)
//   naiwa-cursor reset                restore the system cursors
//   naiwa-cursor status               print "applied" or "default"
//
// Uses the same private WindowServer calls as Mousecape (mousecloak). Build
// with macos/build_tool.sh.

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

static void BackupSystemCursors(void) {
    for (NSString *name in SystemCursors())
        if (IsRegistered(name) && !IsRegistered(BackupName(name))) CopyCursor(name, BackupName(name));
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
        NSString *backup = BackupName(name);
        // ArrowS / IBeamS hold the same images as Arrow / IBeam, so either backup will do.
        if (!IsRegistered(backup) && [name hasSuffix:@"S"])
            backup = BackupName([name substringToIndex:name.length - 1]);
        if (IsRegistered(backup)) CopyCursor(backup, name);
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
    Reset();
    BackupSystemCursors();
    NSUInteger failed = 0;
    for (NSString *name in cursors) {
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
    printf("applied %s: %lu/%lu cursors\n", [cape[@"CapeName"] description].UTF8String,
           (unsigned long)(cursors.count - failed), (unsigned long)cursors.count);
    return failed == 0;
}

static NSString *gCapePath;

static void DisplayChanged(CGDirectDisplayID display, CGDisplayChangeSummaryFlags flags, void *info) {
    if (flags & kCGDisplayBeginConfigurationFlag) return;
    Apply(gCapePath);
}

static int Listen(NSString *path) {
    gCapePath = path;
    [NSApplication sharedApplication];
    Apply(path);
    CGDisplayRegisterReconfigurationCallback(DisplayChanged, NULL);
    NSNotificationCenter *nc = NSWorkspace.sharedWorkspace.notificationCenter;
    for (NSNotificationName n in @[ NSWorkspaceDidWakeNotification, NSWorkspaceSessionDidBecomeActiveNotification,
                                     NSWorkspaceScreensDidWakeNotification ]) {
        [nc addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            Apply(gCapePath);
        }];
    }
    [[NSRunLoop mainRunLoop] run];
    return 0;
}

// ---- install / uninstall (per user, no admin rights) ------------------------

static NSString *const kLabel = @"com.naiwa.cursor";

static NSString *InstallDir(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/NaiwaCursor"];
}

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

static BOOL Install(NSString **error) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *dir = InstallDir(), *exe = [dir stringByAppendingPathComponent:@"naiwa-cursor"],
             *cape = [dir stringByAppendingPathComponent:@"Naiwa.cape"];
    NSString *srcCape = BundledCape();
    if (![fm fileExistsAtPath:srcCape]) { *error = [@"找不到主题文件：" stringByAppendingString:srcCape]; return NO; }

    Launchctl(@[ @"bootout", [GuiDomain() stringByAppendingFormat:@"/%@", kLabel] ]);
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    [fm createDirectoryAtPath:AgentPlist().stringByDeletingLastPathComponent withIntermediateDirectories:YES
                   attributes:nil error:nil];
    NSError *err = nil;
    for (NSArray *pair in @[ @[ NSBundle.mainBundle.executablePath, exe ], @[ srcCape, cape ] ]) {
        [fm removeItemAtPath:pair[1] error:nil];
        if (![fm copyItemAtPath:pair[0] toPath:pair[1] error:&err]) { *error = err.localizedDescription; return NO; }
        // A downloaded copy carries the quarantine flag, which would stop launchd from running it.
        removexattr([pair[1] fileSystemRepresentation], "com.apple.quarantine", 0);
    }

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
    if (Launchctl(@[ @"bootstrap", GuiDomain(), AgentPlist() ]) != 0) { *error = @"无法启动登录项（launchctl bootstrap 失败）"; return NO; }
    for (int i = 0; i < 30 && !IsApplied(); i++) usleep(100000);
    if (!IsApplied()) { *error = [@"光标没有生效，日志：" stringByAppendingString:[dir stringByAppendingPathComponent:@"naiwa-cursor.log"]]; return NO; }
    return YES;
}

static void Uninstall(void) {
    Launchctl(@[ @"bootout", [GuiDomain() stringByAppendingFormat:@"/%@", kLabel] ]);
    [NSFileManager.defaultManager removeItemAtPath:AgentPlist() error:nil];
    Reset();
    [NSFileManager.defaultManager removeItemAtPath:InstallDir() error:nil];
}

static BOOL IsInstalled(void) { return [NSFileManager.defaultManager fileExistsAtPath:AgentPlist()]; }

// ---- double-click UI --------------------------------------------------------

static NSModalResponse Ask(NSString *title, NSString *text, NSArray<NSString *> *buttons) {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = text;
    for (NSString *b in buttons) [alert addButtonWithTitle:b];
    [NSApp activateIgnoringOtherApps:YES];
    return [alert runModal];
}

static int RunGUI(void) {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    BOOL installed = IsInstalled() || IsApplied();
    NSString *text = installed
        ? @"奶蛙光标已安装，每次登录会自动生效。\n\n「恢复系统光标」会还原 macOS 默认光标，并删除所有安装的文件。"
        : @"把鼠标指针换成奶蛙。只影响当前用户，不需要管理员密码，以后每次登录自动生效。\n\n随时可以再打开本应用恢复系统光标。";
    NSArray *buttons = installed ? @[ @"恢复系统光标", @"重新应用", @"取消" ] : @[ @"应用奶蛙光标", @"取消" ];
    NSModalResponse r = Ask(@"奶蛙光标", text, buttons);
    NSString *choice = (r - NSAlertFirstButtonReturn) < (NSInteger)buttons.count ? buttons[r - NSAlertFirstButtonReturn] : @"取消";
    if ([choice isEqualToString:@"取消"]) return 0;
    if ([choice isEqualToString:@"恢复系统光标"]) {
        Uninstall();
        Ask(@"已恢复系统光标", @"奶蛙光标已卸载。本应用可以直接删除。", @[ @"好" ]);
        return 0;
    }
    NSString *error = nil;
    if (Install(&error)) {
        Ask(@"奶蛙光标已应用 🐸", @"以后每次登录都会自动生效。\n想换回系统光标时，再打开本应用点「恢复系统光标」。", @[ @"好" ]);
        return 0;
    }
    Ask(@"应用失败", error ?: @"未知错误", @[ @"好" ]);
    return 1;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *cmd = argc > 1 ? @(argv[1]) : @"";
        NSString *path = argc > 2 ? [@(argv[2]) stringByStandardizingPath] : nil;
        if ([cmd isEqualToString:@"apply"] && path) return Apply(path) ? 0 : 1;
        if ([cmd isEqualToString:@"listen"] && path) return Listen(path);
        if ([cmd isEqualToString:@"reset"]) return Reset() ? 0 : 1;
        if ([cmd isEqualToString:@"status"]) { puts(IsApplied() ? "applied" : "default"); return 0; }
        if ([cmd isEqualToString:@"install"]) {
            NSString *error = nil;
            if (Install(&error)) { puts("✅ 奶蛙光标已应用，登录后会自动生效。"); return 0; }
            fprintf(stderr, "❌ 应用失败：%s\n", error.UTF8String);
            return 1;
        }
        if ([cmd isEqualToString:@"uninstall"]) { Uninstall(); puts("✅ 已恢复系统默认光标。"); return 0; }
        if (argc == 1 || [cmd hasPrefix:@"-psn"]) return RunGUI();  // opened from Finder
        fprintf(stderr, "usage: naiwa-cursor [install | uninstall | status | apply <cape> | listen <cape> | reset]\n"
                        "       no arguments: show the install / restore dialog\n");
        return 2;
    }
}
