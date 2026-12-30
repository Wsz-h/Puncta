#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <FinderSync/FinderSync.h>
#import <fcntl.h>
#import <unistd.h>
#import <ImageIO/ImageIO.h>
#import "../Shared/QRFeatures.h"
#import "../Shared/QRMenuIcons.h"
#import "QRFileOperations.h"

static NSString * const QRProductName = @"Puncta";
static NSString * const QRProductVersion = @"0.1.0";
static NSString * const QRLatestReleaseAPI = @"https://api.github.com/repos/Wsz-h/Puncta/releases/latest";
static NSString * const QRReleasesURL = @"https://github.com/Wsz-h/Puncta/releases/latest";

static NSArray<NSDictionary *> *QRTerminals(void) {
    return @[
        @{@"key": @"terminal", @"name": @"Terminal", @"bundle": @"com.apple.Terminal"},
        @{@"key": @"iterm", @"name": @"iTerm2", @"bundle": @"com.googlecode.iterm2"},
        @{@"key": @"warp", @"name": @"Warp", @"bundle": @"dev.warp.Warp-Stable"},
        @{@"key": @"pebrel", @"name": @"Pebrel", @"bundle": @"io.github.kuddev.pebrel"}
    ];
}

static NSArray<NSURL *> *QROpenTargets(NSArray<NSString *> *paths, NSURL *directory, NSURL *application) {
    if (!paths.count) return @[directory];
    NSString *bundleID = [NSBundle bundleWithURL:application].bundleIdentifier;
    BOOL terminal = bundleID && [[QRTerminals() valueForKey:@"bundle"] containsObject:bundleID];
    NSMutableOrderedSet *targets = [NSMutableOrderedSet orderedSet];
    for (NSString *path in paths) {
        NSURL *url = [NSURL fileURLWithPath:path];
        if (terminal && !url.hasDirectoryPath) url = url.URLByDeletingLastPathComponent;
        [targets addObject:url];
    }
    return targets.array;
}

static const CGFloat QRFeatureRowHeight = 38;
static NSPasteboardType const QRFeatureDragType = @"com.puncta.macos.feature";

@interface QRFeatureHandle : NSImageView <NSDraggingSource>
@end

@implementation QRFeatureHandle
- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:NSCursor.openHandCursor];
}

- (void)mouseDown:(NSEvent *)event {
    // Keep the mouse sequence on the handle, away from the checkbox.
}

- (void)mouseDragged:(NSEvent *)event {
    NSView *list = self.superview;
    NSRect row = NSMakeRect(0, NSMinY(self.frame), NSWidth(list.bounds), QRFeatureRowHeight);
    NSBitmapImageRep *bitmap = [list bitmapImageRepForCachingDisplayInRect:row];
    [list cacheDisplayInRect:row toBitmapImageRep:bitmap];
    NSImage *preview = [[NSImage alloc] initWithSize:row.size];
    [preview addRepresentation:bitmap];
    NSPasteboardItem *payload = [NSPasteboardItem new];
    [payload setString:self.identifier forType:QRFeatureDragType];
    NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:payload];
    [item setDraggingFrame:[self convertRect:row fromView:list] contents:preview];
    [self beginDraggingSessionWithItems:@[item] event:event source:self];
}

- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    return context == NSDraggingContextWithinApplication ? NSDragOperationMove : NSDragOperationNone;
}
@end

@interface QRFeatureList : NSView
@property(nonatomic) CGFloat featureTop;
@property(nonatomic) NSInteger featureCount;
@property(nonatomic, copy) void (^moveFeature)(NSString *, NSInteger);
@property(nonatomic, strong) NSBox *insertionLine;
@end

@implementation QRFeatureList
- (NSInteger)insertionIndexAtY:(CGFloat)y {
    NSInteger position = lround((self.featureTop - y) / QRFeatureRowHeight);
    return MIN(self.featureCount, MAX(0, position));
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return [self draggingUpdated:sender];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    QRFeatureHandle *handle = sender.draggingSource;
    if (![handle isKindOfClass:QRFeatureHandle.class] || handle.superview != self) return NSDragOperationNone;
    NSRect visible = self.visibleRect;
    CGFloat y = [self convertPoint:sender.draggingLocation fromView:nil].y;
    if (y < NSMinY(visible) + 22 || y > NSMaxY(visible) - 22) {
        visible.origin.y += y < NSMidY(visible) ? -12 : 12;
        [self scrollPoint:visible.origin];
        y = [self convertPoint:sender.draggingLocation fromView:nil].y;
    }
    if (y > self.featureTop + 4) {
        self.insertionLine.hidden = YES;
        return NSDragOperationNone;
    }
    if (!self.insertionLine) {
        NSBox *line = [NSBox new];
        line.boxType = NSBoxCustom;
        line.titlePosition = NSNoTitle;
        line.borderWidth = 0;
        line.fillColor = NSColor.controlAccentColor;
        [self addSubview:line];
        self.insertionLine = line;
    }
    CGFloat boundary = self.featureTop - [self insertionIndexAtY:y] * QRFeatureRowHeight;
    self.insertionLine.frame = NSMakeRect(8, boundary - 1, NSWidth(self.bounds) - 24, 2);
    self.insertionLine.hidden = NO;
    return NSDragOperationMove;
}

- (void)draggingExited:(id<NSDraggingInfo>)sender { self.insertionLine.hidden = YES; }
- (void)draggingEnded:(id<NSDraggingInfo>)sender { self.insertionLine.hidden = YES; }

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    QRFeatureHandle *handle = sender.draggingSource;
    if (![handle isKindOfClass:QRFeatureHandle.class] || handle.superview != self) return NO;
    self.insertionLine.hidden = YES;
    CGFloat y = [self convertPoint:sender.draggingLocation fromView:nil].y;
    if (y > self.featureTop + 4) return NO;
    NSInteger slot = [self insertionIndexAtY:y];
    NSInteger source = [self insertionIndexAtY:NSMaxY(handle.frame)];
    // Removing the source shifts all later insertion boundaries up one row.
    self.moveFeature(handle.identifier, slot > source ? slot - 1 : slot);
    return YES;
}
@end

@interface QRAppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property(nonatomic, strong) NSStatusItem *statusItem;
@property(nonatomic, strong) NSTimer *commandTimer;
@property(nonatomic, strong) NSTimer *permissionTimer;
@property(nonatomic, weak) NSTextField *finderStatus;
@property(nonatomic, weak) NSTextField *diskStatus;
@property(nonatomic, assign) BOOL busy;
@property(nonatomic, strong) NSProgress *jobProgress;
@property(nonatomic, strong) NSWindow *jobWindow;
@property(nonatomic, strong) NSTextField *jobStatus;
@property(nonatomic, strong) NSProgressIndicator *jobIndicator;
@property(nonatomic, strong) NSTextView *jobDetails;
@property(nonatomic, strong) NSButton *jobCancelButton;
@property(nonatomic, strong) NSArray<NSURL *> *jobOutputs;
@property(nonatomic, strong) NSArray<NSDictionary *> *undoRecords;
@property(nonatomic, strong) NSScrollView *menuScrollView;
@property(nonatomic, strong) NSPopUpButton *importedTemplatePopup;
@property(nonatomic, strong) NSPopUpButton *presetPopup;
@property(nonatomic, strong) NSPopUpButton *presetFormat;
@property(nonatomic, strong) NSTextField *presetName;
@property(nonatomic, strong) NSTextField *presetMaxSide;
@property(nonatomic, strong) NSTextField *presetTargetMB;
@property(nonatomic, strong) NSTextField *presetWatermark;
@property(nonatomic, strong) NSTextField *presetDirectory;
@property(nonatomic, strong) NSButton *presetStripMetadata;
@property(nonatomic, strong) NSWindow *settingsWindow;
@property(nonatomic, strong) NSWindow *textPreviewWindow;
@property(nonatomic, strong) NSMutableDictionary<NSString *, id> *settings;
@property(nonatomic, copy) NSString *settingsPage;
@property(nonatomic, strong) NSPopUpButton *templatePopup;
@property(nonatomic, strong) NSTextView *templateTextView;
@property(nonatomic, strong) NSPopUpButton *terminalPopup;
@property(nonatomic, copy) NSString *latestVersion;
@property(nonatomic, copy) NSString *latestDownloadURL;
@property(nonatomic, assign) BOOL updateAvailable;
@property(nonatomic, assign) BOOL updateCheckFinished;
@property(nonatomic, assign) BOOL updateCheckFailed;
@end

@implementation QRAppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [self log:@"applicationDidFinishLaunching"];
    self.settings = [[self loadSettings] mutableCopy];
    [self saveSettings];

    self.undoRecords = @[];
    self.commandTimer = [NSTimer scheduledTimerWithTimeInterval:0.3
                                                         target:self
                                                       selector:@selector(pollCommandFiles:)
                                                       userInfo:nil
                                                        repeats:YES];

    [[NSAppleEventManager sharedAppleEventManager] setEventHandler:self
                                                       andSelector:@selector(handleGetURLEvent:withReplyEvent:)
                                                     forEventClass:kInternetEventClass
                                                        andEventID:kAEGetURL];

    NSImage *appIcon = [self appIconImage];
    if (appIcon) {
        [NSApp setApplicationIconImage:appIcon];
    }

    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength];
    NSImage *statusIcon = [appIcon copy];
    if (statusIcon) {
        statusIcon.size = NSMakeSize(18, 18);
        self.statusItem.button.image = statusIcon;
    } else {
        self.statusItem.button.title = @"Q";
    }
    self.statusItem.button.toolTip = QRProductName;

    NSMenu *menu = [[NSMenu alloc] initWithTitle:QRProductName];
    [menu addItemWithTitle:[NSString stringWithFormat:@"%@ 正在运行", QRProductName] action:nil keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *settingsItem = [menu addItemWithTitle:@"设置..." action:@selector(showSettings:) keyEquivalent:@","];
    settingsItem.target = self;
    NSMenuItem *recent = [menu addItemWithTitle:@"最近操作…" action:@selector(showRecentOperation:) keyEquivalent:@""];
    recent.target = self;
    NSMenuItem *undo = [menu addItemWithTitle:@"撤销上次移动或重命名…" action:@selector(undoLastOperation:) keyEquivalent:@""];
    undo.target = self;
    NSMenuItem *quitItem = [menu addItemWithTitle:@"退出" action:@selector(terminate:) keyEquivalent:@"q"];
    quitItem.target = NSApp;
    self.statusItem.menu = menu;

    [self handleFirstLaunchGuideIfNeeded];
    [self checkForUpdatesSilently];
}

- (NSImage *)appIconImage {
    NSImage *image = [NSImage imageNamed:@"AppIcon"];
    if (image) {
        return image;
    }

    NSString *path = [[NSBundle mainBundle] pathForResource:@"AppIcon" ofType:@"icns"];
    if (path.length > 0) {
        return [[NSImage alloc] initWithContentsOfFile:path];
    }
    return nil;
}

- (NSImage *)symbolImageNamed:(NSString *)name {
    return [self symbolImageNamed:name pointSize:14.0 weight:NSFontWeightRegular];
}

- (NSImage *)symbolImageNamed:(NSString *)name pointSize:(CGFloat)pointSize weight:(NSFontWeight)weight {
    if (@available(macOS 11.0, *)) {
        NSImage *image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil] ?: [NSImage imageWithSystemSymbolName:@"app" accessibilityDescription:nil];
        NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:pointSize weight:weight];
        return [image imageWithSymbolConfiguration:config] ?: image;
    }
    return nil;
}

- (NSArray<NSDictionary *> *)featureRows {
    return QROrderedFeatures(self.settings ?: @{});
}

- (NSDictionary<NSString *, id> *)defaultSettings {
    NSMutableDictionary<NSString *, id> *defaults = [NSMutableDictionary dictionary];
    for (NSDictionary<NSString *, NSString *> *row in [self featureRows]) {
        defaults[row[@"key"]] = @YES;
    }
    NSDictionary<NSString *, NSString *> *templates = @{
        @"template_txt": @"",
        @"template_md": @"# Untitled\n",
        @"template_json": @"{\n  \n}\n",
        @"template_csv": @"",
        @"template_html": @"<!doctype html>\n<html lang=\"zh-CN\">\n<head>\n  <meta charset=\"utf-8\">\n  <title>Untitled</title>\n</head>\n<body>\n\n</body>\n</html>\n",
        @"template_yaml": @"---\n",
        @"template_xml": @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<root>\n\n</root>\n",
        @"template_sh": @"#!/usr/bin/env bash\nset -euo pipefail\n\n",
        @"template_py": @"#!/usr/bin/env python3\n\n",
        @"template_js": @"",
        @"template_ts": @"",
        @"template_css": @":root {\n  color-scheme: light dark;\n}\n"
    };
    [defaults addEntriesFromDictionary:templates];
    defaults[@"contextualMenus"] = @YES;
    defaults[@"pinnedFeatures"] = @[];
    defaults[@"menuOrder"] = @[];
    defaults[@"preferredApplication"] = @"";
    defaults[@"customOpenApplications"] = @[];
    defaults[@"importedTemplates"] = @[];
    defaults[@"imagePresets"] = @[@{@"name": @"准备上传", @"format": @"jpg", @"maxSide": @1920,
                                     @"targetBytes": @1000000, @"stripMetadata": @YES, @"watermark": @"", @"directory": @""}];
    defaults[@"terminalPreference"] = @"terminal";
    defaults[@"hasSeenPermissionGuide"] = @NO;
    for (NSInteger i = 1; i <= 3; i++) {
        defaults[[NSString stringWithFormat:@"favoriteDir%ldName", (long)i]] = @"";
        defaults[[NSString stringWithFormat:@"favoriteDir%ldPath", (long)i]] = @"";
    }
    return defaults;
}

- (NSDictionary<NSString *, id> *)loadSettings {
    NSMutableDictionary *merged = [[self defaultSettings] mutableCopy];
    NSDictionary *stored = [NSDictionary dictionaryWithContentsOfURL:[self settingsURL]];
    if (![stored isKindOfClass:NSDictionary.class]) return merged;
    for (NSString *key in merged.allKeys) {
        id value = stored[key], original = merged[key];
        if (([original isKindOfClass:NSNumber.class] && [value isKindOfClass:NSNumber.class]) ||
            ([original isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class])) merged[key] = value;
    }
    for (NSString *key in @[@"pinnedFeatures", @"menuOrder"]) {
        if (![stored[key] isKindOfClass:NSArray.class]) continue;
        NSMutableArray *values = [NSMutableArray array];
        for (id value in stored[key]) if ([value isKindOfClass:NSString.class] && ![values containsObject:value]) [values addObject:value];
        merged[key] = values;
    }
    for (NSString *key in @[@"importedTemplates", @"imagePresets", @"customOpenApplications"]) {
        if (![stored[key] isKindOfClass:NSArray.class]) continue;
        NSMutableArray *values = [NSMutableArray array];
        for (id value in stored[key]) {
            if (![value isKindOfClass:NSDictionary.class] || ![value[@"name"] isKindOfClass:NSString.class]) continue;
            if ([key isEqualToString:@"importedTemplates"]) {
                NSString *path = [value[@"path"] isKindOfClass:NSString.class] ? value[@"path"] : @"";
                if (path.isAbsolutePath) [values addObject:value];
                continue;
            }
            if ([key isEqualToString:@"imagePresets"]) {
                BOOL validPreset = [@[@"jpg", @"png"] containsObject:value[@"format"]] &&
                                   [value[@"maxSide"] isKindOfClass:NSNumber.class] && [value[@"targetBytes"] isKindOfClass:NSNumber.class] &&
                                   [value[@"stripMetadata"] isKindOfClass:NSNumber.class] && [value[@"watermark"] isKindOfClass:NSString.class] &&
                                   [value[@"directory"] isKindOfClass:NSString.class] && [value[@"maxSide"] integerValue] >= 0 &&
                                   [value[@"maxSide"] integerValue] <= 30000 && [value[@"targetBytes"] longLongValue] >= 0 &&
                                   [value[@"targetBytes"] longLongValue] <= 100 * 1024 * 1024;
                if (validPreset) [values addObject:value];
                continue;
            }
            NSString *identifier = [value[@"id"] isKindOfClass:NSString.class] ? value[@"id"] : @"";
            NSString *path = [value[@"path"] isKindOfClass:NSString.class] ? value[@"path"] : @"";
            NSString *name = [value[@"name"] isKindOfClass:NSString.class] ? value[@"name"] : @"";
            NSString *bundleIdentifier = [value[@"bundleIdentifier"] isKindOfClass:NSString.class] ? value[@"bundleIdentifier"] : @"";
            if (identifier.length > 0 && path.isAbsolutePath && [path.pathExtension.lowercaseString isEqualToString:@"app"] && name.length > 0) {
                [values addObject:@{@"id": identifier, @"path": path, @"name": name, @"bundleIdentifier": bundleIdentifier}];
            }
        }
        merged[key] = values;
    }
    return merged;
}

- (void)saveSettings {
    NSURL *url = [self settingsURL];
    [[NSFileManager defaultManager] createDirectoryAtURL:url.URLByDeletingLastPathComponent
                             withIntermediateDirectories:YES
                                              attributes:nil
                                                   error:nil];
    if (![self.settings writeToURL:url atomically:YES]) [self showError:@"设置保存失败，请检查应用的文件访问权限。"];
}

- (NSURL *)settingsURL {
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Containers/com.puncta.macos.extension/Data/Library/Application Support/Puncta/settings.plist"];
    return [NSURL fileURLWithPath:path];
}

- (void)showSettings:(id)sender {
    if (!self.settingsPage) {
        self.settingsPage = @"menu";
    }
    if (!self.settingsWindow) {
        self.settingsWindow = [self buildSettingsWindow];
    }
    [NSApp activateIgnoringOtherApps:YES];
    [self presentSettingsWindow];
}

- (void)handleFirstLaunchGuideIfNeeded {
    if (![self.settings[@"hasSeenPermissionGuide"] boolValue]) {
        self.settingsPage = @"permissions";
        dispatch_async(dispatch_get_main_queue(), ^{
            [self showSettings:nil];
        });
    }
}

- (NSWindow *)buildSettingsWindow {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 860, 600)
                                                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskFullSizeContentView)
                                                    backing:NSBackingStoreBuffered
                                                      defer:NO];
    window.title = [NSString stringWithFormat:@"%@ 设置", QRProductName];
    window.titlebarAppearsTransparent = YES;
    window.titleVisibility = NSWindowTitleHidden;
    window.backgroundColor = NSColor.windowBackgroundColor;
    window.releasedWhenClosed = NO;
    [window center];
    window.delegate = self;
    [self populateSettingsWindow:window];
    return window;
}

