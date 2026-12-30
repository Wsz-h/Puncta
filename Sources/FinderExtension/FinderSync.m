#import <Cocoa/Cocoa.h>
#import <FinderSync/FinderSync.h>
#import "../Shared/QRFeatures.h"
#import "../Shared/QRMenuIcons.h"

@interface FinderSync : FIFinderSync
@property(nonatomic, copy) NSDictionary<NSNumber *, NSString *> *applicationIDsByTag;
@end

@implementation FinderSync



- (instancetype)init {
    self = [super init];
    if (self) {
        NSURL *rootURL = [NSURL fileURLWithPath:@"/"];
        [FIFinderSyncController defaultController].directoryURLs = [NSSet setWithObject:rootURL];
    }
    return self;
}

- (NSString *)toolbarItemName {
    return @"Puncta";
}

- (NSString *)toolbarItemToolTip {
    return @"Puncta";
}

- (NSImage *)toolbarItemImage {
    return QRMenuIcon(@"cursorarrow", nil, NSColor.systemBlueColor);
}

- (NSMenu *)menuForMenuKind:(FIMenuKind)whichMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Puncta"];
    NSDictionary *settings = [self settingsDictionary];
    NSArray *selected = [self selectedURLs];
    BOOL contextual = settings[@"contextualMenus"] ? [settings[@"contextualMenus"] boolValue] : YES;
    NSArray *pins = [settings[@"pinnedFeatures"] isKindOfClass:NSArray.class] ? settings[@"pinnedFeatures"] : @[];
    NSMutableDictionary<NSString *, NSMenu *> *groups = [NSMutableDictionary dictionary];
    NSArray *rows = QROrderedFeatures(settings);
    NSArray<NSDictionary *> *customApplications = [settings[@"customOpenApplications"] isKindOfClass:NSArray.class] ? settings[@"customOpenApplications"] : @[];
    NSMutableDictionary *applicationIDs = [NSMutableDictionary dictionary];
    for (NSUInteger applicationIndex = 0; applicationIndex < customApplications.count; applicationIndex++) {
        NSDictionary *application = customApplications[applicationIndex];
        if (![application isKindOfClass:NSDictionary.class]) continue;
        NSString *identifier = [application[@"id"] isKindOfClass:NSString.class] ? application[@"id"] : @"";
        NSString *name = [application[@"name"] isKindOfClass:NSString.class] ? application[@"name"] : @"";
        NSString *path = [application[@"path"] isKindOfClass:NSString.class] ? application[@"path"] : @"";
        if (identifier.length == 0 || name.length == 0 || !path.isAbsolutePath || ![path.pathExtension.lowercaseString isEqualToString:@"app"]) {
            continue;
        }
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"用 %@ 打开", name] action:@selector(handleMenuItem:) keyEquivalent:@""];
        item.target = self;
        item.tag = 50000 + (NSInteger)applicationIndex;
        NSImage *applicationIcon = [[NSWorkspace sharedWorkspace] iconForFile:path];
        applicationIcon.size = NSMakeSize(16, 16);
        item.image = applicationIcon;
        applicationIDs[@(item.tag)] = identifier;
        [menu addItem:item];
    }
    self.applicationIDsByTag = applicationIDs;
    for (NSInteger pinnedPass = 1; pinnedPass >= 0; pinnedPass--) {
        for (NSDictionary *row in rows) {
            NSString *key = row[@"key"];
            if ([pins containsObject:key] != (pinnedPass == 1)) continue;
            if (settings[key] && ![settings[key] boolValue]) continue;
            if (!QRFeatureMatches(row, selected, contextual)) continue;
            NSString *title = row[@"title"];
            if ([key isEqualToString:@"openPreferred"] && [settings[@"preferredApplication"] length]) {
                title = [NSString stringWithFormat:@"用 %@ 打开", [settings[@"preferredApplication"] lastPathComponent].stringByDeletingPathExtension];
            }
            NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(handleMenuItem:) keyEquivalent:@""];
            item.target = self;
            item.tag = [row[@"tag"] integerValue];
            item.representedObject = row[@"action"];
            item.image = QRFeatureIcon(row);
            NSMenu *destination = menu;
            if (!pinnedPass) {
                NSString *category = row[@"category"];
                if (!groups[category]) {
                    NSMenuItem *group = [[NSMenuItem alloc] initWithTitle:category action:nil keyEquivalent:@""];
                    group.image = QRCategoryIcon(category);
                    groups[category] = [[NSMenu alloc] initWithTitle:category];
                    group.submenu = groups[category];
                    [menu addItem:group];
                }
                destination = groups[category];
            }
            [destination addItem:item];
        }
    }
    if (selected.count) {
        for (NSString *category in @[@"复制到", @"移动到"]) {
            NSMenu *destinations = groups[category] ?: [[NSMenu alloc] initWithTitle:category];
            [self addFavoriteDestinationItemsWithPrefix:[category isEqualToString:@"复制到"] ? @"copy-to" : @"move-to" toMenu:destinations];
            if (!groups[category] && destinations.numberOfItems) {
                NSMenuItem *parent = [[NSMenuItem alloc] initWithTitle:category action:nil keyEquivalent:@""];
                parent.image = QRCategoryIcon(category);
                parent.submenu = destinations;
                [menu addItem:parent];
            }
        }
    }
    return menu;
}

