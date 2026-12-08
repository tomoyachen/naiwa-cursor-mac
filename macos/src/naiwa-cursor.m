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

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *cmd = argc > 1 ? @(argv[1]) : @"";
        NSString *path = argc > 2 ? [@(argv[2]) stringByStandardizingPath] : nil;
        if ([cmd isEqualToString:@"apply"] && path) return Apply(path) ? 0 : 1;
        if ([cmd isEqualToString:@"listen"] && path) return Listen(path);
        if ([cmd isEqualToString:@"reset"]) return Reset() ? 0 : 1;
        if ([cmd isEqualToString:@"status"]) { puts(IsApplied() ? "applied" : "default"); return 0; }
        fprintf(stderr, "usage: naiwa-cursor apply|listen <file.cape> | reset | status\n");
        return 2;
    }
}