- (void)populateSettingsWindow:(NSWindow *)window {
    NSView *root = [[NSView alloc] initWithFrame:window.contentView.bounds];
    root.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    window.contentView = root;

    CGFloat height = NSHeight(root.bounds);
    NSVisualEffectView *sidebar = [[NSVisualEffectView alloc] initWithFrame:NSMakeRect(0, 0, 204, height)];
    sidebar.autoresizingMask = NSViewHeightSizable;
    sidebar.material = NSVisualEffectMaterialSidebar;
    sidebar.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    sidebar.state = NSVisualEffectStateFollowsWindowActiveState;
    [root addSubview:sidebar];

    NSBox *contentDivider = [[NSBox alloc] initWithFrame:NSMakeRect(204, 0, 1, height)];
    contentDivider.boxType = NSBoxSeparator;
    contentDivider.autoresizingMask = NSViewHeightSizable;
    [root addSubview:contentDivider];

    NSImage *appIcon = [self appIconImage];
    if (appIcon) {
        NSImageView *iconView = [[NSImageView alloc] initWithFrame:NSMakeRect(16, 524, 28, 28)];
        iconView.image = appIcon;
        iconView.imageScaling = NSImageScaleProportionallyUpOrDown;
        [sidebar addSubview:iconView];
    }

    NSTextField *brand = [self labelWithText:QRProductName size:14.5 weight:NSFontWeightSemibold color:NSColor.labelColor];
    brand.frame = NSMakeRect(52, 536, 136, 19);
    [sidebar addSubview:brand];

    NSTextField *versionLabel = [self labelWithText:[NSString stringWithFormat:@"v%@", QRProductVersion] size:11 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    versionLabel.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
    versionLabel.frame = NSMakeRect(52, 521, 136, 15);
    [sidebar addSubview:versionLabel];

    NSBox *brandDivider = [[NSBox alloc] initWithFrame:NSMakeRect(16, 511, 172, 1)];
    brandDivider.boxType = NSBoxSeparator;
    [sidebar addSubview:brandDivider];

    NSArray<NSDictionary<NSString *, id> *> *navSections = @[
        @{
            @"title": @"开始",
            @"items": @[
                @{@"page": @"permissions", @"title": @"权限指引", @"symbol": @"lock.shield"}
            ]
        },
        @{
            @"title": @"功能",
            @"items": @[
                @{@"page": @"menu", @"title": @"右键菜单", @"symbol": @"contextualmenu.and.cursorarrow"},
                @{@"page": @"templates", @"title": @"文件模板", @"symbol": @"doc.text"},
                @{@"page": @"favorites", @"title": @"常用目录", @"symbol": @"folder"},
                @{@"page": @"terminal", @"title": @"打开方式", @"symbol": @"arrow.up.forward.app"},
                @{@"page": @"presets", @"title": @"图片批处理", @"symbol": @"slider.horizontal.3"}
            ]
        },
        @{
            @"title": @"系统",
            @"items": @[
                @{@"page": @"login", @"title": @"开机启动", @"symbol": @"power"},
                @{@"page": @"update", @"title": @"软件更新", @"symbol": @"arrow.down.circle"}
            ]
        }
    ];

    NSColor *selectedRowFill = [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        NSAppearanceName match = [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        if ([match isEqualToString:NSAppearanceNameDarkAqua]) {
            return [NSColor.controlAccentColor colorWithAlphaComponent:0.22];
        }
        return [NSColor.controlAccentColor colorWithAlphaComponent:0.14];
    }];

    CGFloat cursorY = 496;
    for (NSUInteger sectionIndex = 0; sectionIndex < navSections.count; sectionIndex++) {
        NSDictionary *section = navSections[sectionIndex];
        NSTextField *sectionHeader = [self labelWithText:section[@"title"] size:11 weight:NSFontWeightSemibold color:NSColor.tertiaryLabelColor];
        sectionHeader.frame = NSMakeRect(18, cursorY - 14, 168, 14);
        [sidebar addSubview:sectionHeader];
        cursorY -= 19;

        NSArray<NSDictionary<NSString *, NSString *> *> *items = section[@"items"];
        for (NSUInteger itemIndex = 0; itemIndex < items.count; itemIndex++) {
            NSDictionary<NSString *, NSString *> *item = items[itemIndex];
            NSString *page = item[@"page"];
            BOOL isSelected = [page isEqualToString:self.settingsPage];

            CGFloat rowY = cursorY - 30;
            NSBox *navRow = [[NSBox alloc] initWithFrame:NSMakeRect(10, rowY, 184, 30)];
            navRow.boxType = NSBoxCustom;
            navRow.titlePosition = NSNoTitle;
            navRow.contentViewMargins = NSZeroSize;
            navRow.cornerRadius = 7;
            navRow.borderWidth = 0;
            navRow.fillColor = isSelected ? selectedRowFill : NSColor.clearColor;

            NSView *rowContent = navRow.contentView;
            NSImageView *navIcon = [[NSImageView alloc] initWithFrame:NSMakeRect(10, 7, 16, 16)];
            navIcon.image = [self symbolImageNamed:item[@"symbol"] pointSize:13.5 weight:(isSelected ? NSFontWeightSemibold : NSFontWeightRegular)];
            navIcon.contentTintColor = isSelected ? NSColor.controlAccentColor : NSColor.secondaryLabelColor;
            navIcon.imageScaling = NSImageScaleProportionallyUpOrDown;
            [rowContent addSubview:navIcon];

            NSTextField *navTitle = [self labelWithText:item[@"title"]
                                                   size:13
                                                 weight:(isSelected ? NSFontWeightSemibold : NSFontWeightRegular)
                                                  color:(isSelected ? NSColor.labelColor : [NSColor.labelColor colorWithAlphaComponent:0.86])];
            navTitle.frame = NSMakeRect(34, 6, 130, 18);
            [rowContent addSubview:navTitle];

            if ([page isEqualToString:@"update"] && self.updateAvailable) {
                NSBox *dot = [[NSBox alloc] initWithFrame:NSMakeRect(168, 12, 6, 6)];
                dot.boxType = NSBoxCustom;
                dot.titlePosition = NSNoTitle;
                dot.contentViewMargins = NSZeroSize;
                dot.cornerRadius = 3;
                dot.borderWidth = 0;
                dot.fillColor = NSColor.controlAccentColor;
                [rowContent addSubview:dot];
            }

            NSButton *navButton = [[NSButton alloc] initWithFrame:rowContent.bounds];
            navButton.title = @"";
            navButton.bordered = NO;
            navButton.transparent = YES;
            navButton.target = self;
            navButton.action = @selector(settingNavigationClicked:);
            navButton.identifier = page;
            [navButton setAccessibilityLabel:item[@"title"]];
            [rowContent addSubview:navButton];
            [sidebar addSubview:navRow];

            cursorY = rowY - 3;
        }
        cursorY -= 12;
    }

    NSTextField *sidebarFooter = [self labelWithText:@"访达右键菜单扩展" size:11 weight:NSFontWeightRegular color:NSColor.tertiaryLabelColor];
    sidebarFooter.frame = NSMakeRect(18, 18, 168, 14);
    [sidebar addSubview:sidebarFooter];

    [self addSettingsContentToView:root];
}

- (void)settingNavigationClicked:(NSButton *)sender {
    self.settingsPage = sender.identifier ?: @"menu";
    [self rebuildSettingsWindow];
}

- (void)rebuildSettingsWindow {
    if (!self.settingsWindow) {
        return;
    }
    [self stopPermissionUpdates];
    [self populateSettingsWindow:self.settingsWindow];
    if (self.settingsWindow.isVisible) [self startPermissionUpdates];
}

- (void)addSettingsContentToView:(NSView *)root {
    if ([self.settingsPage isEqualToString:@"permissions"]) {
        [self addPermissionGuidePageToView:root];
    } else if ([self.settingsPage isEqualToString:@"templates"]) {
        [self addTemplatePageToView:root];
    } else if ([self.settingsPage isEqualToString:@"favorites"]) {
        [self addFavoriteDirectoryPageToView:root];
    } else if ([self.settingsPage isEqualToString:@"terminal"]) {
        [self addTerminalPageToView:root];
    } else if ([self.settingsPage isEqualToString:@"presets"]) {
        [self addPresetPageToView:root];
    } else if ([self.settingsPage isEqualToString:@"login"]) {
        [self addLoginPageToView:root];
    } else if ([self.settingsPage isEqualToString:@"update"]) {
        [self addUpdatePageToView:root];
    } else {
        [self addMenuPageToView:root];
    }
}

- (void)addPageTitle:(NSString *)title hint:(NSString *)hint toView:(NSView *)root {
    NSTextField *titleLabel = [self labelWithText:title size:20 weight:NSFontWeightSemibold color:NSColor.labelColor];
    titleLabel.frame = NSMakeRect(232, 542, 600, 26);
    [root addSubview:titleLabel];

    NSTextField *hintLabel = [self labelWithText:hint size:12.5 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    hintLabel.frame = NSMakeRect(232, 518, 600, 18);
    hintLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [root addSubview:hintLabel];
}

- (NSBox *)settingsCardWithFrame:(NSRect)frame {
    NSBox *card = [[NSBox alloc] initWithFrame:frame];
    card.boxType = NSBoxCustom;
    card.titlePosition = NSNoTitle;
    card.contentViewMargins = NSZeroSize;
    card.cornerRadius = 10;
    // NSBox insets its content by the border width. Keep text pixel-aligned on 1x displays.
    card.borderWidth = 1;
    card.fillColor = [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        NSAppearanceName match = [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        if ([match isEqualToString:NSAppearanceNameDarkAqua]) {
            return [NSColor.labelColor colorWithAlphaComponent:0.05];
        }
        return [NSColor.controlBackgroundColor colorWithAlphaComponent:0.95];
    }];
    card.borderColor = [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        NSAppearanceName match = [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        if ([match isEqualToString:NSAppearanceNameDarkAqua]) {
            return [NSColor.labelColor colorWithAlphaComponent:0.11];
        }
        return [NSColor.labelColor colorWithAlphaComponent:0.085];
    }];
    return card;
}

- (void)addCardSeparatorAtY:(CGFloat)y inset:(CGFloat)inset toCard:(NSBox *)card {
    NSBox *separator = [[NSBox alloc] initWithFrame:NSMakeRect(inset, y, NSWidth(card.bounds) - inset * 2.0, 1)];
    separator.boxType = NSBoxSeparator;
    [card.contentView addSubview:separator];
}

- (NSTextField *)settingsSectionLabelWithText:(NSString *)text frame:(NSRect)frame {
    NSTextField *label = [self labelWithText:text size:12 weight:NSFontWeightSemibold color:NSColor.secondaryLabelColor];
    label.frame = frame;
    return label;
}

- (NSBox *)settingsIconBadgeWithSymbol:(NSString *)symbol
                             tintColor:(NSColor *)tintColor
                       backgroundColor:(NSColor *)backgroundColor
                                 frame:(NSRect)frame
                       symbolPointSize:(CGFloat)pointSize {
    NSBox *badge = [[NSBox alloc] initWithFrame:frame];
    badge.boxType = NSBoxCustom;
    badge.titlePosition = NSNoTitle;
    badge.contentViewMargins = NSZeroSize;
    badge.cornerRadius = 8;
    badge.borderWidth = 0;
    badge.fillColor = backgroundColor;

    CGFloat iconSize = ceil(pointSize + 4.0);
    NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(floor((NSWidth(frame) - iconSize) / 2.0),
                                                                      floor((NSHeight(frame) - iconSize) / 2.0),
                                                                      iconSize,
                                                                      iconSize)];
    icon.image = [self symbolImageNamed:symbol pointSize:pointSize weight:NSFontWeightMedium];
    icon.contentTintColor = tintColor;
    icon.imageScaling = NSImageScaleProportionallyUpOrDown;
    [badge.contentView addSubview:icon];
    return badge;
}

- (NSBox *)settingsStatusPillWithText:(NSString *)text
                            textColor:(NSColor *)textColor
                            fillColor:(NSColor *)fillColor
                             topRight:(NSPoint)topRight {
    NSTextField *label = [self labelWithText:text size:11 weight:NSFontWeightSemibold color:textColor];
    [label sizeToFit];
    CGFloat pillWidth = ceil(NSWidth(label.frame)) + 16.0;
    CGFloat pillHeight = 20.0;
    NSRect pillFrame = NSMakeRect(round(topRight.x - pillWidth), round(topRight.y - pillHeight), pillWidth, pillHeight);
    NSBox *pill = [[NSBox alloc] initWithFrame:pillFrame];
    pill.boxType = NSBoxCustom;
    pill.titlePosition = NSNoTitle;
    pill.contentViewMargins = NSZeroSize;
    pill.cornerRadius = 10;
    pill.borderWidth = 0;
    pill.fillColor = fillColor;
    label.frame = NSMakeRect(8, 2, pillWidth - 16.0, 15);
    [pill.contentView addSubview:label];
    return pill;
}

- (NSImage *)menuBarSafeAppIconAtURL:(NSURL *)url size:(CGFloat)size {
    if (!url) return nil;
    NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:url.path];
    if (!icon) return nil;
    NSImage *copy = [icon copy];
    copy.size = NSMakeSize(size, size);
    return copy;
}