- (void)addFavoriteDestinationItemsWithPrefix:(NSString *)commandPrefix toMenu:(NSMenu *)menu {
    NSDictionary *settings = [self settingsDictionary];
    BOOL addedSeparator = NO;
    for (NSInteger i = 1; i <= 3; i++) {
        NSString *path = settings[[NSString stringWithFormat:@"favoriteDir%ldPath", (long)i]];
        NSString *name = settings[[NSString stringWithFormat:@"favoriteDir%ldName", (long)i]];
        if (![path isKindOfClass:NSString.class] || path.length == 0) {
            continue;
        }
        if (!addedSeparator && menu.numberOfItems > 0) {
            [menu addItem:[NSMenuItem separatorItem]];
            addedSeparator = YES;
        }
        NSString *title = name.length > 0 ? name : path.lastPathComponent;
        NSString *action = [NSString stringWithFormat:@"%@-favorite%ld", commandPrefix, (long)i];
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(handleMenuItem:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = action;
        item.tag = ([commandPrefix isEqualToString:@"copy-to"] ? 48000 : 49000) + i;
        item.image = QRMenuIcon(@"folder", nil, QRCategoryColor(menu.title));
        [menu addItem:item];
    }
}

- (void)handleMenuItem:(NSMenuItem *)sender {
    if (sender.tag >= 50000) {
        NSString *identifier = self.applicationIDsByTag[@(sender.tag)];
        if ([identifier isKindOfClass:NSString.class] && identifier.length) {
            [self sendCommand:@"open-custom" directory:[self targetDirectory] extension:nil customApplicationID:identifier];
        }
        return;
    }
    NSString *action = nil;
    for (NSDictionary *row in QRFeatureRows()) {
        if ([row[@"tag"] integerValue] == sender.tag) { action = row[@"action"]; break; }
    }
    if (!action) {
        for (NSInteger i = 1; i <= 3; i++) {
            if (sender.tag == 48000 + i) action = [NSString stringWithFormat:@"copy-to-favorite%ld", (long)i];
            if (sender.tag == 49000 + i) action = [NSString stringWithFormat:@"move-to-favorite%ld", (long)i];
        }
    }
    if (!action) return;
    NSArray *extensions = @[@"txt", @"md", @"json", @"csv", @"html", @"yaml", @"xml", @"sh", @"py", @"js", @"ts", @"css", @"docx", @"xlsx", @"pptx"];
    BOOL create = [extensions containsObject:action];
    [self sendCommand:create ? @"create" : action directory:[self targetDirectory] extension:create ? action : nil];
}

- (NSDictionary *)settingsDictionary {
    NSDictionary *settings = [NSDictionary dictionaryWithContentsOfURL:[self settingsURL]];
    return [settings isKindOfClass:NSDictionary.class] ? settings : @{};
}

- (NSURL *)settingsURL {
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/Puncta/settings.plist"];
    return [NSURL fileURLWithPath:path];
}

- (NSURL *)targetDirectory {
    FIFinderSyncController *controller = [FIFinderSyncController defaultController];
    NSArray<NSURL *> *selectedURLs = [self selectedURLs];
    if (selectedURLs.count == 1) {
        NSURL *selectedURL = selectedURLs.firstObject;
        NSNumber *isDirectory = nil;
        [selectedURL getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
        if (isDirectory.boolValue) {
            return selectedURL;
        }
        return selectedURL.URLByDeletingLastPathComponent;
    }

    NSURL *targetedURL = controller.targetedURL;
    if (targetedURL) {
        return targetedURL;
    }

    return [NSURL fileURLWithPath:NSHomeDirectory()];
}

- (void)sendCommand:(NSString *)command directory:(NSURL *)directory extension:(NSString *)extension {
    [self sendCommand:command directory:directory extension:extension customApplicationID:nil];
}

- (void)sendCommand:(NSString *)command directory:(NSURL *)directory extension:(NSString *)extension customApplicationID:(NSString *)customApplicationID {
    NSURLComponents *components = [[NSURLComponents alloc] init];
    components.scheme = @"puncta";
    components.host = command;

    NSMutableArray<NSURLQueryItem *> *items = [NSMutableArray array];
    [items addObject:[NSURLQueryItem queryItemWithName:@"dir" value:directory.path]];
    NSString *selectedPaths = [self selectedPathsString];
    if (selectedPaths.length > 0) {
        [items addObject:[NSURLQueryItem queryItemWithName:@"paths" value:selectedPaths]];
    }
    if (extension) {
        [items addObject:[NSURLQueryItem queryItemWithName:@"ext" value:extension]];
    }
    if (customApplicationID.length > 0) {
        [items addObject:[NSURLQueryItem queryItemWithName:@"app" value:customApplicationID]];
    }
    components.queryItems = items;

    NSURL *url = components.URL;
    if (!url) {
        [self log:@"command URL build failed"];
        return;
    }

    [self writeCommandFile:url.absoluteString];
}

- (void)writeCommandFile:(NSString *)urlString {
    NSString *directoryPath = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/PunctaCommands"];
    NSError *directoryError = nil;
    [[NSFileManager defaultManager] createDirectoryAtPath:directoryPath
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:&directoryError];
    if (directoryError) {
        [self log:[NSString stringWithFormat:@"command directory create failed %@", directoryError.localizedDescription]];
        return;
    }

    NSString *filename = [NSString stringWithFormat:@"command-%lld-%u.cmd",
                          (long long)([[NSDate date] timeIntervalSince1970] * 1000),
                          arc4random_uniform(1000000)];
    NSURL *fileURL = [NSURL fileURLWithPath:[directoryPath stringByAppendingPathComponent:filename]];
    NSError *writeError = nil;
    BOOL ok = [urlString writeToURL:fileURL atomically:YES encoding:NSUTF8StringEncoding error:&writeError];
    if (!ok || writeError) {
        [self log:[NSString stringWithFormat:@"write command file failed %@", writeError.localizedDescription]];
    } else {
        [self log:[NSString stringWithFormat:@"write command file %@ %@", fileURL.path, urlString]];
    }
}

- (NSArray<NSURL *> *)selectedURLs {
    return [FIFinderSyncController defaultController].selectedItemURLs ?: @[];
}

- (NSString *)selectedPathsString {
    NSArray<NSURL *> *selectedURLs = [self selectedURLs];
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSURL *url in selectedURLs) {
        if (url.path.length > 0) {
            [paths addObject:url.path];
        }
    }
    NSData *json = [NSJSONSerialization dataWithJSONObject:paths options:0 error:NULL];
    return [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
}

- (void)log:(NSString *)message {
    NSLog(@"Puncta Extension: %@", message);
    NSString *line = [NSString stringWithFormat:@"%@ Extension: %@\n", [NSDate date], message];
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

@end