- (BOOL)isValidApplicationURL:(NSURL *)url {
    if (!url.isFileURL || ![url.pathExtension.lowercaseString isEqualToString:@"app"]) {
        return NO;
    }
    BOOL isDirectory = NO;
    return [[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&isDirectory] && isDirectory && [NSBundle bundleWithURL:url] != nil;
}

- (NSString *)applicationDisplayNameAtURL:(NSURL *)url {
    NSBundle *bundle = [NSBundle bundleWithURL:url];
    NSString *name = [bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"];
    if (![name isKindOfClass:NSString.class] || name.length == 0) {
        name = [bundle objectForInfoDictionaryKey:@"CFBundleName"];
    }
    return [name isKindOfClass:NSString.class] && name.length > 0 ? name : url.lastPathComponent.stringByDeletingPathExtension;
}

- (void)addPermissionGuidePageToView:(NSView *)root {
    [self addPageTitle:@"权限指引" hint:@"在系统设置中开启权限后，此页会自动更新。" toView:root];

    NSArray *steps = @[
        @[@"Finder 扩展", @"开启 Puncta Extension，在访达显示右键菜单。", @"扩展设置…", @"puzzlepiece.extension"],
        @[@"完全磁盘访问权限", @"添加并开启 Puncta，如需提示请重新打开应用。", @"磁盘访问…", @"externaldrive"],
        @[@"重启访达", @"如果右键菜单未立即出现，可重启访达刷新。", @"重启 Finder", @"arrow.clockwise"]
    ];
    SEL actions[] = {@selector(openFinderExtensionSettings:), @selector(openFullDiskAccessSettings:), @selector(restartFinder:)};

    NSBox *card = [self settingsCardWithFrame:NSMakeRect(232, 294, 600, 204)];
    [root addSubview:card];
    NSView *content = card.contentView;

    for (NSUInteger i = 0; i < steps.count; i++) {
        NSArray *step = steps[i];
        CGFloat rowY = 136 - i * 68;
        if (i > 0) {
            [self addCardSeparatorAtY:(rowY + 68) inset:16 toCard:card];
        }

        NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(16, rowY + 25, 18, 18)];
        icon.image = [self symbolImageNamed:step[3]];
        icon.contentTintColor = NSColor.secondaryLabelColor;
        icon.imageScaling = NSImageScaleProportionallyUpOrDown;
        [content addSubview:icon];

        NSTextField *title = [self labelWithText:step[0] size:13 weight:NSFontWeightSemibold color:NSColor.labelColor];
        title.frame = NSMakeRect(44, rowY + 35, 180, 18);
        [title sizeToFit];
        [content addSubview:title];

        if (i < 2) {
            NSTextField *status = [self labelWithText:@"检测中…" size:12 weight:NSFontWeightMedium color:NSColor.secondaryLabelColor];
            status.frame = NSMakeRect(ceil(NSMaxX(title.frame)) + 10, rowY + 36, 120, 16);
            [content addSubview:status];
            if (i == 0) self.finderStatus = status;
            else self.diskStatus = status;
        }

        NSTextField *detail = [self labelWithText:step[1] size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
        detail.frame = NSMakeRect(44, rowY + 14, 416, 17);
        detail.lineBreakMode = NSLineBreakByTruncatingTail;
        [content addSubview:detail];

        NSButton *button = [NSButton buttonWithTitle:step[2] target:self action:actions[i]];
        button.frame = NSMakeRect(474, rowY + 20, 110, 28);
        [content addSubview:button];
    }

    NSButton *done = [NSButton buttonWithTitle:@"已完成，不再自动显示" target:self action:@selector(markPermissionGuideSeen:)];
    done.frame = NSMakeRect(232, 248, 176, 30);
    [root addSubview:done];
}

- (void)addUpdatePageToView:(NSView *)root {
    BOOL updateConfigured = QRLatestReleaseAPI.length > 0 && QRReleasesURL.length > 0;
    [self addPageTitle:@"软件更新" hint:[NSString stringWithFormat:@"当前版本 %@ · 检查并下载最新安装包", QRProductVersion] toView:root];

    NSString *statusText = updateConfigured ? @"正在检查更新…" : @"尚未配置更新地址";
    NSString *pillText = @"待配置";
    NSColor *pillTextColor = NSColor.secondaryLabelColor;
    NSColor *pillFillColor = [NSColor.labelColor colorWithAlphaComponent:0.07];
    if (updateConfigured && self.updateAvailable) {
        statusText = [NSString stringWithFormat:@"发现新版本 %@", self.latestVersion ?: @"未知版本"];
        pillText = @"有可用更新";
        pillTextColor = NSColor.controlAccentColor;
        pillFillColor = [NSColor.controlAccentColor colorWithAlphaComponent:0.14];
    } else if (updateConfigured && self.updateCheckFailed) {
        statusText = @"暂时无法检查更新";
        pillText = @"检查失败";
    } else if (updateConfigured && self.updateCheckFinished) {
        statusText = @"当前已是最新版本";
        pillText = @"已是最新";
        pillTextColor = NSColor.systemGreenColor;
        pillFillColor = [NSColor.systemGreenColor colorWithAlphaComponent:0.14];
    } else if (updateConfigured) {
        pillText = @"检查中";
    }
    NSString *detailText = updateConfigured
        ? (self.updateAvailable ? @"下载 DMG 后，将其中的 Puncta 拖入「应用程序」以替换旧版本。" : @"启动时会自动检查 GitHub Release，也可以随时手动查看。")
        : @"在源码中配置 GitHub Release 地址后将自动启用更新检查。";

    [root addSubview:[self settingsSectionLabelWithText:@"版本状态" frame:NSMakeRect(234, 482, 300, 16)]];

    NSBox *card = [self settingsCardWithFrame:NSMakeRect(232, 394, 600, 80)];
    [root addSubview:card];
    NSView *content = card.contentView;

    NSColor *badgeTint = self.updateAvailable ? NSColor.controlAccentColor : NSColor.secondaryLabelColor;
    NSColor *badgeFill = self.updateAvailable ? [NSColor.controlAccentColor colorWithAlphaComponent:0.14] : [NSColor.labelColor colorWithAlphaComponent:0.06];
    [content addSubview:[self settingsIconBadgeWithSymbol:@"arrow.down.circle"
                                                tintColor:badgeTint
                                          backgroundColor:badgeFill
                                                    frame:NSMakeRect(16, 21, 36, 36)
                                          symbolPointSize:16]];

    NSTextField *status = [self labelWithText:statusText size:14 weight:NSFontWeightSemibold color:NSColor.labelColor];
    status.frame = NSMakeRect(64, 43, 400, 18);
    [content addSubview:status];

    [content addSubview:[self settingsStatusPillWithText:pillText
                                               textColor:pillTextColor
                                               fillColor:pillFillColor
                                                topRight:NSMakePoint(582, 61)]];

    NSTextField *detail = [self labelWithText:detailText size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    detail.frame = NSMakeRect(64, 19, 518, 17);
    detail.lineBreakMode = NSLineBreakByTruncatingTail;
    [content addSubview:detail];

    NSButton *check = [NSButton buttonWithTitle:@"立即检查" target:self action:@selector(checkForUpdatesManually:)];
    check.frame = NSMakeRect(232, 350, 96, 28);
    check.enabled = updateConfigured;
    [root addSubview:check];

    NSButton *download = [NSButton buttonWithTitle:(updateConfigured ? (self.updateAvailable ? @"下载新版本" : @"打开 Release") : @"等待配置") target:self action:@selector(openReleasePage:)];
    download.frame = NSMakeRect(338, 350, 114, 28);
    download.enabled = updateConfigured;
    [root addSubview:download];
}

- (void)addMenuPageToView:(NSView *)root {
    [self addPageTitle:@"右键菜单" hint:@"拖动功能左侧的手柄或点击上下箭头调整顺序，勾选决定是否显示。" toView:root];

    NSButton *context = [NSButton checkboxWithTitle:@"只显示适用于所选文件类型的工具" target:self action:@selector(settingsCheckboxChanged:)];
    context.identifier = @"contextualMenus";
    context.state = [self.settings[@"contextualMenus"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    context.frame = NSMakeRect(232, 473, 380, 22);
    [root addSubview:context];

    NSButton *add = [NSButton buttonWithTitle:@"添加应用…" target:self action:@selector(addCustomOpenApplication:)];
    add.image = [self symbolImageNamed:@"plus" pointSize:12.0 weight:NSFontWeightMedium];
    add.imagePosition = NSImageLeading;
    add.frame = NSMakeRect(718, 470, 114, 28);
    [root addSubview:add];

    NSBox *listCard = [self settingsCardWithFrame:NSMakeRect(232, 72, 600, 386)];
    [root addSubview:listCard];

    self.menuScrollView = [[NSScrollView alloc] initWithFrame:listCard.contentView.bounds];
    self.menuScrollView.hasVerticalScroller = YES;
    self.menuScrollView.autohidesScrollers = YES;
    self.menuScrollView.borderType = NSNoBorder;
    self.menuScrollView.drawsBackground = NO;
    [listCard.contentView addSubview:self.menuScrollView];

    NSArray *rows = [self featureRows];
    NSArray *applications = self.settings[@"customOpenApplications"];
    BOOL hasCustomApps = applications.count > 0;
    CGFloat contentHeight = (hasCustomApps ? 28 + applications.count * 46 + 30 : 0) + rows.count * QRFeatureRowHeight + 8;
    CGFloat height = MAX(384, contentHeight);
    QRFeatureList *list = [[QRFeatureList alloc] initWithFrame:NSMakeRect(0, 0, 598, height)];
    self.menuScrollView.documentView = list;

    CGFloat cursorY = height - 4;
    if (hasCustomApps) {
        NSTextField *appSection = [self labelWithText:@"已添加的一级菜单应用" size:11.5 weight:NSFontWeightSemibold color:NSColor.secondaryLabelColor];
        appSection.frame = NSMakeRect(16, cursorY - 20, 240, 14);
        [list addSubview:appSection];
        cursorY -= 28;

        for (NSUInteger index = 0; index < applications.count; index++) {
            NSDictionary *application = applications[index];
            NSString *path = application[@"path"];
            CGFloat rowY = cursorY - 46;

            NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(16, rowY + 11, 24, 24)];
            icon.image = [NSWorkspace.sharedWorkspace iconForFile:path];
            icon.imageScaling = NSImageScaleProportionallyUpOrDown;
            [list addSubview:icon];

            NSString *title = [NSString stringWithFormat:@"用 %@ 打开", application[@"name"]];
            NSTextField *name = [self labelWithText:title size:13 weight:NSFontWeightMedium color:NSColor.labelColor];
            name.frame = NSMakeRect(50, rowY + 23, 456, 17);
            name.lineBreakMode = NSLineBreakByTruncatingTail;
            [list addSubview:name];

            BOOL valid = [self isValidApplicationURL:[NSURL fileURLWithPath:path]];
            NSString *detail = valid ? path : [@"应用不可用 · " stringByAppendingString:path];
            NSTextField *label = [self labelWithText:detail size:11 weight:NSFontWeightRegular color:(valid ? NSColor.secondaryLabelColor : NSColor.systemOrangeColor)];
            label.frame = NSMakeRect(50, rowY + 6, 456, 15);
            label.lineBreakMode = NSLineBreakByTruncatingMiddle;
            [list addSubview:label];

            NSButton *remove = [NSButton buttonWithTitle:@"移除" target:self action:@selector(removeCustomOpenApplication:)];
            remove.identifier = application[@"id"];
            remove.controlSize = NSControlSizeSmall;
            remove.frame = NSMakeRect(516, rowY + 12, 60, 22);
            [list addSubview:remove];

            if (index + 1 < applications.count) {
                NSBox *divider = [[NSBox alloc] initWithFrame:NSMakeRect(16, rowY, 566, 1)];
                divider.boxType = NSBoxSeparator;
                [list addSubview:divider];
            }
            cursorY = rowY;
        }

        NSBox *sectionDivider = [[NSBox alloc] initWithFrame:NSMakeRect(0, cursorY, 598, 1)];
        sectionDivider.boxType = NSBoxSeparator;
        [list addSubview:sectionDivider];

        NSTextField *featureSection = [self labelWithText:@"内置功能" size:11.5 weight:NSFontWeightSemibold color:NSColor.secondaryLabelColor];
        featureSection.frame = NSMakeRect(16, cursorY - 22, 200, 14);
        [list addSubview:featureSection];
        cursorY -= 30;
    }

    list.featureTop = cursorY;
    list.featureCount = rows.count;
    [list registerForDraggedTypes:@[QRFeatureDragType]];
    __weak typeof(self) weakSelf = self;
    list.moveFeature = ^(NSString *key, NSInteger index) {
        [weakSelf moveFeatureKey:key toIndex:index];
    };
    NSImage *grip = [self symbolImageNamed:@"line.3.horizontal" pointSize:12 weight:NSFontWeightMedium];
    NSImage *upIcon = [self symbolImageNamed:@"chevron.up" pointSize:10.5 weight:NSFontWeightMedium];
    NSImage *downIcon = [self symbolImageNamed:@"chevron.down" pointSize:10.5 weight:NSFontWeightMedium];

    NSUInteger enabledCount = 0;
    for (NSUInteger i = 0; i < rows.count; i++) {
        NSDictionary *row = rows[i];
        BOOL rowEnabled = [self.settings[row[@"key"]] boolValue];
        if (rowEnabled) enabledCount++;
        CGFloat rowY = cursorY - QRFeatureRowHeight;
        QRFeatureHandle *handle = [[QRFeatureHandle alloc] initWithFrame:NSMakeRect(4, rowY, 28, QRFeatureRowHeight)];
        handle.identifier = row[@"key"];
        handle.image = grip;
        handle.contentTintColor = NSColor.tertiaryLabelColor;
        handle.toolTip = @"拖动排序";
        [list addSubview:handle];

        NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(36, rowY + 11, 16, 16)];
        icon.image = QRFeatureIcon(row);
        [list addSubview:icon];

        NSButton *check = [NSButton checkboxWithTitle:row[@"title"] target:self action:@selector(settingsCheckboxChanged:)];
        check.identifier = row[@"key"];
        check.state = rowEnabled ? NSControlStateValueOn : NSControlStateValueOff;
        check.frame = NSMakeRect(60, rowY + 8, 266, 22);
        [list addSubview:check];

        NSTextField *category = [self labelWithText:row[@"category"] size:11.5 weight:NSFontWeightRegular color:NSColor.tertiaryLabelColor];
        category.alignment = NSTextAlignmentRight;
        category.frame = NSMakeRect(330, rowY + 11, 90, 16);
        [list addSubview:category];

        NSButton *pin = [NSButton checkboxWithTitle:@"置顶" target:self action:@selector(pinFeatureChanged:)];
        pin.identifier = row[@"key"];
        pin.controlSize = NSControlSizeSmall;
        pin.state = [self.settings[@"pinnedFeatures"] containsObject:row[@"key"]] ? NSControlStateValueOn : NSControlStateValueOff;
        pin.frame = NSMakeRect(432, rowY + 10, 58, 18);
        [pin setAccessibilityLabel:[row[@"title"] stringByAppendingString:@"：置顶"]];
        [list addSubview:pin];

        for (NSInteger delta = -1; delta <= 1; delta += 2) {
            NSButton *move = [NSButton buttonWithTitle:@"" target:self action:@selector(moveFeature:)];
            move.image = delta < 0 ? upIcon : downIcon;
            move.imagePosition = NSImageOnly;
            move.controlSize = NSControlSizeSmall;
            move.identifier = row[@"key"];
            move.tag = delta;
            move.enabled = delta < 0 ? i > 0 : i + 1 < rows.count;
            move.frame = NSMakeRect(delta < 0 ? 502 : 536, rowY + 8, 28, 22);
            [move setAccessibilityLabel:[NSString stringWithFormat:@"%@：%@", row[@"title"], delta < 0 ? @"上移" : @"下移"]];
            [list addSubview:move];
        }

        if (i + 1 < rows.count) {
            NSBox *divider = [[NSBox alloc] initWithFrame:NSMakeRect(36, rowY, 546, 1)];
            divider.boxType = NSBoxSeparator;
            [list addSubview:divider];
        }
        cursorY = rowY;
    }

    [list scrollPoint:NSMakePoint(0, MAX(0, height - 384))];

    NSButton *all = [NSButton buttonWithTitle:@"全部启用" target:self action:@selector(enableAllSettings:)];
    all.frame = NSMakeRect(232, 30, 92, 28);
    [root addSubview:all];

    NSButton *reset = [NSButton buttonWithTitle:@"重置菜单" target:self action:@selector(resetSettings:)];
    reset.frame = NSMakeRect(334, 30, 92, 28);
    [root addSubview:reset];

    NSUInteger pinnedCount = [self.settings[@"pinnedFeatures"] count];
    NSString *summaryText = hasCustomApps
        ? [NSString stringWithFormat:@"已启用 %lu / %lu 项 · 置顶 %lu 项 · 应用 %lu 个",
           (unsigned long)enabledCount, (unsigned long)rows.count, (unsigned long)pinnedCount, (unsigned long)applications.count]
        : [NSString stringWithFormat:@"已启用 %lu / %lu 项 · 已置顶 %lu 项",
           (unsigned long)enabledCount, (unsigned long)rows.count, (unsigned long)pinnedCount];
    NSTextField *summary = [self labelWithText:summaryText size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    summary.alignment = NSTextAlignmentRight;
    summary.frame = NSMakeRect(442, 36, 390, 16);
    [root addSubview:summary];
}

- (void)addTemplatePageToView:(NSView *)root {
    [self addPageTitle:@"文件模板" hint:@"编辑各类型新建文件的默认内容，或导入文件与文件夹模板。" toView:root];

    [root addSubview:[self settingsSectionLabelWithText:@"文本模板编辑器" frame:NSMakeRect(234, 482, 300, 16)]];

    NSBox *editorCard = [self settingsCardWithFrame:NSMakeRect(232, 184, 600, 290)];
    [root addSubview:editorCard];
    NSView *editorContent = editorCard.contentView;

    NSTextField *typeLabel = [self labelWithText:@"文件类型" size:13 weight:NSFontWeightMedium color:NSColor.labelColor];
    typeLabel.frame = NSMakeRect(16, 255, 62, 18);
    [editorContent addSubview:typeLabel];

    NSArray<NSString *> *extensions = @[@"txt", @"md", @"json", @"csv", @"html", @"yaml", @"xml", @"sh", @"py", @"js", @"ts", @"css"];
    self.templatePopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(84, 251, 146, 26)];
    [self.templatePopup addItemsWithTitles:extensions];
    for (NSMenuItem *item in self.templatePopup.itemArray) item.image = QRFileIcon(item.title);
    [self.templatePopup selectItemWithTitle:@"md"];
    self.templatePopup.target = self;
    self.templatePopup.action = @selector(templateExtensionChanged:);
    [editorContent addSubview:self.templatePopup];

    NSButton *reset = [NSButton buttonWithTitle:@"恢复默认" target:self action:@selector(resetSelectedTemplate:)];
    reset.frame = NSMakeRect(386, 250, 92, 28);
    [editorContent addSubview:reset];

    NSButton *save = [NSButton buttonWithTitle:@"保存模板" target:self action:@selector(saveTemplatePage:)];
    save.frame = NSMakeRect(486, 250, 96, 28);
    [editorContent addSubview:save];

    [self addCardSeparatorAtY:238 inset:16 toCard:editorCard];

    NSBox *textFrame = [[NSBox alloc] initWithFrame:NSMakeRect(16, 16, 566, 208)];
    textFrame.boxType = NSBoxCustom;
    textFrame.titlePosition = NSNoTitle;
    textFrame.contentViewMargins = NSZeroSize;
    textFrame.cornerRadius = 7;
    textFrame.borderWidth = 1;
    textFrame.fillColor = NSColor.textBackgroundColor;
    textFrame.borderColor = [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        NSAppearanceName match = [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        if ([match isEqualToString:NSAppearanceNameDarkAqua]) {
            return [NSColor.labelColor colorWithAlphaComponent:0.12];
        }
        return [NSColor.labelColor colorWithAlphaComponent:0.10];
    }];
    [editorContent addSubview:textFrame];

    NSScrollView *scrollView = [[NSScrollView alloc] initWithFrame:textFrame.contentView.bounds];
    scrollView.hasVerticalScroller = YES;
    scrollView.autohidesScrollers = YES;
    scrollView.borderType = NSNoBorder;
    scrollView.drawsBackground = NO;
    [textFrame.contentView addSubview:scrollView];

    self.templateTextView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 564, 206)];
    self.templateTextView.autoresizingMask = NSViewWidthSizable;
    self.templateTextView.font = [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];
    self.templateTextView.textColor = NSColor.labelColor;
    self.templateTextView.insertionPointColor = NSColor.labelColor;
    self.templateTextView.backgroundColor = NSColor.textBackgroundColor;
    self.templateTextView.textContainerInset = NSMakeSize(10, 10);
    self.templateTextView.richText = NO;
    self.templateTextView.automaticQuoteSubstitutionEnabled = NO;
    self.templateTextView.automaticDashSubstitutionEnabled = NO;
    scrollView.documentView = self.templateTextView;
    [self templateExtensionChanged:self.templatePopup];

    [root addSubview:[self settingsSectionLabelWithText:@"导入外部模板" frame:NSMakeRect(234, 148, 300, 16)]];

    NSBox *importCard = [self settingsCardWithFrame:NSMakeRect(232, 36, 600, 104)];
    [root addSubview:importCard];
    NSView *importContent = importCard.contentView;

    NSArray *importedEntries = [self.settings[@"importedTemplates"] isKindOfClass:NSArray.class] ? self.settings[@"importedTemplates"] : @[];

    NSTextField *importLabel = [self labelWithText:@"文件与文件夹模板" size:13 weight:NSFontWeightSemibold color:NSColor.labelColor];
    importLabel.frame = NSMakeRect(16, 71, 220, 18);
    [importContent addSubview:importLabel];

    [importContent addSubview:[self settingsStatusPillWithText:[NSString stringWithFormat:@"已导入 %lu 个", (unsigned long)importedEntries.count]
                                                     textColor:NSColor.secondaryLabelColor
                                                     fillColor:[NSColor.labelColor colorWithAlphaComponent:0.07]
                                                      topRight:NSMakePoint(582, 89)]];

    NSTextField *help = [self labelWithText:@"支持 Office 文档与文件夹，导入时保存独立副本，可在右键「新建文件」中使用。" size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    help.frame = NSMakeRect(16, 51, 566, 16);
    [importContent addSubview:help];

    self.importedTemplatePopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(16, 14, 386, 26)];
    for (NSDictionary *entry in importedEntries) [self.importedTemplatePopup addItemWithTitle:entry[@"name"]];
    [importContent addSubview:self.importedTemplatePopup];

    NSButton *import = [NSButton buttonWithTitle:@"导入…" target:self action:@selector(importTemplate:)];
    import.frame = NSMakeRect(410, 13, 84, 28);
    [importContent addSubview:import];

    NSButton *remove = [NSButton buttonWithTitle:@"移除" target:self action:@selector(removeImportedTemplate:)];
    remove.frame = NSMakeRect(502, 13, 80, 28);
    remove.enabled = importedEntries.count > 0;
    [importContent addSubview:remove];
}

- (void)addFavoriteDirectoryPageToView:(NSView *)root {
    [self addPageTitle:@"常用目录" hint:@"配置后将出现在“复制到”与“移动到”菜单中。" toView:root];

    [root addSubview:[self settingsSectionLabelWithText:@"快捷目标目录" frame:NSMakeRect(234, 482, 300, 16)]];

    NSBox *card = [self settingsCardWithFrame:NSMakeRect(232, 268, 600, 206)];
    [root addSubview:card];
    NSView *content = card.contentView;
    BOOL anyConfigured = NO;

    for (NSInteger i = 1; i <= 3; i++) {
        CGFloat rowY = 136 - (i - 1) * 68;
        if (i > 1) {
            [self addCardSeparatorAtY:(rowY + 68) inset:16 toCard:card];
        }

        NSString *name = self.settings[[NSString stringWithFormat:@"favoriteDir%ldName", (long)i]] ?: @"";
        NSString *path = self.settings[[NSString stringWithFormat:@"favoriteDir%ldPath", (long)i]] ?: @"";
        BOOL hasPath = path.length > 0;
        if (hasPath) anyConfigured = YES;

        NSColor *badgeTint = hasPath ? NSColor.controlAccentColor : NSColor.secondaryLabelColor;
        NSColor *badgeFill = hasPath ? [NSColor.controlAccentColor colorWithAlphaComponent:0.13] : [NSColor.labelColor colorWithAlphaComponent:0.06];
        [content addSubview:[self settingsIconBadgeWithSymbol:@"folder"
                                                    tintColor:badgeTint
                                              backgroundColor:badgeFill
                                                        frame:NSMakeRect(16, rowY + 17, 34, 34)
                                              symbolPointSize:15]];

        NSString *titleText = hasPath
            ? [NSString stringWithFormat:@"目录 %ld · %@", (long)i, name.length > 0 ? name : path.lastPathComponent]
            : [NSString stringWithFormat:@"目录 %ld", (long)i];
        NSTextField *titleLabel = [self labelWithText:titleText size:13.5 weight:NSFontWeightSemibold color:NSColor.labelColor];
        titleLabel.frame = NSMakeRect(62, rowY + 37, 416, 18);
        titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [content addSubview:titleLabel];

        NSTextField *pathLabel = [self labelWithText:(hasPath ? path : @"尚未设置目录")
                                                size:12
                                              weight:NSFontWeightRegular
                                               color:(hasPath ? NSColor.secondaryLabelColor : NSColor.tertiaryLabelColor)];
        pathLabel.frame = NSMakeRect(62, rowY + 16, 416, 16);
        pathLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [content addSubview:pathLabel];

        NSButton *choose = [NSButton buttonWithTitle:(hasPath ? @"更换…" : @"选择…") target:self action:@selector(chooseFavoriteDirectoryButton:)];
        choose.frame = NSMakeRect(492, rowY + 20, 90, 28);
        choose.tag = i;
        [content addSubview:choose];
    }

    NSButton *clear = [NSButton buttonWithTitle:@"清空全部" target:self action:@selector(clearFavoriteDirectories:)];
    clear.frame = NSMakeRect(232, 224, 96, 28);
    clear.enabled = anyConfigured;
    [root addSubview:clear];

    NSTextField *footerNote = [self labelWithText:@"最多支持固定 3 个常用位置，选中文件后可一键复制或移动过去。" size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    footerNote.frame = NSMakeRect(340, 230, 492, 16);
    [root addSubview:footerNote];
}

- (void)addTerminalPageToView:(NSView *)root {
    [self addPageTitle:@"打开方式" hint:@"配置默认终端与常用应用；添加一级菜单应用请前往「右键菜单」。" toView:root];

    [root addSubview:[self settingsSectionLabelWithText:@"默认终端" frame:NSMakeRect(234, 482, 300, 16)]];

    NSBox *terminalCard = [self settingsCardWithFrame:NSMakeRect(232, 398, 600, 76)];
    [root addSubview:terminalCard];
    NSView *terminalContent = terminalCard.contentView;

    NSString *selectedTerminalKey = [self.settings[@"terminalPreference"] isKindOfClass:NSString.class] ? self.settings[@"terminalPreference"] : @"terminal";
    NSURL *selectedTerminalURL = nil;
    for (NSDictionary *terminal in QRTerminals()) {
        if ([terminal[@"key"] isEqual:selectedTerminalKey]) {
            selectedTerminalURL = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:terminal[@"bundle"]];
            break;
        }
    }
    if (selectedTerminalURL) {
        NSImageView *terminalIcon = [[NSImageView alloc] initWithFrame:NSMakeRect(16, 20, 34, 34)];
        terminalIcon.image = [[NSWorkspace sharedWorkspace] iconForFile:selectedTerminalURL.path];
        terminalIcon.imageScaling = NSImageScaleProportionallyUpOrDown;
        [terminalContent addSubview:terminalIcon];
    } else {
        [terminalContent addSubview:[self settingsIconBadgeWithSymbol:@"terminal"
                                                            tintColor:NSColor.secondaryLabelColor
                                                      backgroundColor:[NSColor.labelColor colorWithAlphaComponent:0.06]
                                                                frame:NSMakeRect(16, 20, 34, 34)
                                                      symbolPointSize:15]];
    }

    NSTextField *terminalTitle = [self labelWithText:@"在终端打开" size:13.5 weight:NSFontWeightSemibold color:NSColor.labelColor];
    terminalTitle.frame = NSMakeRect(62, 40, 260, 18);
    [terminalContent addSubview:terminalTitle];

    NSTextField *terminalSubtitle = [self labelWithText:@"右键文件时打开其所在文件夹" size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    terminalSubtitle.frame = NSMakeRect(62, 19, 260, 16);
    [terminalContent addSubview:terminalSubtitle];

    self.terminalPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(338, 24, 158, 26)];
    NSArray *selectedBundles = [self.settings[@"customOpenApplications"] valueForKey:@"bundleIdentifier"];
    for (NSDictionary *terminal in QRTerminals()) {
        if ([terminal[@"key"] isEqual:@"pebrel"] && ![selectedBundles containsObject:terminal[@"bundle"]] &&
            ![self.settings[@"terminalPreference"] isEqual:terminal[@"key"]]) continue;
        [self.terminalPopup addItemWithTitle:terminal[@"name"]];
        NSMenuItem *item = self.terminalPopup.lastItem;
        item.representedObject = terminal[@"key"];
        NSURL *appURL = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:terminal[@"bundle"]];
        NSImage *menuIcon = [self menuBarSafeAppIconAtURL:appURL size:16.0] ?: [self symbolImageNamed:@"terminal" pointSize:12.5 weight:NSFontWeightRegular];
        item.image = menuIcon;
        if ([terminal[@"key"] isEqual:self.settings[@"terminalPreference"]]) [self.terminalPopup selectItem:item];
    }
    [terminalContent addSubview:self.terminalPopup];

    NSButton *save = [NSButton buttonWithTitle:@"保存" target:self action:@selector(saveTerminalPage:)];
    save.frame = NSMakeRect(504, 23, 78, 28);
    [terminalContent addSubview:save];

    [root addSubview:[self settingsSectionLabelWithText:@"常用应用" frame:NSMakeRect(234, 362, 300, 16)]];

    NSBox *preferredCard = [self settingsCardWithFrame:NSMakeRect(232, 232, 600, 122)];
    [root addSubview:preferredCard];
    NSView *preferredContent = preferredCard.contentView;

    NSString *preferredPath = [self.settings[@"preferredApplication"] isKindOfClass:NSString.class] ? self.settings[@"preferredApplication"] : @"";
    NSURL *preferredURL = preferredPath.length ? [NSURL fileURLWithPath:preferredPath] : nil;
    BOOL preferredValid = preferredURL && [self isValidApplicationURL:preferredURL];

    NSTextField *preferredTitle = [self labelWithText:@"“用常用应用打开”默认目标" size:13 weight:NSFontWeightSemibold color:NSColor.labelColor];
    preferredTitle.frame = NSMakeRect(16, 90, 320, 18);
    [preferredContent addSubview:preferredTitle];

    NSString *statusText = preferredValid ? @"已设定" : (preferredPath.length ? @"应用不可用" : @"未设定");
    NSColor *statusTextColor = preferredValid ? NSColor.systemGreenColor : (preferredPath.length ? NSColor.systemOrangeColor : NSColor.secondaryLabelColor);
    NSColor *statusFillColor = preferredValid
        ? [NSColor.systemGreenColor colorWithAlphaComponent:0.14]
        : (preferredPath.length ? [NSColor.systemOrangeColor colorWithAlphaComponent:0.14] : [NSColor.labelColor colorWithAlphaComponent:0.07]);
    [preferredContent addSubview:[self settingsStatusPillWithText:statusText
                                                        textColor:statusTextColor
                                                        fillColor:statusFillColor
                                                         topRight:NSMakePoint(582, 108)]];

    [self addCardSeparatorAtY:76 inset:16 toCard:preferredCard];

    if (preferredValid) {
        NSImageView *preferredIcon = [[NSImageView alloc] initWithFrame:NSMakeRect(16, 19, 38, 38)];
        preferredIcon.image = [[NSWorkspace sharedWorkspace] iconForFile:preferredURL.path];
        preferredIcon.imageScaling = NSImageScaleProportionallyUpOrDown;
        [preferredContent addSubview:preferredIcon];
    } else {
        NSColor *placeholderTint = preferredPath.length ? NSColor.systemOrangeColor : NSColor.tertiaryLabelColor;
        [preferredContent addSubview:[self settingsIconBadgeWithSymbol:@"app.dashed"
                                                             tintColor:placeholderTint
                                                       backgroundColor:[NSColor.labelColor colorWithAlphaComponent:0.05]
                                                                 frame:NSMakeRect(16, 19, 38, 38)
                                                       symbolPointSize:17]];
    }

    NSString *preferredName = preferredValid ? [self applicationDisplayNameAtURL:preferredURL] : (preferredPath.length ? @"常用应用不可用" : @"尚未选择常用应用");
    NSTextField *preferredNameLabel = [self labelWithText:preferredName size:13.5 weight:NSFontWeightSemibold color:(preferredValid ? NSColor.labelColor : NSColor.secondaryLabelColor)];
    preferredNameLabel.frame = NSMakeRect(66, 40, 334, 18);
    preferredNameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [preferredContent addSubview:preferredNameLabel];

    NSString *preferredDetail = preferredPath.length ? preferredPath : @"未设定时，首次点击该菜单项会自动弹出应用选择器";
    NSTextField *preferredPathLabel = [self labelWithText:preferredDetail size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    preferredPathLabel.frame = NSMakeRect(66, 19, 334, 16);
    preferredPathLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [preferredContent addSubview:preferredPathLabel];

    NSButton *clear = [NSButton buttonWithTitle:@"清除" target:self action:@selector(clearPreferredApplication:)];
    clear.frame = NSMakeRect(410, 24, 72, 28);
    clear.enabled = preferredPath.length > 0;
    [preferredContent addSubview:clear];

    NSButton *choose = [NSButton buttonWithTitle:(preferredPath.length ? @"更换…" : @"选择应用…") target:self action:@selector(choosePreferredApplication:)];
    choose.frame = NSMakeRect(490, 24, 92, 28);
    [preferredContent addSubview:choose];

    [root addSubview:[self settingsSectionLabelWithText:@"右键菜单中的其他打开方式" frame:NSMakeRect(234, 196, 300, 16)]];

    NSBox *quickAccessCard = [self settingsCardWithFrame:NSMakeRect(232, 76, 600, 112)];
    [root addSubview:quickAccessCard];
    NSView *quickContent = quickAccessCard.contentView;

    [quickContent addSubview:[self settingsIconBadgeWithSymbol:@"contextualmenu.and.cursorarrow"
                                                     tintColor:NSColor.controlAccentColor
                                               backgroundColor:[NSColor.controlAccentColor colorWithAlphaComponent:0.13]
                                                         frame:NSMakeRect(16, 67, 32, 32)
                                               symbolPointSize:14]];

    NSArray *customApps = [self.settings[@"customOpenApplications"] isKindOfClass:NSArray.class] ? self.settings[@"customOpenApplications"] : @[];
    NSTextField *customTitle = [self labelWithText:@"一级菜单自定义应用" size:13 weight:NSFontWeightSemibold color:NSColor.labelColor];
    customTitle.frame = NSMakeRect(58, 86, 260, 18);
    [quickContent addSubview:customTitle];

    NSString *customDetail = customApps.count > 0
        ? [NSString stringWithFormat:@"已添加 %lu 个应用，直接显示在访达右键一级菜单。", (unsigned long)customApps.count]
        : @"可将任意本地应用直接添加到访达右键一级菜单。";
    NSTextField *customSubtitle = [self labelWithText:customDetail size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    customSubtitle.frame = NSMakeRect(58, 65, 404, 16);
    customSubtitle.lineBreakMode = NSLineBreakByTruncatingTail;
    [quickContent addSubview:customSubtitle];

    NSButton *goMenu = [NSButton buttonWithTitle:@"前往右键菜单…" target:self action:@selector(settingNavigationClicked:)];
    goMenu.identifier = @"menu";
    goMenu.frame = NSMakeRect(472, 69, 110, 28);
    [quickContent addSubview:goMenu];

    [self addCardSeparatorAtY:55 inset:16 toCard:quickAccessCard];

    BOOL hasVSCode = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:@"com.microsoft.VSCode"] != nil;
    BOOL hasCursor = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:@"com.todesktop.230313mzl4w4u92"] != nil;
    NSTextField *builtinTitle = [self labelWithText:@"内置打开项检测" size:12.5 weight:NSFontWeightMedium color:NSColor.labelColor];
    builtinTitle.frame = NSMakeRect(16, 29, 200, 17);
    [quickContent addSubview:builtinTitle];

    NSString *builtinStatus = [NSString stringWithFormat:@"VS Code：%@   ·   Cursor：%@   ·   临时选择：每次弹窗指定应用",
                               hasVSCode ? @"已安装" : @"未检测到",
                               hasCursor ? @"已安装" : @"未检测到"];
    NSTextField *builtinDetail = [self labelWithText:builtinStatus size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    builtinDetail.frame = NSMakeRect(16, 10, 566, 16);
    builtinDetail.lineBreakMode = NSLineBreakByTruncatingTail;
    [quickContent addSubview:builtinDetail];
}

- (void)addLoginPageToView:(NSView *)root {
    BOOL enabled = [self isLoginItemEnabled];
    [self addPageTitle:@"开机启动" hint:@"控制登录 macOS 后是否自动启动 Puncta。" toView:root];

    [root addSubview:[self settingsSectionLabelWithText:@"启动行为" frame:NSMakeRect(234, 482, 300, 16)]];

    NSBox *card = [self settingsCardWithFrame:NSMakeRect(232, 398, 600, 76)];
    [root addSubview:card];
    NSView *content = card.contentView;

    NSColor *badgeTint = enabled ? NSColor.systemGreenColor : NSColor.secondaryLabelColor;
    NSColor *badgeFill = enabled ? [NSColor.systemGreenColor colorWithAlphaComponent:0.14] : [NSColor.labelColor colorWithAlphaComponent:0.06];
    [content addSubview:[self settingsIconBadgeWithSymbol:@"power"
                                                tintColor:badgeTint
                                          backgroundColor:badgeFill
                                                    frame:NSMakeRect(16, 20, 34, 34)
                                          symbolPointSize:15]];

    NSTextField *status = [self labelWithText:@"登录时自动启动" size:13.5 weight:NSFontWeightSemibold color:NSColor.labelColor];
    status.frame = NSMakeRect(62, 40, 160, 18);
    [status sizeToFit];
    [content addSubview:status];

    NSBox *pill = [self settingsStatusPillWithText:(enabled ? @"已开启" : @"未开启")
                                         textColor:(enabled ? NSColor.systemGreenColor : NSColor.secondaryLabelColor)
                                         fillColor:(enabled ? [NSColor.systemGreenColor colorWithAlphaComponent:0.14] : [NSColor.labelColor colorWithAlphaComponent:0.07])
                                          topRight:NSMakePoint(0, 59)];
    NSRect pillFrame = pill.frame;
    pillFrame.origin.x = ceil(NSMaxX(status.frame)) + 8.0;
    pill.frame = pillFrame;
    [content addSubview:pill];

    NSTextField *detail = [self labelWithText:(enabled ? @"已开启，下次登录会自动在菜单栏静默运行。" : @"未开启，需要手动打开 Puncta。")
                                         size:12
                                       weight:NSFontWeightRegular
                                        color:NSColor.secondaryLabelColor];
    detail.frame = NSMakeRect(62, 19, 384, 16);
    [content addSubview:detail];

    NSButton *toggle = [NSButton buttonWithTitle:(enabled ? @"关闭开机启动" : @"开启开机启动") target:self action:@selector(toggleLoginItem:)];
    toggle.frame = NSMakeRect(462, 23, 120, 28);
    [content addSubview:toggle];

    NSTextField *footerNote = [self labelWithText:@"开启后仅在系统菜单栏驻留后台图标，不会在登录时主动弹出设置窗口。" size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    footerNote.frame = NSMakeRect(234, 370, 596, 16);
    [root addSubview:footerNote];
}

- (NSTextField *)labelWithText:(NSString *)text size:(CGFloat)size bold:(BOOL)bold color:(NSColor *)color {
    return [self labelWithText:text size:size weight:(bold ? NSFontWeightBold : NSFontWeightRegular) color:color];
}

- (NSTextField *)labelWithText:(NSString *)text size:(CGFloat)size weight:(NSFontWeight)weight color:(NSColor *)color {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    return label;
}

- (void)settingsCheckboxChanged:(NSButton *)sender {
    self.settings[sender.identifier] = @(sender.state == NSControlStateValueOn);
    [self saveSettings];
}

- (void)markPermissionGuideSeen:(id)sender {
    self.settings[@"hasSeenPermissionGuide"] = @YES;
    [self saveSettings];
    self.settingsPage = @"menu";
    [self rebuildSettingsWindow];
}

// Test effective access without reading any database contents.
- (NSNumber *)diskAccessAvailable {
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/com.apple.TCC/TCC.db"];
    int descriptor = open(path.fileSystemRepresentation, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    if (descriptor >= 0) {
        close(descriptor);
        return @YES;
    }
    return (errno == EPERM || errno == EACCES) ? @NO : nil;
}

- (void)updatePermissionStatus:(NSTextField *)label available:(NSNumber *)available {
    label.stringValue = !available ? @"无法检测" : available.boolValue ? @"✓ 已开启" : @"未开启";
    label.textColor = available.boolValue ? NSColor.systemGreenColor : NSColor.secondaryLabelColor;
}

- (void)refreshPermissions {
    [self updatePermissionStatus:self.finderStatus available:@(FIFinderSyncController.extensionEnabled)];
    [self updatePermissionStatus:self.diskStatus available:[self diskAccessAvailable]];
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    if (self.permissionTimer.valid) [self refreshPermissions];
}

- (void)presentSettingsWindow {
    [self.settingsWindow makeKeyAndOrderFront:nil];
    [self startPermissionUpdates];
}

- (void)startPermissionUpdates {
    if (![self.settingsPage isEqualToString:@"permissions"] || self.permissionTimer.valid) return;
    [self refreshPermissions];
    __weak typeof(self) weakSelf = self;
    self.permissionTimer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refreshPermissions];
    }];
}

- (void)windowWillClose:(NSNotification *)notification {
    [self stopPermissionUpdates];
}

- (void)stopPermissionUpdates {
    [self.permissionTimer invalidate];
    self.permissionTimer = nil;
}

- (void)openFinderExtensionSettings:(id)sender {
    [FIFinderSyncController showExtensionManagementInterface];
}

- (void)openFullDiskAccessSettings:(id)sender {
    [self openSystemSettingsURLString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"];
}

- (void)restartFinder:(id)sender {
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/usr/bin/killall";
    task.arguments = @[@"Finder"];
    @try {
        [task launch];
    } @catch (NSException *exception) {
        [self showError:exception.reason ?: @"重启 Finder 失败"];
    }
}

- (void)openSystemSettingsURLString:(NSString *)urlString {
    NSURL *url = [NSURL URLWithString:urlString];
    if (url) {
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
}

- (void)checkForUpdatesManually:(id)sender {
    self.updateCheckFinished = NO;
    self.updateCheckFailed = NO;
    self.settingsPage = @"update";
    [self rebuildSettingsWindow];
    [self checkForUpdatesSilently];
}

- (void)openReleasePage:(id)sender {
    if (QRReleasesURL.length == 0) {
        return;
    }
    NSString *urlString = self.latestDownloadURL.length > 0 ? self.latestDownloadURL : QRReleasesURL;
    NSURL *url = [NSURL URLWithString:urlString];
    if (url) {
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
}

- (void)enableAllSettings:(id)sender {
    for (NSDictionary<NSString *, NSString *> *row in [self featureRows]) {
        self.settings[row[@"key"]] = @YES;
    }
    [self saveSettings];
    [self rebuildSettingsWindow];
}

- (void)resetSettings:(id)sender {
    for (NSDictionary *row in QRFeatureRows()) self.settings[row[@"key"]] = @YES;
    self.settings[@"contextualMenus"] = @YES;
    self.settings[@"menuOrder"] = @[];
    self.settings[@"pinnedFeatures"] = @[];
    [self saveSettings];
    [self rebuildSettingsWindow];
}

- (void)checkForUpdatesSilently {
    if (QRLatestReleaseAPI.length == 0) {
        self.updateCheckFinished = YES;
        return;
    }
    NSURL *url = [NSURL URLWithString:QRLatestReleaseAPI];
    if (!url) {
        self.updateCheckFinished = YES;
        return;
    }

    NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12];
    [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSDictionary *json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        NSString *version = [json isKindOfClass:NSDictionary.class] ? [self normalizedVersionFromTag:json[@"tag_name"]] : nil;
        if (error || [(NSHTTPURLResponse *)response statusCode] != 200 || !version.length) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.updateCheckFailed = YES;
                self.updateCheckFinished = YES;
                if ([self.settingsPage isEqualToString:@"update"]) {
                    [self rebuildSettingsWindow];
                }
            });
            return;
        }

        NSString *htmlURL = json[@"html_url"];
        NSString *downloadURL = [self downloadURLFromReleaseJSON:json fallback:htmlURL];
        BOOL isNewer = [self isVersion:version newerThanVersion:QRProductVersion];

        dispatch_async(dispatch_get_main_queue(), ^{
            self.latestVersion = version;
            self.latestDownloadURL = downloadURL;
            self.updateAvailable = isNewer;
            self.updateCheckFailed = NO;
            self.updateCheckFinished = YES;
            if (isNewer) {
                self.settingsPage = @"update";
                [self showSettings:nil];
            } else if ([self.settingsPage isEqualToString:@"update"]) {
                [self rebuildSettingsWindow];
            }
        });
    }] resume];
}

- (NSString *)normalizedVersionFromTag:(NSString *)tag {
    if (![tag isKindOfClass:NSString.class]) {
        return nil;
    }
    if ([tag hasPrefix:@"v"] || [tag hasPrefix:@"V"]) {
        return [tag substringFromIndex:1];
    }
    return tag;
}

- (NSString *)downloadURLFromReleaseJSON:(NSDictionary *)json fallback:(NSString *)fallback {
    NSArray *assets = json[@"assets"];
    if ([assets isKindOfClass:NSArray.class]) {
        for (NSDictionary *asset in assets) {
            if (![asset isKindOfClass:NSDictionary.class]) {
                continue;
            }
            NSString *name = asset[@"name"];
            NSString *url = asset[@"browser_download_url"];
            if ([name isKindOfClass:NSString.class] && [name hasSuffix:@"-macOS-arm64.dmg"] && [url isKindOfClass:NSString.class]) {
                return url;
            }
        }
    }
    return [fallback isKindOfClass:NSString.class] ? fallback : QRReleasesURL;
}

- (BOOL)isVersion:(NSString *)candidate newerThanVersion:(NSString *)current {
    if (candidate.length == 0 || current.length == 0) {
        return NO;
    }
    NSArray<NSString *> *left = [candidate componentsSeparatedByString:@"."];
    NSArray<NSString *> *right = [current componentsSeparatedByString:@"."];
    NSInteger count = MAX(left.count, right.count);
    for (NSInteger i = 0; i < count; i++) {
        NSInteger a = i < left.count ? left[i].integerValue : 0;
        NSInteger b = i < right.count ? right[i].integerValue : 0;
        if (a > b) {
            return YES;
        }
        if (a < b) {
            return NO;
        }
    }
    return NO;
}

- (void)pollCommandFiles:(NSTimer *)timer {
    if (self.busy || NSApp.modalWindow) return;
    NSArray<NSURL *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtURL:[self commandDirectoryURL] includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:NULL];
    files = [files sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) { return [a.lastPathComponent compare:b.lastPathComponent]; }];
    for (NSURL *file in files) {
        if (![file.pathExtension isEqualToString:@"cmd"]) continue;
        NSString *command = [NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:NULL];
        if (!command) continue;
        if (![[NSFileManager defaultManager] removeItemAtURL:file error:NULL]) continue;
        [self handleCommandURLString:command source:@"command file"];
        break;
    }
}

- (NSURL *)commandDirectoryURL {
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Containers/com.puncta.macos.extension/Data/Library/Application Support/PunctaCommands"];
    return [NSURL fileURLWithPath:path];
}

- (void)handleGetURLEvent:(NSAppleEventDescriptor *)event withReplyEvent:(NSAppleEventDescriptor *)replyEvent {
    NSString *urlString = [[event paramDescriptorForKeyword:keyDirectObject] stringValue];
    [self handleCommandURLString:urlString source:@"URL event"];
}

- (void)handleCommandURLString:(NSString *)urlString source:(NSString *)source {
    [self log:[NSString stringWithFormat:@"%@ %@", source, urlString ?: @""]];
    NSURLComponents *components = [NSURLComponents componentsWithString:urlString ?: @""];
    if (![components.scheme isEqualToString:@"puncta"]) {
        return;
    }

    NSString *command = components.host;
    NSMutableDictionary<NSString *, NSString *> *params = [NSMutableDictionary dictionary];
    for (NSURLQueryItem *item in components.queryItems) {
        if (item.name && item.value) {
            params[item.name] = item.value;
        }
    }

    if (self.busy) { [self showError:@"当前操作尚未结束，请稍后再试。"]; return; }
    NSMutableSet *allowed = [NSMutableSet setWithArray:[QRFeatureRows() valueForKey:@"action"]];
    [allowed addObject:@"create"];
    [allowed addObject:@"open-custom"];
    for (NSInteger i = 1; i <= 3; i++) {
        [allowed addObject:[NSString stringWithFormat:@"copy-to-favorite%ld", (long)i]];
        [allowed addObject:[NSString stringWithFormat:@"move-to-favorite%ld", (long)i]];
    }
    if (![allowed containsObject:command]) return;
    NSString *directoryPath = params[@"dir"] ?: NSHomeDirectory();
    BOOL isDirectory = NO;
    if (!directoryPath.isAbsolutePath || ![[NSFileManager defaultManager] fileExistsAtPath:directoryPath isDirectory:&isDirectory] || !isDirectory) {
        [self showError:@"目标文件夹不存在或无法访问。"]; return;
    }
    NSURL *directory = [NSURL fileURLWithPath:directoryPath];
    NSArray *selected = [self pathListFromString:params[@"paths"] fallback:nil];
    if ([source isEqualToString:@"URL event"]) {
        NSAlert *confirm = [[NSAlert alloc] init]; confirm.messageText = @"执行外部链接请求的文件操作？";
        confirm.informativeText = [NSString stringWithFormat:@"操作：%@\n目录：%@\n所选文件：%lu", command, directory.path, (unsigned long)selected.count];
        [confirm addButtonWithTitle:@"执行"]; [confirm addButtonWithTitle:@"取消"];
        [NSApp activateIgnoringOtherApps:YES]; if ([confirm runModal] != NSAlertFirstButtonReturn) return;
    }
    if ([command hasPrefix:@"clipboard-"]) { [self saveClipboardAtDirectory:directory format:[command substringFromIndex:10]]; return; }
    if ([command hasPrefix:@"open-"]) { [self openPaths:selected directory:directory action:command customApplicationID:params[@"app"]]; return; }
    if ([command isEqualToString:@"project-create"] || [command isEqualToString:@"template-create"]) { [self createFromTemplateAtDirectory:directory imported:[command isEqualToString:@"template-create"]]; return; }
    if ([command hasPrefix:@"manifest-"]) { [self exportManifest:selected directory:directory format:[command substringFromIndex:9]]; return; }
    if ([command isEqualToString:@"pdf-images"] || [command isEqualToString:@"pdf-merge"]) { [self makePDF:selected directory:directory images:[command isEqualToString:@"pdf-images"]]; return; }
    if ([command isEqualToString:@"image-ocr"]) { [self recognizeImages:selected]; return; }
    if ([command isEqualToString:@"undo-last"]) { [self undoLastOperation:nil]; return; }
    if ([@[@"image-resize", @"image-target-size", @"image-strip-metadata", @"image-watermark", @"workflow-run"] containsObject:command]) { [self processImages:selected action:command]; return; }
    if ([command isEqualToString:@"create"]) {
        NSString *extension = params[@"ext"] ?: @"txt";
        if (![@[@"txt", @"md", @"json", @"csv", @"html", @"yaml", @"xml", @"sh", @"py", @"js", @"ts", @"css", @"docx", @"xlsx", @"pptx"] containsObject:extension]) { [self showError:@"不支持该文件类型。"]; return; }
        NSString *contents = [self templateForExtension:extension];
        [self createFileInDirectory:directory baseName:@"Untitled" extension:extension contents:contents];
    } else if ([command isEqualToString:@"copy-path"]) {
        [self copyValueToPasteboard:[self copyValueForMode:@"path" paths:params[@"paths"] directory:directory] label:@"paths"];
    } else if ([command isEqualToString:@"copy-name"]) {
        [self copyValueToPasteboard:[self copyValueForMode:@"name" paths:params[@"paths"] directory:directory] label:@"names"];
    } else if ([command isEqualToString:@"copy-parent"]) {
        [self copyValueToPasteboard:[self copyValueForMode:@"parent" paths:params[@"paths"] directory:directory] label:@"parents"];
    } else if ([command isEqualToString:@"copy-file-url"]) {
        [self copyValueToPasteboard:[self copyValueForMode:@"file-url" paths:params[@"paths"] directory:directory] label:@"file URLs"];
    } else if ([command isEqualToString:@"copy-markdown-link"]) {
        [self copyValueToPasteboard:[self copyValueForMode:@"markdown-link" paths:params[@"paths"] directory:directory] label:@"markdown links"];
    } else if ([command hasPrefix:@"copy-to-"]) {
        [self transferPaths:params[@"paths"] directory:directory destinationKey:[command substringFromIndex:@"copy-to-".length] move:NO];
    } else if ([command hasPrefix:@"move-to-"]) {
        [self transferPaths:params[@"paths"] directory:directory destinationKey:[command substringFromIndex:@"move-to-".length] move:YES];
    } else if ([command isEqualToString:@"batch-rename"]) {
        [self batchRenamePaths:params[@"paths"] directory:directory];
    } else if ([command isEqualToString:@"image-copy-size"]) {
        [self copyImageSizesForPaths:params[@"paths"] directory:directory];
    } else if ([command isEqualToString:@"image-compress"]) {
        [self compressImagesForPaths:params[@"paths"] directory:directory];
    } else if ([command isEqualToString:@"image-convert-png"]) {
        [self convertImagesForPaths:params[@"paths"] directory:directory format:@"png"];
    } else if ([command isEqualToString:@"image-convert-jpeg"]) {
        [self convertImagesForPaths:params[@"paths"] directory:directory format:@"jpg"];
    } else if ([command isEqualToString:@"image-convert-webp"]) {
        [self convertImagesForPaths:params[@"paths"] directory:directory format:@"webp"];
    } else if ([command isEqualToString:@"text-stats"]) {
        [self showTextStatsForPaths:params[@"paths"] directory:directory];
    } else if ([command isEqualToString:@"text-to-utf8"]) {
        [self convertTextFilesToUTF8ForPaths:params[@"paths"] directory:directory];
    } else if ([command isEqualToString:@"text-preview"]) {
        [self previewTextForPaths:params[@"paths"] directory:directory];
    } else if ([command isEqualToString:@"terminal"]) {
        [self openTerminalAtDirectory:directory];
    } else {
        [self log:[NSString stringWithFormat:@"unknown command %@", command ?: @""]];
    }
}

- (NSString *)templateForExtension:(NSString *)extension {
    NSString *templateKey = [NSString stringWithFormat:@"template_%@", extension ?: @""];
    NSString *storedTemplate = self.settings[templateKey];
    if ([storedTemplate isKindOfClass:NSString.class]) {
        return storedTemplate;
    }
    if ([extension isEqualToString:@"md"]) {
        return @"# Untitled\n";
    }
    if ([extension isEqualToString:@"json"]) {
        return @"{\n  \n}\n";
    }
    if ([extension isEqualToString:@"html"]) {
        return @"<!doctype html>\n<html lang=\"zh-CN\">\n<head>\n  <meta charset=\"utf-8\">\n  <title>Untitled</title>\n</head>\n<body>\n\n</body>\n</html>\n";
    }
    if ([extension isEqualToString:@"yaml"] || [extension isEqualToString:@"yml"]) {
        return @"---\n";
    }
    if ([extension isEqualToString:@"xml"]) {
        return @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<root>\n\n</root>\n";
    }
    if ([extension isEqualToString:@"sh"]) {
        return @"#!/usr/bin/env bash\nset -euo pipefail\n\n";
    }
    if ([extension isEqualToString:@"py"]) {
        return @"#!/usr/bin/env python3\n\n";
    }
    if ([extension isEqualToString:@"js"]) {
        return @"";
    }
    if ([extension isEqualToString:@"ts"]) {
        return @"";
    }
    if ([extension isEqualToString:@"css"]) {
        return @":root {\n  color-scheme: light dark;\n}\n";
    }
    return @"";
}

- (void)createFileInDirectory:(NSURL *)directory baseName:(NSString *)baseName extension:(NSString *)extension contents:(NSString *)contents {
    NSURL *fileURL = [self uniqueFileURLInDirectory:directory baseName:baseName extension:extension];
    if ([self isOfficeExtension:extension]) {
        [self createOfficeFileAtURL:fileURL extension:extension];
        return;
    }

    NSError *error = nil;
    BOOL ok = QRWriteNewData([contents dataUsingEncoding:NSUTF8StringEncoding], fileURL, &error);
    if (ok) {
        [self log:[NSString stringWithFormat:@"created %@", fileURL.path]];
        [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[fileURL]];
    } else {
        [self log:[NSString stringWithFormat:@"create failed %@", error.localizedDescription ?: @"unknown"]];
        [self showError:[NSString stringWithFormat:@"创建文件失败：%@", error.localizedDescription ?: @"未知错误"]];
        NSLog(@"Puncta create file failed: %@", error);
    }
}

- (BOOL)isOfficeExtension:(NSString *)extension {
    return [extension isEqualToString:@"docx"] || [extension isEqualToString:@"xlsx"] || [extension isEqualToString:@"pptx"];
}

- (void)createOfficeFileAtURL:(NSURL *)fileURL extension:(NSString *)extension {
    NSString *tempRoot = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"PunctaOffice-%@-%u", NSUUID.UUID.UUIDString, arc4random_uniform(1000000)]];
    NSURL *tempURL = [NSURL fileURLWithPath:tempRoot];
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSError *error = nil;
    BOOL prepared = [fileManager createDirectoryAtURL:tempURL withIntermediateDirectories:YES attributes:nil error:&error];
    if (prepared) {
        prepared = [self writeOfficePackageAtURL:tempURL extension:extension error:&error];
    }
    NSURL *zipURL = [NSURL fileURLWithPath:[tempRoot stringByAppendingString:@".zip"]];
    if (prepared) prepared = [self zipDirectoryAtURL:tempURL toURL:zipURL error:&error];
    if (prepared) prepared = [fileManager moveItemAtURL:zipURL toURL:fileURL error:&error];
    [fileManager removeItemAtURL:zipURL error:NULL];
    [fileManager removeItemAtURL:tempURL error:nil];

    if (prepared) {
        [self log:[NSString stringWithFormat:@"created %@", fileURL.path]];
        [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[fileURL]];
    } else {
        [self log:[NSString stringWithFormat:@"office create failed %@", error.localizedDescription ?: @"unknown"]];
        [self showError:[NSString stringWithFormat:@"创建 Office 文件失败：%@", error.localizedDescription ?: @"未知错误"]];
    }
}

- (BOOL)writeOfficePackageAtURL:(NSURL *)rootURL extension:(NSString *)extension error:(NSError **)error {
    if ([extension isEqualToString:@"docx"]) {
        return [self writeOfficeFile:@"[Content_Types].xml" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/></Types>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"_rels/.rels" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/></Relationships>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"word/document.xml" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:body><w:p/><w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/><w:pgMar w:top=\"1440\" w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\"/></w:sectPr></w:body></w:document>\n" rootURL:rootURL error:error];
    }
    if ([extension isEqualToString:@"xlsx"]) {
        return [self writeOfficeFile:@"[Content_Types].xml" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/></Types>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"_rels/.rels" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"xl/workbook.xml" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets><sheet name=\"Sheet1\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"xl/_rels/workbook.xml.rels" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"xl/worksheets/sheet1.xml" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData/></worksheet>\n" rootURL:rootURL error:error];
    }
    if ([extension isEqualToString:@"pptx"]) {
        return [self writeOfficeFile:@"[Content_Types].xml" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/ppt/presentation.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml\"/><Override PartName=\"/ppt/slides/slide1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.presentationml.slide+xml\"/></Types>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"_rels/.rels" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"ppt/presentation.xml\"/></Relationships>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"ppt/presentation.xml" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<p:presentation xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><p:sldIdLst><p:sldId id=\"256\" r:id=\"rId1\"/></p:sldIdLst><p:sldSz cx=\"9144000\" cy=\"5143500\" type=\"screen16x9\"/></p:presentation>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"ppt/_rels/presentation.xml.rels" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide\" Target=\"slides/slide1.xml\"/></Relationships>\n" rootURL:rootURL error:error] &&
               [self writeOfficeFile:@"ppt/slides/slide1.xml" contents:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<p:sld xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\" xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/><a:chOff x=\"0\" y=\"0\"/><a:chExt cx=\"0\" cy=\"0\"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld></p:sld>\n" rootURL:rootURL error:error];
    }
    return NO;
}

- (BOOL)writeOfficeFile:(NSString *)relativePath contents:(NSString *)contents rootURL:(NSURL *)rootURL error:(NSError **)error {
    NSURL *fileURL = [rootURL URLByAppendingPathComponent:relativePath];
    BOOL ok = [[NSFileManager defaultManager] createDirectoryAtURL:fileURL.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:error];
    if (!ok) {
        return NO;
    }
    return [contents writeToURL:fileURL atomically:YES encoding:NSUTF8StringEncoding error:error];
}

- (BOOL)zipDirectoryAtURL:(NSURL *)directoryURL toURL:(NSURL *)fileURL error:(NSError **)error {
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/usr/bin/zip";
    task.currentDirectoryURL = directoryURL;
    task.arguments = @[@"-qr", fileURL.path, @"."];
    @try {
        [task launch];
        [task waitUntilExit];
    } @catch (NSException *exception) {
        if (error) {
            *error = [NSError errorWithDomain:@"Puncta" code:20 userInfo:@{NSLocalizedDescriptionKey: exception.reason ?: @"zip 执行失败"}];
        }
        return NO;
    }
    if (task.terminationStatus != 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"Puncta" code:21 userInfo:@{NSLocalizedDescriptionKey: @"zip 打包失败"}];
        }
        return NO;
    }
    return YES;
}

- (NSPasteboard *)pasteboard { return NSPasteboard.generalPasteboard; }

- (void)copyValueToPasteboard:(NSString *)value label:(NSString *)label {
    NSPasteboard *pasteboard = [self pasteboard];
    [pasteboard clearContents];
    [pasteboard setString:value ?: @"" forType:NSPasteboardTypeString];
    [self log:[NSString stringWithFormat:@"copied %@ %@", label, value ?: @""]];
}

- (NSString *)copyValueForMode:(NSString *)mode paths:(NSString *)paths directory:(NSURL *)directory {
    NSArray<NSString *> *items = [self pathListFromString:paths fallback:directory.path];
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSString *path in items) {
        if ([mode isEqualToString:@"path"]) {
            [values addObject:path];
        } else if ([mode isEqualToString:@"name"]) {
            [values addObject:path.lastPathComponent ?: @""];
        } else if ([mode isEqualToString:@"parent"]) {
            [values addObject:path.stringByDeletingLastPathComponent ?: @""];
        } else if ([mode isEqualToString:@"file-url"]) {
            [values addObject:[NSURL fileURLWithPath:path].absoluteString ?: @""];
        } else if ([mode isEqualToString:@"markdown-link"]) {
            NSString *name = path.lastPathComponent.length > 0 ? path.lastPathComponent : path;
            NSString *url = [NSURL fileURLWithPath:path].absoluteString ?: path;
            [values addObject:[NSString stringWithFormat:@"[%@](%@)", name, url]];
        }
    }
    return [values componentsJoinedByString:@"\n"];
}

- (NSArray<NSString *> *)pathListFromString:(NSString *)paths fallback:(NSString *)fallback {
    NSArray *items = QRPathsFromString(paths);
    return items.count ? items : (paths.length ? @[] : (fallback.length ? @[fallback] : @[]));
}

- (void)transferPaths:(NSString *)paths directory:(NSURL *)directory destinationKey:(NSString *)destinationKey move:(BOOL)move {
    NSURL *destination = [destinationKey isEqualToString:@"choose"] ? [self chooseDestinationDirectoryForMove:move] : [self destinationDirectoryForKey:destinationKey];
    if (!destination) return;
    NSArray *items = [self pathListFromString:paths fallback:nil];
    [self runBatch:move ? @"移动文件" : @"复制文件" items:items operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *from = [NSURL fileURLWithPath:path].URLByResolvingSymlinksInPath.path;
        NSString *to = destination.URLByResolvingSymlinksInPath.path;
        if ([to isEqualToString:from] || [to hasPrefix:[from stringByAppendingString:@"/"]]) { *error = QRError(@"不能复制或移动到自身内部"); return nil; }
        if (move && [path.stringByDeletingLastPathComponent isEqualToString:destination.path]) return @{@"message": @"已在目标文件夹，未移动"};
        if (![fm createDirectoryAtURL:destination withIntermediateDirectories:YES attributes:nil error:error]) return nil;
        NSURL *target = QRUniqueURL(destination, path.lastPathComponent);
        if (move) {
            NSDictionary *undo = QRMoveFile(path, target.path, error);
            return undo ? @{@"output": target.path, @"undo": undo} : nil;
        }
        return [fm copyItemAtPath:path toPath:target.path error:error] ? @{@"output": target.path} : nil;
    } completion:nil];
}

- (NSURL *)chooseDestinationDirectoryForMove:(BOOL)move {
    [NSApp activateIgnoringOtherApps:YES];

    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = move ? @"选择移动到的文件夹" : @"选择复制到的文件夹";
    panel.prompt = move ? @"移动到这里" : @"复制到这里";
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.canCreateDirectories = YES;

    NSModalResponse response = [panel runModal];
    if (response != NSModalResponseOK) {
        return nil;
    }
    return panel.URL;
}

- (NSURL *)destinationDirectoryForKey:(NSString *)key {
    if ([key.lowercaseString hasPrefix:@"favorite"]) {
        NSString *slot = [key.lowercaseString substringFromIndex:@"favorite".length];
        NSString *path = self.settings[[NSString stringWithFormat:@"favoriteDir%@Path", slot]];
        if ([path isKindOfClass:NSString.class] && path.length > 0) {
            return [NSURL fileURLWithPath:path];
        }
        return nil;
    }

    NSDictionary<NSString *, NSNumber *> *mapping = @{
        @"desktop": @(NSDesktopDirectory),
        @"documents": @(NSDocumentDirectory),
        @"downloads": @(NSDownloadsDirectory),
        @"pictures": @(NSPicturesDirectory),
        @"movies": @(NSMoviesDirectory),
        @"music": @(NSMusicDirectory)
    };
    NSNumber *directoryValue = mapping[key.lowercaseString];
    if (!directoryValue) {
        return nil;
    }

    NSArray<NSURL *> *urls = [[NSFileManager defaultManager] URLsForDirectory:directoryValue.unsignedIntegerValue inDomains:NSUserDomainMask];
    return urls.firstObject;
}

- (NSURL *)uniqueDestinationURLForSourceURL:(NSURL *)sourceURL inDirectory:(NSURL *)directory {
    return QRUniqueURL(directory, sourceURL.lastPathComponent);
}

- (void)batchRenamePaths:(NSString *)paths directory:(NSURL *)directory {
    NSArray *items = [self pathListFromString:paths fallback:nil];
    if (!items.count) { [self showError:@"请先选中需要重命名的文件。"]; return; }
    NSAlert *alert = [[NSAlert alloc] init]; alert.messageText = @"批量重命名";
    alert.informativeText = @"保留文件扩展名。先预览，再执行；名称冲突时不会覆盖文件。";
    [alert addButtonWithTitle:@"预览"]; [alert addButtonWithTitle:@"取消"];
    NSView *form = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 500, 170)];
    NSPopUpButton *mode = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 132, 490, 30)];
    [mode addItemsWithTitles:@[@"前缀＋序号", @"添加前缀", @"添加后缀", @"查找替换", @"添加今天日期"]];
    [mode setAccessibilityLabel:@"重命名方式"]; [form addSubview:mode];
    NSTextField *text = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 90, 490, 28)];
    text.placeholderString = @"前缀、后缀或查找内容"; [text setAccessibilityLabel:@"前缀、后缀或查找内容"]; [form addSubview:text];
    NSTextField *replacement = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 48, 490, 28)];
    replacement.placeholderString = @"替换为（仅查找替换使用，可留空）"; [replacement setAccessibilityLabel:@"替换为"]; [form addSubview:replacement];
    NSTextField *start = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 6, 490, 28)];
    start.stringValue = @"1"; start.placeholderString = @"起始序号"; [start setAccessibilityLabel:@"起始序号"]; [form addSubview:start];
    alert.accessoryView = form; [NSApp activateIgnoringOtherApps:YES];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;
    NSInteger number = 0; NSScanner *scan = [NSScanner scannerWithString:start.stringValue];
    if (![scan scanInteger:&number] || !scan.isAtEnd || number < 1 || number > 100000000) { [self showError:@"起始序号须为 1–100000000 的整数。"]; return; }
    NSDictionary *options = @{@"mode": @[@"number", @"prefix", @"suffix", @"replace", @"date"][mode.indexOfSelectedItem], @"text": text.stringValue, @"replacement": replacement.stringValue, @"start": @(number)};
    NSError *error = nil;
    NSArray *plan = QRRenamePlan(items, options, &error);
    if (!plan) { [self showError:error.localizedDescription]; return; }
    NSMutableString *preview = [NSMutableString string];
    NSMutableDictionary *lookup = [NSMutableDictionary dictionary];
    NSMutableArray *changed = [NSMutableArray array];
    for (NSDictionary *entry in plan) {
        [preview appendFormat:@"%@ → %@%@\n", [entry[@"source"] lastPathComponent], [entry[@"target"] lastPathComponent], [entry[@"unchanged"] boolValue] ? @"（不变）" : @""];
        lookup[entry[@"source"]] = entry;
        if (![entry[@"unchanged"] boolValue]) [changed addObject:entry[@"source"]];
    }
    if (!changed.count) { [self showInfo:@"所有名称均未变化" details:@"请调整重命名规则。"]; return; }
    NSAlert *confirm = [[NSAlert alloc] init]; confirm.messageText = [NSString stringWithFormat:@"确认重命名 %lu 项", (unsigned long)changed.count];
    [confirm addButtonWithTitle:@"执行重命名"]; [confirm addButtonWithTitle:@"取消"];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 600, 300)]; scroll.hasVerticalScroller = YES;
    NSTextView *view = [[NSTextView alloc] initWithFrame:scroll.contentView.bounds]; view.editable = NO; view.string = preview;
    view.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular]; scroll.documentView = view; confirm.accessoryView = scroll;
    if ([confirm runModal] != NSAlertFirstButtonReturn) return;
    [self runBatch:@"批量重命名" items:changed operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **failure) {
        NSString *target = lookup[path][@"target"];
        NSDictionary *undo = QRMoveFile(path, target, failure);
        return undo ? @{@"output": target, @"undo": undo} : nil;
    } completion:nil];
}

- (void)copyImageSizesForPaths:(NSString *)paths directory:(NSURL *)directory {
    [self runBatch:@"读取图片尺寸" items:[self pathListFromString:paths fallback:nil] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSDictionary *info = [self imageInfoAtPath:path];
        if (!info) { *error = QRError(@"无法读取图片尺寸"); return nil; }
        NSString *text = [NSString stringWithFormat:@"%@: %@ × %@ px", path.lastPathComponent, info[@"width"], info[@"height"]];
        return @{@"text": text, @"message": text};
    } completion:^(NSArray *results) { [self copyBatchText:results title:@"图片尺寸（已复制）"]; }];
}

- (NSDictionary *)imageInfoAtPath:(NSString *)path {
    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) {
        return nil;
    }
    NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    CFRelease(source);
    NSNumber *width = properties[(NSString *)kCGImagePropertyPixelWidth];
    NSNumber *height = properties[(NSString *)kCGImagePropertyPixelHeight];
    if (!width || !height) {
        return nil;
    }
    return @{@"width": width, @"height": height};
}

- (void)compressImagesForPaths:(NSString *)paths directory:(NSURL *)directory {
    [self convertImagesForPaths:paths directory:directory format:@"jpg-compressed"];
}

- (void)convertImagesForPaths:(NSString *)paths directory:(NSURL *)directory format:(NSString *)format {
    NSDictionary *options = @{@"format": [format isEqualToString:@"jpg-compressed"] ? @"jpg" : format,
                               @"quality": [format isEqualToString:@"jpg-compressed"] ? @0.72 : @0.9};
    [self runImageBatch:[self pathListFromString:paths fallback:nil] options:options title:@"处理图片"];
}

- (void)showTextStatsForPaths:(NSString *)paths directory:(NSURL *)directory {
    [self runBatch:@"统计文本" items:[self pathListFromString:paths fallback:nil] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSString *text = [self textContentsAtPath:path usedEncoding:NULL];
        if (!text) { *error = QRError(@"无法读取文本或识别编码"); return nil; }
        NSString *normalized = [[text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
        __block NSUInteger characters = 0;
        [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByComposedCharacterSequences usingBlock:^(NSString *substring, NSRange range, NSRange enclosing, BOOL *stop) {
            if ([substring stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) characters++;
            if (progress.cancelled) *stop = YES;
        }];
        if (progress.cancelled) { *error = QRError(@"已取消"); return nil; }
        NSUInteger words = 0;
        for (NSString *word in [text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) if (word.length) words++;
        NSUInteger lines = normalized.length ? [normalized componentsSeparatedByString:@"\n"].count : 0;
        NSString *result = [NSString stringWithFormat:@"%@: 字符 %lu，空白分隔词 %lu，行 %lu", path.lastPathComponent, (unsigned long)characters, (unsigned long)words, (unsigned long)lines];
        return @{@"text": result, @"message": result};
    } completion:^(NSArray *results) { [self copyBatchText:results title:@"文本统计（已复制）"]; }];
}

- (void)convertTextFilesToUTF8ForPaths:(NSString *)paths directory:(NSURL *)directory {
    [self runBatch:@"转 UTF-8" items:[self pathListFromString:paths fallback:nil] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSString *text = [self textContentsAtPath:path usedEncoding:NULL];
        if (!text) { *error = QRError(@"无法读取文本或识别编码"); return nil; }
        NSURL *target = [self utf8TargetURLForSourceURL:[NSURL fileURLWithPath:path]];
        return QRWriteNewData([text dataUsingEncoding:NSUTF8StringEncoding], target, error) ? @{@"output": target.path} : nil;
    } completion:nil];
}

- (NSURL *)utf8TargetURLForSourceURL:(NSURL *)sourceURL {
    NSString *extension = sourceURL.pathExtension;
    NSString *baseName = sourceURL.lastPathComponent.stringByDeletingPathExtension;
    NSString *filename = extension.length > 0
        ? [NSString stringWithFormat:@"%@-utf8.%@", baseName.length > 0 ? baseName : @"Untitled", extension]
        : [NSString stringWithFormat:@"%@-utf8", baseName.length > 0 ? baseName : @"Untitled"];
    NSURL *targetURL = [sourceURL.URLByDeletingLastPathComponent URLByAppendingPathComponent:filename];
    return [self uniqueDestinationURLForSourceURL:targetURL inDirectory:sourceURL.URLByDeletingLastPathComponent];
}

- (void)previewTextForPaths:(NSString *)paths directory:(NSURL *)directory {
    NSArray *items = [self pathListFromString:paths fallback:nil];
    if (!items.count) { [self showError:@"请选择文本文件。"]; return; }
    [self runBatch:@"读取文本预览" items:@[items.firstObject] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSString *text = [self textContentsAtPath:path usedEncoding:NULL];
        if (!text) { *error = QRError(@"无法读取文本或识别编码"); return nil; }
        return @{@"text": text, @"message": @"文本已读取"};
    } completion:^(NSArray *results) {
        NSString *text = [results.firstObject objectForKey:@"text"];
        if (text) [self showTextPreview:text title:[items.firstObject lastPathComponent]];
    }];
}

- (void)showTemplateSettings:(id)sender {
    self.settingsPage = @"templates";
    [self rebuildSettingsWindow];
}

- (void)templateExtensionChanged:(id)sender {
    NSString *extension = self.templatePopup.titleOfSelectedItem ?: @"txt";
    NSString *key = [NSString stringWithFormat:@"template_%@", extension];
    self.templateTextView.string = self.settings[key] ?: @"";
}

- (void)saveTemplatePage:(id)sender {
    NSString *extension = self.templatePopup.titleOfSelectedItem ?: @"txt";
    NSString *key = [NSString stringWithFormat:@"template_%@", extension];
    self.settings[key] = self.templateTextView.string ?: @"";
    [self saveSettings];
}

- (void)resetSelectedTemplate:(id)sender {
    NSString *extension = self.templatePopup.titleOfSelectedItem ?: @"txt";
    NSString *key = [NSString stringWithFormat:@"template_%@", extension];
    self.settings[key] = [self defaultSettings][key] ?: @"";
    [self saveSettings];
    [self templateExtensionChanged:self.templatePopup];
}

- (void)showFavoriteDirectorySettings:(id)sender {
    self.settingsPage = @"favorites";
    [self rebuildSettingsWindow];
}

- (void)chooseFavoriteDirectoryButton:(NSButton *)sender {
    [self chooseFavoriteDirectoryForSlot:sender.tag];
}

- (void)clearFavoriteDirectories:(id)sender {
    for (NSInteger i = 1; i <= 3; i++) {
        self.settings[[NSString stringWithFormat:@"favoriteDir%ldName", (long)i]] = @"";
        self.settings[[NSString stringWithFormat:@"favoriteDir%ldPath", (long)i]] = @"";
    }
    [self saveSettings];
    self.settingsPage = @"favorites";
    [self rebuildSettingsWindow];
}

- (void)chooseFavoriteDirectoryForSlot:(NSInteger)slot {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = [NSString stringWithFormat:@"设置常用目录 %ld", (long)slot];
    panel.prompt = @"使用这个目录";
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.canCreateDirectories = YES;
    [NSApp activateIgnoringOtherApps:YES];
    if ([panel runModal] != NSModalResponseOK || !panel.URL.path) {
        return;
    }
    NSString *name = panel.URL.lastPathComponent.length > 0 ? panel.URL.lastPathComponent : panel.URL.path;
    self.settings[[NSString stringWithFormat:@"favoriteDir%ldName", (long)slot]] = name;
    self.settings[[NSString stringWithFormat:@"favoriteDir%ldPath", (long)slot]] = panel.URL.path;
    [self saveSettings];
    self.settingsPage = @"favorites";
    [self rebuildSettingsWindow];
}

- (void)showTerminalSettings:(id)sender {
    self.settingsPage = @"terminal";
    [self rebuildSettingsWindow];
}

- (void)saveTerminalPage:(id)sender {
    self.settings[@"terminalPreference"] = self.terminalPopup.selectedItem.representedObject ?: @"terminal";
    [self saveSettings];
}

- (void)toggleLoginItem:(id)sender {
    if ([self isLoginItemEnabled]) {
        [[NSFileManager defaultManager] removeItemAtURL:[self loginAgentURL] error:nil];
    } else {
        [self enableLoginItem];
    }
    self.settingsPage = @"login";
    [self rebuildSettingsWindow];
}

- (NSURL *)loginAgentURL {
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/LaunchAgents/com.puncta.macos.plist"];
    return [NSURL fileURLWithPath:path];
}

- (BOOL)isLoginItemEnabled {
    return [[NSFileManager defaultManager] fileExistsAtPath:[self loginAgentURL].path];
}

- (void)enableLoginItem {
    NSURL *url = [self loginAgentURL];
    [[NSFileManager defaultManager] createDirectoryAtURL:url.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *appPath = [NSBundle mainBundle].bundlePath;
    NSString *plist = [NSString stringWithFormat:
        @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
         "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
         "<plist version=\"1.0\">\n"
         "<dict>\n"
         "  <key>Label</key>\n"
         "  <string>com.puncta.macos</string>\n"
         "  <key>ProgramArguments</key>\n"
         "  <array>\n"
         "    <string>/usr/bin/open</string>\n"
         "    <string>%@</string>\n"
         "  </array>\n"
         "  <key>RunAtLoad</key>\n"
         "  <true/>\n"
         "</dict>\n"
         "</plist>\n", [self xmlEscapedString:appPath]];
    NSError *error = nil;
    BOOL ok = [plist writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:&error];
    if (!ok) {
        [self showError:[NSString stringWithFormat:@"开启开机启动失败：%@", error.localizedDescription ?: @"未知错误"]];
    }
}

- (NSString *)xmlEscapedString:(NSString *)value {
    NSMutableString *result = [value mutableCopy];
    [result replaceOccurrencesOfString:@"&" withString:@"&amp;" options:0 range:NSMakeRange(0, result.length)];
    [result replaceOccurrencesOfString:@"<" withString:@"&lt;" options:0 range:NSMakeRange(0, result.length)];
    [result replaceOccurrencesOfString:@">" withString:@"&gt;" options:0 range:NSMakeRange(0, result.length)];
    [result replaceOccurrencesOfString:@"\"" withString:@"&quot;" options:0 range:NSMakeRange(0, result.length)];
    return result;
}

- (NSString *)textContentsAtPath:(NSString *)path usedEncoding:(NSStringEncoding *)usedEncoding {
    NSError *error = nil;
    NSStringEncoding encoding = 0;
    NSString *text = [NSString stringWithContentsOfFile:path usedEncoding:&encoding error:&error];
    if (!text) {
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (data) {
            text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        }
    }
    if (usedEncoding) {
        *usedEncoding = encoding;
    }
    return text;
}

- (void)showTextPreview:(NSString *)text title:(NSString *)title {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 780, 560)
                                                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable)
                                                    backing:NSBackingStoreBuffered
                                                      defer:NO];
    window.title = title;
    window.releasedWhenClosed = NO;
    [window center];

    NSScrollView *scrollView = [[NSScrollView alloc] initWithFrame:window.contentView.bounds];
    scrollView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scrollView.hasVerticalScroller = YES;
    scrollView.hasHorizontalScroller = YES;

    NSTextView *textView = [[NSTextView alloc] initWithFrame:scrollView.contentView.bounds];
    textView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    textView.editable = NO;
    textView.font = [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];
    textView.string = text ?: @"";
    scrollView.documentView = textView;
    window.contentView = scrollView;

    self.textPreviewWindow = window;
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];
}

- (NSURL *)uniqueFileURLInDirectory:(NSURL *)directory baseName:(NSString *)baseName extension:(NSString *)extension {
    return QRUniqueURL(directory, [baseName stringByAppendingPathExtension:extension]);
}

- (void)openTerminalAtDirectory:(NSURL *)directory {
    NSDictionary *selected = QRTerminals().firstObject;
    for (NSDictionary *terminal in QRTerminals()) {
        if ([terminal[@"key"] isEqual:self.settings[@"terminalPreference"]]) selected = terminal;
    }
    NSURL *terminalURL = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:selected[@"bundle"]];
    if (!terminalURL) {
        [self showError:[NSString stringWithFormat:@"找不到 %@.app", selected[@"name"]]];
        return;
    }

    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
    configuration.activates = YES;
    [[NSWorkspace sharedWorkspace] openURLs:@[directory]
                       withApplicationAtURL:terminalURL
                               configuration:configuration
                           completionHandler:^(NSRunningApplication * _Nullable app, NSError * _Nullable error) {
        if (error) {
            [self log:[NSString stringWithFormat:@"open terminal failed %@", error.localizedDescription ?: @"unknown"]];
            [self showError:[NSString stringWithFormat:@"打开终端失败：%@", error.localizedDescription ?: @"未知错误"]];
            NSLog(@"Puncta open terminal failed: %@", error);
        }
    }];
}

- (void)log:(NSString *)message {
    NSLog(@"Puncta App: %@", message);
    NSString *line = [NSString stringWithFormat:@"%@ App: %@\n", [NSDate date], message];
    NSURL *url = [NSURL fileURLWithPath:@"/tmp/Puncta.log"];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingToURL:url error:nil];
    if (handle) {
        [handle seekToEndOfFile];
        [handle writeData:data];
        [handle closeFile];
    } else {
        [data writeToURL:url atomically:YES];
    }
}

- (void)showInfo:(NSString *)message details:(NSString *)details {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = message;
        alert.informativeText = details ?: @"";
        [alert addButtonWithTitle:@"OK"];
        [alert runModal];
    });
}

- (void)showError:(NSString *)message {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = QRProductName;
        alert.informativeText = message;
        [alert addButtonWithTitle:@"OK"];
        [alert runModal];
    });
}

- (void)pinFeatureChanged:(NSButton *)sender {
    NSMutableArray *pins = [self.settings[@"pinnedFeatures"] mutableCopy];
    [pins removeObject:sender.identifier];
    if (sender.state == NSControlStateValueOn) [pins addObject:sender.identifier];
    self.settings[@"pinnedFeatures"] = pins;
    [self saveSettings];
}

- (void)moveFeature:(NSButton *)sender {
    NSInteger index = [[[self featureRows] valueForKey:@"key"] indexOfObject:sender.identifier];
    if (index != NSNotFound) [self moveFeatureKey:sender.identifier toIndex:index + sender.tag];
}

- (void)moveFeatureKey:(NSString *)key toIndex:(NSInteger)destination {
    NSMutableArray *order = [[[self featureRows] valueForKey:@"key"] mutableCopy];
    NSInteger source = [order indexOfObject:key];
    if (source == NSNotFound || destination < 0 || destination >= order.count || source == destination) return;
    NSPoint origin = self.menuScrollView.contentView.bounds.origin;
    [order removeObjectAtIndex:source];
    [order insertObject:key atIndex:destination];
    self.settings[@"menuOrder"] = order;
    [self saveSettings];
    [self rebuildSettingsWindow];
    [self.menuScrollView.documentView scrollPoint:origin];
}

- (NSTextField *)inputWithValue:(NSString *)value label:(NSString *)label placeholder:(NSString *)placeholder width:(CGFloat)width rowY:(CGFloat)rowY inView:(NSView *)container {
    NSTextField *caption = [self labelWithText:label size:13 weight:NSFontWeightRegular color:NSColor.labelColor];
    caption.frame = NSMakeRect(16, rowY + 17, 162, 18);
    [container addSubview:caption];
    NSTextField *input = [[NSTextField alloc] initWithFrame:NSMakeRect(188, rowY + 14, width, 24)];
    input.stringValue = value ?: @"";
    input.placeholderString = placeholder ?: @"";
    [input setAccessibilityLabel:label];
    [container addSubview:input];
    return input;
}

- (void)addPresetPageToView:(NSView *)root {
    [self addPageTitle:@"图片批处理" hint:@"保存预设后，在访达中右键所选图片，选择「图片工具 → 图片批处理」。处理结果另存，原图保留。" toView:root];

    NSArray *presets = [self.settings[@"imagePresets"] isKindOfClass:NSArray.class] ? self.settings[@"imagePresets"] : @[];
    self.presetPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(232, 471, 418, 26)];
    for (NSDictionary *preset in presets) [self.presetPopup addItemWithTitle:preset[@"name"]];
    self.presetPopup.target = self;
    self.presetPopup.action = @selector(presetSelectionChanged:);
    [self.presetPopup setAccessibilityLabel:@"已保存的图片批处理预设"];
    [root addSubview:self.presetPopup];

    NSButton *add = [NSButton buttonWithTitle:@"新建" target:self action:@selector(newPreset:)];
    add.frame = NSMakeRect(660, 470, 82, 28);
    [root addSubview:add];

    NSButton *remove = [NSButton buttonWithTitle:@"删除" target:self action:@selector(deletePreset:)];
    remove.frame = NSMakeRect(750, 470, 82, 28);
    remove.enabled = presets.count > 0;
    [root addSubview:remove];

    NSBox *card = [self settingsCardWithFrame:NSMakeRect(232, 90, 600, 366)];
    [root addSubview:card];
    NSView *content = card.contentView;

    for (NSInteger i = 1; i < 7; i++) {
        [self addCardSeparatorAtY:(i * 52) inset:16 toCard:card];
    }

    self.presetName = [self inputWithValue:@"" label:@"预设名称" placeholder:@"例如：准备上传" width:394 rowY:312 inView:content];
    self.presetMaxSide = [self inputWithValue:@"1920" label:@"最长边（px）" placeholder:@"0 表示不缩放" width:144 rowY:260 inView:content];
    NSTextField *sideUnit = [self labelWithText:@"px（0 表示不缩放）" size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    sideUnit.frame = NSMakeRect(342, 260 + 17, 240, 18);
    [content addSubview:sideUnit];

    self.presetTargetMB = [self inputWithValue:@"1" label:@"目标体积（MB）" placeholder:@"仅 JPEG，0 表示不限" width:144 rowY:208 inView:content];
    NSTextField *mbUnit = [self labelWithText:@"MB（仅 JPEG，0 表示不限）" size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    mbUnit.frame = NSMakeRect(342, 208 + 17, 240, 18);
    [content addSubview:mbUnit];

    NSTextField *format = [self labelWithText:@"输出格式" size:13 weight:NSFontWeightRegular color:NSColor.labelColor];
    format.frame = NSMakeRect(16, 156 + 17, 162, 18);
    [content addSubview:format];
    self.presetFormat = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(188, 156 + 13, 144, 26)];
    [self.presetFormat addItemsWithTitles:@[@"JPEG", @"PNG"]];
    [self.presetFormat setAccessibilityLabel:@"输出格式"];
    [content addSubview:self.presetFormat];

    NSTextField *metadataLabel = [self labelWithText:@"元数据" size:13 weight:NSFontWeightRegular color:NSColor.labelColor];
    metadataLabel.frame = NSMakeRect(16, 104 + 17, 162, 18);
    [content addSubview:metadataLabel];
    self.presetStripMetadata = [NSButton checkboxWithTitle:@"去除定位、相机等元数据" target:nil action:nil];
    self.presetStripMetadata.frame = NSMakeRect(188, 104 + 15, 380, 22);
    [content addSubview:self.presetStripMetadata];

    self.presetWatermark = [self inputWithValue:@"" label:@"水印文字" placeholder:@"可留空" width:394 rowY:52 inView:content];
    self.presetDirectory = [self inputWithValue:@"" label:@"输出文件夹" placeholder:@"原文件旁的「已处理」" width:242 rowY:0 inView:content];
    self.presetDirectory.editable = NO;
    self.presetDirectory.selectable = YES;

    NSButton *choose = [NSButton buttonWithTitle:@"选择…" target:self action:@selector(choosePresetDirectory:)];
    choose.frame = NSMakeRect(438, 13, 70, 26);
    [content addSubview:choose];

    NSButton *clear = [NSButton buttonWithTitle:@"重置" target:self action:@selector(clearPresetDirectory:)];
    clear.frame = NSMakeRect(514, 13, 68, 26);
    [content addSubview:clear];

    NSButton *save = [NSButton buttonWithTitle:@"保存预设" target:self action:@selector(savePreset:)];
    save.frame = NSMakeRect(232, 42, 98, 28);
    [root addSubview:save];

    NSTextField *hint = [self labelWithText:@"目标体积仅适用于 JPEG，必要时自动降低尺寸和画质。" size:12 weight:NSFontWeightRegular color:NSColor.secondaryLabelColor];
    hint.frame = NSMakeRect(344, 48, 488, 16);
    [root addSubview:hint];

    [self presetSelectionChanged:nil];
}

- (void)populatePreset:(NSDictionary *)preset {
    self.presetName.stringValue = preset[@"name"] ?: @"新预设";
    self.presetMaxSide.stringValue = [preset[@"maxSide"] stringValue] ?: @"1920";
    self.presetTargetMB.stringValue = [NSString stringWithFormat:@"%g", [preset[@"targetBytes"] doubleValue] / 1000000.0];
    [self.presetFormat selectItemAtIndex:[preset[@"format"] isEqualToString:@"png"] ? 1 : 0];
    self.presetStripMetadata.state = [preset[@"stripMetadata"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    self.presetWatermark.stringValue = preset[@"watermark"] ?: @"";
    self.presetDirectory.stringValue = preset[@"directory"] ?: @"";
}

- (void)presetSelectionChanged:(id)sender {
    NSInteger index = self.presetPopup.indexOfSelectedItem;
    NSArray *presets = self.settings[@"imagePresets"];
    [self populatePreset:index >= 0 && index < presets.count ? presets[index] : @{@"stripMetadata": @YES}];
}

- (void)newPreset:(id)sender {
    [self.presetPopup selectItem:nil];
    [self populatePreset:@{@"name": @"新预设", @"maxSide": @1920, @"targetBytes": @1000000, @"stripMetadata": @YES}];
}

- (void)deletePreset:(id)sender {
    NSInteger index = self.presetPopup.indexOfSelectedItem;
    NSMutableArray *presets = [self.settings[@"imagePresets"] mutableCopy];
    if (index < 0 || index >= presets.count) return;
    [presets removeObjectAtIndex:index]; self.settings[@"imagePresets"] = presets;
    [self saveSettings]; [self rebuildSettingsWindow];
}

- (void)choosePresetDirectory:(id)sender {
    NSURL *directory = [self chooseDestinationDirectoryForMove:NO];
    if (directory) self.presetDirectory.stringValue = directory.path;
}

- (void)clearPresetDirectory:(id)sender { self.presetDirectory.stringValue = @""; }

- (void)savePreset:(id)sender {
    NSScanner *sideScanner = [NSScanner scannerWithString:self.presetMaxSide.stringValue];
    NSScanner *mbScanner = [NSScanner scannerWithString:self.presetTargetMB.stringValue];
    NSInteger side = 0; double megabytes = 0;
    NSString *name = [self.presetName.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!name.length || ![sideScanner scanInteger:&side] || !sideScanner.isAtEnd || side < 0 || side > 30000 ||
        ![mbScanner scanDouble:&megabytes] || !mbScanner.isAtEnd || !isfinite(megabytes) || megabytes < 0 || megabytes > 100 ||
        (megabytes > 0 && megabytes < 0.01) || self.presetWatermark.stringValue.length > 120) {
        [self showError:@"请输入预设名称、0–30000 的整数尺寸和 0 或 0.01–100 MB 的目标体积；水印最多 120 字。"]; return;
    }
    NSString *format = self.presetFormat.indexOfSelectedItem == 1 ? @"png" : @"jpg";
    if (megabytes > 0 && [format isEqualToString:@"png"]) { [self showError:@"PNG 请把目标 MB 设为 0，或改为 JPEG。"]; return; }
    NSDictionary *preset = @{@"name": name, @"format": format, @"maxSide": @(side), @"targetBytes": @((long long)(megabytes * 1000000)),
                              @"stripMetadata": @(self.presetStripMetadata.state == NSControlStateValueOn),
                              @"watermark": self.presetWatermark.stringValue, @"directory": self.presetDirectory.stringValue};
    NSMutableArray *presets = [self.settings[@"imagePresets"] mutableCopy];
    NSInteger index = self.presetPopup.indexOfSelectedItem;
    for (NSUInteger i = 0; i < presets.count; i++) if (i != index && [presets[i][@"name"] isEqualToString:name]) { [self showError:@"已有同名预设，请使用不同名称。"]; return; }
    if (index >= 0 && index < presets.count) presets[index] = preset; else [presets addObject:preset];
    self.settings[@"imagePresets"] = presets;
    [self saveSettings]; [self rebuildSettingsWindow];
    [self.presetPopup selectItemWithTitle:name]; [self presetSelectionChanged:nil];
}

- (NSString *)askForText:(NSString *)title hint:(NSString *)hint value:(NSString *)value {
    NSAlert *alert = [[NSAlert alloc] init]; alert.messageText = title; alert.informativeText = hint;
    [alert addButtonWithTitle:@"继续"]; [alert addButtonWithTitle:@"取消"];
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 420, 28)];
    field.stringValue = value ?: @""; [field setAccessibilityLabel:title];
    alert.accessoryView = field; [NSApp activateIgnoringOtherApps:YES];
    [alert.window setInitialFirstResponder:field];
    return [alert runModal] == NSAlertFirstButtonReturn ? field.stringValue : nil;
}

- (NSInteger)chooseEntry:(NSArray<NSDictionary *> *)entries title:(NSString *)title {
    if (!entries.count) { [self showError:@"还没有可用项目，请先在设置中添加。"]; return -1; }
    NSAlert *alert = [[NSAlert alloc] init]; alert.messageText = title;
    [alert addButtonWithTitle:@"继续"]; [alert addButtonWithTitle:@"取消"];
    NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 420, 30)];
    for (NSDictionary *entry in entries) [popup addItemWithTitle:entry[@"name"]];
    [popup setAccessibilityLabel:title]; alert.accessoryView = popup;
    [NSApp activateIgnoringOtherApps:YES];
    return [alert runModal] == NSAlertFirstButtonReturn ? popup.indexOfSelectedItem : -1;
}

- (void)runBatch:(NSString *)title items:(NSArray<NSString *> *)items operation:(NSDictionary *(^)(NSString *, NSProgress *, NSError **))operation completion:(void (^)(NSArray<NSDictionary *> *))completion {
    if (self.busy) { [self showError:@"当前操作尚未结束，请等待完成或取消后再试。"]; return; }
    if (!items.count) { [self showError:@"请先在 Finder 中选择文件。"]; return; }
    self.busy = YES;
    self.jobProgress = [NSProgress progressWithTotalUnitCount:items.count];
    self.jobOutputs = @[];
    [self.jobWindow close];
    self.jobWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 700, 450) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    self.jobWindow.releasedWhenClosed = NO; self.jobWindow.title = title; [self.jobWindow center];
    NSView *root = self.jobWindow.contentView;
    self.jobStatus = [self labelWithText:@"准备执行…" size:15 bold:YES color:NSColor.labelColor];
    self.jobStatus.frame = NSMakeRect(24, 402, 650, 26); [root addSubview:self.jobStatus];
    self.jobIndicator = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(24, 374, 650, 16)];
    self.jobIndicator.indeterminate = NO; self.jobIndicator.maxValue = items.count; [root addSubview:self.jobIndicator];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(24, 72, 650, 285)]; scroll.hasVerticalScroller = YES;
    self.jobDetails = [[NSTextView alloc] initWithFrame:scroll.contentView.bounds];
    self.jobDetails.editable = NO; self.jobDetails.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
    scroll.documentView = self.jobDetails; [root addSubview:scroll];
    self.jobCancelButton = [NSButton buttonWithTitle:@"取消后续项目" target:self action:@selector(cancelCurrentOperation:)];
    self.jobCancelButton.frame = NSMakeRect(24, 22, 150, 32); [root addSubview:self.jobCancelButton];
    NSButton *reveal = [NSButton buttonWithTitle:@"在 Finder 查看结果" target:self action:@selector(revealJobOutputs:)];
    reveal.frame = NSMakeRect(184, 22, 170, 32); [root addSubview:reveal];
    NSButton *undo = [NSButton buttonWithTitle:@"撤销上次移动/重命名" target:self action:@selector(undoLastOperation:)];
    undo.frame = NSMakeRect(370, 22, 195, 32); [root addSubview:undo];
    [NSApp activateIgnoringOtherApps:YES]; [self.jobWindow makeKeyAndOrderFront:nil];
    NSProgress *progress = self.jobProgress;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray *results = [NSMutableArray array];
        NSUInteger failures = 0;
        for (NSString *item in items) {
            if (progress.cancelled) break;
            @autoreleasepool {
                dispatch_async(dispatch_get_main_queue(), ^{ self.jobStatus.stringValue = [NSString stringWithFormat:@"正在处理：%@", item.lastPathComponent]; });
                NSError *error = nil;
                NSDictionary *result = nil;
                @try { result = operation(item, progress, &error); }
                @catch (NSException *exception) { error = QRError(exception.reason ?: @"处理文件时发生异常"); }
                if (!result && !error) error = QRError(@"操作未返回结果");
                if (error) failures++;
                NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:result ?: @{}];
                entry[@"source"] = item;
                if (error) entry[@"error"] = error.localizedDescription;
                [results addObject:entry];
                progress.completedUnitCount++;
                NSString *line = [NSString stringWithFormat:@"%@ %@\n%@\n\n", error ? @"失败" : @"完成", item, error.localizedDescription ?: result[@"message"] ?: result[@"output"] ?: @""];
                double count = progress.completedUnitCount;
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.jobIndicator.doubleValue = count;
                    [self.jobDetails.textStorage appendAttributedString:[[NSAttributedString alloc] initWithString:line]];
                    [self.jobDetails scrollRangeToVisible:NSMakeRange(self.jobDetails.string.length, 0)];
                });
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy = NO; self.jobCancelButton.enabled = NO;
            NSMutableArray *outputs = [NSMutableArray array], *undo = [NSMutableArray array];
            for (NSDictionary *result in results) {
                if (result[@"output"]) [outputs addObject:[NSURL fileURLWithPath:result[@"output"]]];
                if (result[@"undo"]) [undo addObject:result[@"undo"]];
            }
            self.jobOutputs = outputs;
            if (undo.count) self.undoRecords = undo;
            self.jobStatus.stringValue = [NSString stringWithFormat:@"%@：成功 %lu，失败 %lu，未执行 %lu", progress.cancelled ? @"已取消" : @"已完成", (unsigned long)(results.count - failures), (unsigned long)failures, (unsigned long)(items.count - results.count)];
            if (completion) completion(results);
        });
    });
}

- (void)cancelCurrentOperation:(id)sender {
    [self.jobProgress cancel];
    self.jobCancelButton.enabled = NO;
    self.jobStatus.stringValue = @"正在取消；正在进行的文件复制或识别会先结束。";
}

- (void)showRecentOperation:(id)sender {
    if (!self.jobWindow) { [self showInfo:@"暂无操作记录" details:@"批量处理结果会显示在这里。"]; return; }
    [NSApp activateIgnoringOtherApps:YES]; [self.jobWindow makeKeyAndOrderFront:nil];
}

- (void)revealJobOutputs:(id)sender {
    NSMutableArray *existing = [NSMutableArray array];
    for (NSURL *url in self.jobOutputs) if (QRPathExists(url.path)) [existing addObject:url];
    if (existing.count) [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:existing];
}

- (void)undoLastOperation:(id)sender {
    if (self.busy) { [self showError:@"请等待当前操作结束。"]; return; }
    if (!self.undoRecords.count) { [self showInfo:@"暂无可撤销操作" details:@"保留本次运行中最近一批移动或重命名记录。"]; return; }
    NSAlert *alert = [[NSAlert alloc] init]; alert.messageText = @"撤销上次移动或重命名？";
    alert.informativeText = [NSString stringWithFormat:@"共 %lu 项。文件被修改或原位置已被占用时会跳过，失败项保留以便重试。", (unsigned long)self.undoRecords.count];
    [alert addButtonWithTitle:@"撤销"]; [alert addButtonWithTitle:@"取消"];
    [NSApp activateIgnoringOtherApps:YES]; if ([alert runModal] != NSAlertFirstButtonReturn) return;
    NSArray *records = [[self.undoRecords reverseObjectEnumerator] allObjects];
    NSMutableDictionary *lookup = [NSMutableDictionary dictionary];
    for (NSDictionary *record in records) lookup[record[@"target"]] = record;
    NSMutableSet *done = [NSMutableSet set];
    [self runBatch:@"撤销文件操作" items:[records valueForKey:@"target"] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSDictionary *record = lookup[path];
        if (!QRUndoMove(record, error)) return nil;
        [done addObject:path];
        return @{@"output": record[@"source"]};
    } completion:^(NSArray *results) {
        NSMutableArray *remaining = [NSMutableArray array];
        for (NSDictionary *record in records) if (![done containsObject:record[@"target"]]) [remaining addObject:record];
        self.undoRecords = remaining;
    }];
}

- (void)saveClipboardAtDirectory:(NSURL *)directory format:(NSString *)format {
    NSPasteboard *pasteboard = [self pasteboard];
    NSData *data = nil;
    if ([format isEqualToString:@"png"]) {
        NSArray<NSImage *> *images = [pasteboard readObjectsForClasses:@[NSImage.class] options:@{}];
        NSImage *image = images.firstObject;
        if (!image) { [self showError:@"剪贴板中没有可保存的图片。"]; return; }
        CGImageRef cg = [image CGImageForProposedRect:NULL context:nil hints:nil];
        if (cg) data = [[[NSBitmapImageRep alloc] initWithCGImage:cg] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    } else {
        NSString *text = [pasteboard stringForType:NSPasteboardTypeString];
        if (!text) { [self showError:@"剪贴板中没有文字。"]; return; }
        data = [text dataUsingEncoding:NSUTF8StringEncoding];
    }
    if (!data) { [self showError:@"无法读取剪贴板内容。"]; return; }
    NSData *snapshot = [data copy];
    [self runBatch:@"保存剪贴板" items:@[directory.path] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSURL *target = QRUniqueURL(directory, [@"Clipboard" stringByAppendingPathExtension:format]);
        return QRWriteNewData(snapshot, target, error) ? @{@"output": target.path} : nil;
    } completion:nil];
}

- (NSURL *)chooseApplication {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = @"选择应用"; panel.prompt = @"使用这个应用";
    panel.canChooseDirectories = NO; panel.canChooseFiles = YES; panel.allowsMultipleSelection = NO;
    panel.allowedContentTypes = @[UTTypeApplicationBundle]; panel.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
    [NSApp activateIgnoringOtherApps:YES];
    return [panel runModal] == NSModalResponseOK ? panel.URL : nil;
}

- (void)choosePreferredApplication:(id)sender {
    NSURL *url = [self chooseApplication];
    if (!url) return;
    self.settings[@"preferredApplication"] = url.path; [self saveSettings]; [self rebuildSettingsWindow];
}

- (void)clearPreferredApplication:(id)sender {
    self.settings[@"preferredApplication"] = @"";
    [self saveSettings];
    [self rebuildSettingsWindow];
}

- (void)addCustomOpenApplication:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = @"选择要添加到右键菜单的应用";
    panel.prompt = @"添加";
    panel.allowedContentTypes = @[UTTypeApplicationBundle];
    panel.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
    panel.allowsMultipleSelection = YES;
    [panel beginSheetModalForWindow:self.settingsWindow completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        NSUInteger added = 0;
        for (NSURL *url in panel.URLs) {
            if ([self registerOpenApplication:url]) added++;
        }
        if (!added) {
            [self showInfo:@"所选应用已在右键菜单中" details:@"可在列表顶部管理已添加的应用。"];
            return;
        }
        [self saveSettings];
        [self rebuildSettingsWindow];
    }];
}

- (BOOL)registerOpenApplication:(NSURL *)url {
    NSString *path = url.standardizedURL.path;
    NSString *identifier = [NSBundle bundleWithURL:url].bundleIdentifier ?: @"";
    NSMutableArray *applications = [self.settings[@"customOpenApplications"] mutableCopy];
    for (NSDictionary *application in applications) {
        if ([application[@"path"] isEqual:path] || (identifier.length && [application[@"bundleIdentifier"] isEqual:identifier])) return NO;
    }
    [applications addObject:@{
        @"id": NSUUID.UUID.UUIDString,
        @"name": [self applicationDisplayNameAtURL:url],
        @"path": path,
        @"bundleIdentifier": identifier
    }];
    self.settings[@"customOpenApplications"] = applications;
    return YES;
}

- (void)removeCustomOpenApplication:(NSButton *)sender {
    NSMutableArray<NSDictionary *> *applications = [self.settings[@"customOpenApplications"] mutableCopy] ?: [NSMutableArray array];
    NSIndexSet *matches = [applications indexesOfObjectsPassingTest:^BOOL(NSDictionary *application, NSUInteger index, BOOL *stop) {
        return [application[@"id"] isEqualToString:sender.identifier];
    }];
    if (matches.count == 0) return;
    [applications removeObjectsAtIndexes:matches];
    self.settings[@"customOpenApplications"] = applications;
    [self saveSettings];
    [self rebuildSettingsWindow];
}

- (NSDictionary *)customOpenApplicationForIdentifier:(NSString *)identifier {
    if (![identifier isKindOfClass:NSString.class] || identifier.length == 0) return nil;
    for (NSDictionary *application in self.settings[@"customOpenApplications"]) {
        if ([application[@"id"] isEqualToString:identifier]) return application;
    }
    return nil;
}

- (void)openPaths:(NSArray<NSString *> *)paths directory:(NSURL *)directory action:(NSString *)action customApplicationID:(NSString *)customApplicationID {
    NSURL *application = nil;
    if ([action isEqualToString:@"open-choose"]) {
        application = [self chooseApplication];
        if (!application) return;
    } else if ([action isEqualToString:@"open-custom"]) {
        NSDictionary *record = [self customOpenApplicationForIdentifier:customApplicationID];
        NSURL *customURL = [record[@"path"] isKindOfClass:NSString.class] ? [NSURL fileURLWithPath:record[@"path"]] : nil;
        if (!record || ![self isValidApplicationURL:customURL]) {
            [self showError:@"这个指定应用已不可用，请在“设置 → 打开方式”中移除后重新添加。"];
            return;
        }
        application = customURL;
    } else if ([action isEqualToString:@"open-preferred"]) {
        NSString *path = self.settings[@"preferredApplication"];
        if (path.length) {
            application = [NSURL fileURLWithPath:path];
            if (![self isValidApplicationURL:application]) {
                [self showError:@"常用应用已不可用，请在“设置 → 打开方式”中重新选择。"];
                return;
            }
        } else {
            application = [self chooseApplication];
            if (!application) return;
            self.settings[@"preferredApplication"] = application.path;
            [self saveSettings];
        }
    } else application = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:[action isEqualToString:@"open-vscode"] ? @"com.microsoft.VSCode" : @"com.todesktop.230313mzl4w4u92"];
    if (!application) { [self showError:@"未找到所选应用。可以在设置 → 打开方式中选择已安装的应用。"]; return; }
    NSArray *urls = QROpenTargets(paths, directory, application);
    NSWorkspaceOpenConfiguration *config = [NSWorkspaceOpenConfiguration configuration]; config.activates = YES;
    [[NSWorkspace sharedWorkspace] openURLs:urls withApplicationAtURL:application configuration:config completionHandler:^(NSRunningApplication *app, NSError *error) {
        if (error) [self showError:error.localizedDescription];
    }];
}

- (void)importTemplate:(id)sender {
    if (self.busy) { [self showError:@"请等待当前操作完成。"]; return; }
    NSOpenPanel *panel = [NSOpenPanel openPanel]; panel.title = @"导入文件或文件夹模板";
    panel.canChooseFiles = YES; panel.canChooseDirectories = YES; panel.allowsMultipleSelection = NO;
    if ([panel runModal] != NSModalResponseOK) return;
    NSURL *source = panel.URL;
    NSURL *templates = [[self settingsURL].URLByDeletingLastPathComponent URLByAppendingPathComponent:@"Templates" isDirectory:YES];
    NSString *displayName = source.lastPathComponent;
    [self runBatch:@"导入模板" items:@[source.path] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        if (![[NSFileManager defaultManager] createDirectoryAtURL:templates withIntermediateDirectories:YES attributes:nil error:error]) return nil;
        NSURL *copy = QRCopyTemplate(source, templates, [NSString stringWithFormat:@"%@-%@", NSUUID.UUID.UUIDString, displayName], error);
        return copy ? @{@"output": copy.path} : nil;
    } completion:^(NSArray *results) {
        NSString *path = [results.firstObject objectForKey:@"output"];
        if (!path) return;
        NSMutableArray *templates = [self.settings[@"importedTemplates"] mutableCopy];
        NSString *name = displayName;
        NSArray *names = [templates valueForKey:@"name"];
        for (NSUInteger suffix = 2; [names containsObject:name]; suffix++) {
            NSString *base = displayName.stringByDeletingPathExtension;
            name = [NSString stringWithFormat:@"%@ %lu", base, (unsigned long)suffix];
            if (displayName.pathExtension.length) name = [name stringByAppendingPathExtension:displayName.pathExtension];
        }
        [templates addObject:@{@"name": name, @"path": path}]; self.settings[@"importedTemplates"] = templates;
        [self saveSettings]; if ([self.settingsPage isEqualToString:@"templates"]) [self rebuildSettingsWindow];
    }];
}

- (void)removeImportedTemplate:(id)sender {
    NSInteger index = self.importedTemplatePopup.indexOfSelectedItem;
    NSMutableArray *entries = [self.settings[@"importedTemplates"] mutableCopy];
    if (index < 0 || index >= entries.count || self.busy) return;
    NSString *path = entries[index][@"path"];
    NSString *managed = [[[self settingsURL].URLByDeletingLastPathComponent URLByAppendingPathComponent:@"Templates"].path stringByAppendingString:@"/"];
    if ([path.stringByStandardizingPath hasPrefix:managed] && QRPathExists(path)) {
        NSError *error = nil;
        if (![[NSFileManager defaultManager] trashItemAtURL:[NSURL fileURLWithPath:path] resultingItemURL:NULL error:&error]) { [self showError:error.localizedDescription]; return; }
    }
    [entries removeObjectAtIndex:index]; self.settings[@"importedTemplates"] = entries;
    [self saveSettings]; [self rebuildSettingsWindow];
}

- (void)createFromTemplateAtDirectory:(NSURL *)directory imported:(BOOL)imported {
    NSDictionary *entry = nil;
    if (imported) {
        NSArray *entries = self.settings[@"importedTemplates"];
        NSInteger index = [self chooseEntry:entries title:@"选择模板"];
        if (index < 0) return;
        entry = entries[index];
    }
    NSString *name = [self askForText:imported ? @"新建模板副本" : @"新建项目文件夹" hint:imported ? @"输入完整名称；文件模板请保留扩展名。原模板不变。" : @"将创建文档、素材、输出文件夹和 README.md。" value:entry ? entry[@"name"] : @"新项目"];
    if (!name) return;
    if (!QRValidFilename(name)) { [self showError:@"请输入有效名称，不要包含斜杠、冒号或控制字符。"]; return; }
    [self runBatch:@"从模板新建" items:@[directory.path] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSURL *target = entry ? QRCopyTemplate([NSURL fileURLWithPath:entry[@"path"]], directory, name, error) : QRCreateProject(directory, name, error);
        return target ? @{@"output": target.path} : nil;
    } completion:nil];
}

- (void)runImageBatch:(NSArray<NSString *> *)paths options:(NSDictionary *)options title:(NSString *)title {
    NSDictionary *snapshot = [options copy];
    [self runBatch:title items:paths operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSURL *source = [NSURL fileURLWithPath:path];
        NSURL *destination = source.URLByDeletingLastPathComponent;
        NSString *output = snapshot[@"directory"];
        if (output.length) destination = [NSURL fileURLWithPath:output];
        else if ([snapshot[@"subfolder"] boolValue]) destination = [destination URLByAppendingPathComponent:@"已处理" isDirectory:YES];
        if (![[NSFileManager defaultManager] createDirectoryAtURL:destination withIntermediateDirectories:YES attributes:nil error:error]) return nil;
        NSURL *target = QRProcessImage(source, destination, snapshot, progress, error);
        return target ? @{@"output": target.path} : nil;
    } completion:nil];
}

- (void)processImages:(NSArray<NSString *> *)paths action:(NSString *)action {
    NSMutableDictionary *options = [@{@"format": @"jpg", @"stripMetadata": @NO} mutableCopy];
    NSString *title = @"处理图片";
    if ([action isEqualToString:@"workflow-run"]) {
        NSArray *presets = self.settings[@"imagePresets"];
        NSInteger index = [self chooseEntry:presets title:@"图片批处理"];
        if (index < 0) return;
        options = [presets[index] mutableCopy]; options[@"subfolder"] = @YES; title = options[@"name"];
    } else if ([action isEqualToString:@"image-resize"]) { options[@"maxSide"] = @1920; options[@"format"] = @"png"; }
    else if ([action isEqualToString:@"image-target-size"]) options[@"targetBytes"] = @1000000;
    else if ([action isEqualToString:@"image-strip-metadata"]) { options[@"stripMetadata"] = @YES; options[@"format"] = @"png"; }
    else if ([action isEqualToString:@"image-watermark"]) {
        NSString *text = [self askForText:@"水印文字" hint:@"在图片底部添加文字水印并另存为 PNG，最多 120 字。" value:@""];
        if (!text) return;
        if (!text.length || text.length > 120) { [self showError:@"水印请输入 1–120 个字符。"]; return; }
        options[@"watermark"] = text; options[@"format"] = @"png";
    }
    [self runImageBatch:paths options:options title:title];
}

- (void)exportManifest:(NSArray<NSString *> *)paths directory:(NSURL *)directory format:(NSString *)format {
    NSArray *selected = paths.count ? paths : @[directory.path];
    BOOL tree = [format isEqualToString:@"tree"];
    [self runBatch:tree ? @"复制目录树" : @"导出文件清单" items:@[directory.path] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSString *manifest = QRFileManifest(selected, format, progress, error);
        if (!manifest) return nil;
        if (tree) return @{@"text": manifest, @"message": @"目录树已生成"};
        NSURL *target = QRUniqueURL(directory, [@"文件清单" stringByAppendingPathExtension:format]);
        return QRWriteNewData([manifest dataUsingEncoding:NSUTF8StringEncoding], target, error) ? @{@"output": target.path} : nil;
    } completion:^(NSArray *results) {
        NSString *text = [results.firstObject objectForKey:@"text"];
        if (text) { [self copyValueToPasteboard:text label:@"目录树"]; [self showTextPreview:text title:@"目录树（已复制）"]; }
    }];
}

- (void)makePDF:(NSArray<NSString *> *)paths directory:(NSURL *)directory images:(BOOL)images {
    if (!paths.count) { [self showError:@"请选择图片或 PDF 文件。"]; return; }
    NSArray *sorted = [paths sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    NSString *name = [self askForText:images ? @"图片合成 PDF" : @"合并 PDF" hint:@"按文件名自然顺序合并。请输入输出名称，原文件保留。" value:images ? @"图片合集.pdf" : @"合并.pdf"];
    if (!name) return;
    if (!QRValidFilename(name)) { [self showError:@"请输入有效文件名。"]; return; }
    [self runBatch:@"生成 PDF" items:@[directory.path] operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSURL *target = QRCreatePDF(sorted, directory, name, images, progress, error);
        return target ? @{@"output": target.path} : nil;
    } completion:nil];
}

- (void)recognizeImages:(NSArray<NSString *> *)paths {
    [self runBatch:@"识别图片文字" items:paths operation:^NSDictionary *(NSString *path, NSProgress *progress, NSError **error) {
        NSString *text = QRRecognizeText([NSURL fileURLWithPath:path], error);
        return text ? @{@"text": text, @"message": text.length ? text : @"未识别到文字"} : nil;
    } completion:^(NSArray *results) {
        NSMutableArray *texts = [NSMutableArray array];
        for (NSDictionary *entry in results) if ([entry[@"text"] length]) [texts addObject:results.count == 1 ? entry[@"text"] : [NSString stringWithFormat:@"%@\n%@", [entry[@"source"] lastPathComponent], entry[@"text"]]];
        if (texts.count) {
            NSString *text = [texts componentsJoinedByString:@"\n\n"];
            [self copyValueToPasteboard:text label:@"识别结果"]; [self showTextPreview:text title:@"识别结果（已复制）"];
        }
    }];
}

- (void)copyBatchText:(NSArray<NSDictionary *> *)results title:(NSString *)title {
    NSMutableArray *texts = [NSMutableArray array];
    for (NSDictionary *entry in results) if ([entry[@"text"] length]) [texts addObject:entry[@"text"]];
    if (!texts.count) return;
    NSString *text = [texts componentsJoinedByString:@"\n"];
    [self copyValueToPasteboard:text label:title];
    [self showTextPreview:text title:title];
}

@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        QRAppDelegate *delegate = [[QRAppDelegate alloc] init];
        app.delegate = delegate;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [app run];
    }
    return 0;
}
