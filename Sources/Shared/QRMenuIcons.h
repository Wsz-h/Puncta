#import <Cocoa/Cocoa.h>

static inline NSImage *QRRenderMenuImage(void (^draw)(void)) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                    pixelsWide:32
                                                                    pixelsHigh:32
                                                                 bitsPerSample:8
                                                               samplesPerPixel:4
                                                                      hasAlpha:YES
                                                                      isPlanar:NO
                                                                colorSpaceName:NSCalibratedRGBColorSpace
                                                                   bytesPerRow:0
                                                                  bitsPerPixel:0];
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    if (context) {
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:context];
        context.imageInterpolation = NSImageInterpolationHigh;
        CGContextScaleCTM(context.CGContext, 2.0, 2.0);
        draw();
        [NSGraphicsContext restoreGraphicsState];
    }
    rep.size = NSMakeSize(16, 16);
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
    [image addRepresentation:rep];
    return image;
}

static inline NSColor *QRColorFromHex(unsigned rgb) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0
                               green:((rgb >> 8) & 255) / 255.0
                                blue:(rgb & 255) / 255.0
                               alpha:1.0];
}

static inline void QRDrawCenteredMark(NSString *mark, CGFloat fontSize, NSFontWeight weight, BOOL monospaced, NSColor *color, NSPoint center) {
    NSFont *font = monospaced
        ? [NSFont monospacedSystemFontOfSize:fontSize weight:weight]
        : [NSFont systemFontOfSize:fontSize weight:weight];
    NSDictionary *attributes = @{NSFontAttributeName: font, NSForegroundColorAttributeName: color};
    NSSize bounds = [mark sizeWithAttributes:attributes];
    [mark drawAtPoint:NSMakePoint(center.x - bounds.width / 2.0, center.y - bounds.height / 2.0) withAttributes:attributes];
}

static inline void QRDrawDocumentBase(CGFloat left, CGFloat right, NSColor *accent) {
    CGFloat bottom = 1.0, top = 15.0, radius = 1.5, fold = 3.4;
    NSBezierPath *page = [NSBezierPath bezierPath];
    [page moveToPoint:NSMakePoint(left + radius, bottom)];
    [page lineToPoint:NSMakePoint(right - radius, bottom)];
    [page curveToPoint:NSMakePoint(right, bottom + radius)
         controlPoint1:NSMakePoint(right - radius * 0.45, bottom)
         controlPoint2:NSMakePoint(right, bottom + radius * 0.45)];
    [page lineToPoint:NSMakePoint(right, top - fold)];
    [page lineToPoint:NSMakePoint(right - fold, top)];
    [page lineToPoint:NSMakePoint(left + radius, top)];
    [page curveToPoint:NSMakePoint(left, top - radius)
         controlPoint1:NSMakePoint(left + radius * 0.45, top)
         controlPoint2:NSMakePoint(left, top - radius * 0.45)];
    [page lineToPoint:NSMakePoint(left, bottom + radius)];
    [page curveToPoint:NSMakePoint(left + radius, bottom)
         controlPoint1:NSMakePoint(left, bottom + radius * 0.45)
         controlPoint2:NSMakePoint(left + radius * 0.45, bottom)];
    [page closePath];

    [[NSColor colorWithSRGBRed:1.0 green:1.0 blue:1.0 alpha:1.0] setFill];
    [page fill];

    NSBezierPath *corner = [NSBezierPath bezierPath];
    [corner moveToPoint:NSMakePoint(right - fold, top)];
    [corner lineToPoint:NSMakePoint(right - fold, top - fold)];
    [corner lineToPoint:NSMakePoint(right, top - fold)];
    [corner closePath];
    [[accent colorWithAlphaComponent:0.20] setFill];
    [corner fill];

    NSBezierPath *crease = [NSBezierPath bezierPath];
    [crease moveToPoint:NSMakePoint(right - fold, top)];
    [crease lineToPoint:NSMakePoint(right - fold, top - fold)];
    [crease lineToPoint:NSMakePoint(right, top - fold)];
    crease.lineWidth = 0.6;
    crease.lineJoinStyle = NSLineJoinStyleRound;
    [[accent colorWithAlphaComponent:0.40] setStroke];
    [crease stroke];

    page.lineWidth = 0.75;
    [[NSColor colorWithSRGBRed:0.08 green:0.11 blue:0.16 alpha:0.24] setStroke];
    [page stroke];
}

static inline void QRDrawOfficeFileGlyph(NSString *letter, NSColor *accent) {
    QRDrawDocumentBase(3.0, 14.5, accent);

    NSBezierPath *lines = [NSBezierPath bezierPath];
    [lines moveToPoint:NSMakePoint(10.4, 8.0)];
    [lines lineToPoint:NSMakePoint(12.9, 8.0)];
    [lines moveToPoint:NSMakePoint(10.4, 5.4)];
    [lines lineToPoint:NSMakePoint(12.4, 5.4)];
    lines.lineWidth = 0.9;
    lines.lineCapStyle = NSLineCapStyleRound;
    [[accent colorWithAlphaComponent:0.32] setStroke];
    [lines stroke];

    NSBezierPath *tile = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1.2, 3.0, 8.6, 8.6) xRadius:1.8 yRadius:1.8];
    [accent setFill];
    [tile fill];

    CGFloat fontSize = [letter isEqualToString:@"W"] ? 6.6 : 7.0;
    QRDrawCenteredMark(letter, fontSize, NSFontWeightBold, NO, NSColor.whiteColor, NSMakePoint(5.5, 7.3));
}

static inline void QRDrawMinimalFileIcon(NSString *extension, NSColor *accent) {
    if ([extension isEqualToString:@"docx"]) { QRDrawOfficeFileGlyph(@"W", accent); return; }
    if ([extension isEqualToString:@"xlsx"]) { QRDrawOfficeFileGlyph(@"X", accent); return; }
    if ([extension isEqualToString:@"pptx"]) { QRDrawOfficeFileGlyph(@"P", accent); return; }

    QRDrawDocumentBase(2.0, 14.0, accent);
    [accent setStroke];
    [accent setFill];

    if ([extension isEqualToString:@"txt"]) {
        NSBezierPath *lines = [NSBezierPath bezierPath];
        [lines moveToPoint:NSMakePoint(4.0, 9.6)]; [lines lineToPoint:NSMakePoint(8.8, 9.6)];
        [lines moveToPoint:NSMakePoint(4.0, 6.8)]; [lines lineToPoint:NSMakePoint(11.8, 6.8)];
        [lines moveToPoint:NSMakePoint(4.0, 4.0)]; [lines lineToPoint:NSMakePoint(9.6, 4.0)];
        lines.lineWidth = 1.15;
        lines.lineCapStyle = NSLineCapStyleRound;
        [lines stroke];
    } else if ([extension isEqualToString:@"md"]) {
        NSBezierPath *glyph = [NSBezierPath bezierPath];
        [glyph moveToPoint:NSMakePoint(3.8, 3.8)];
        [glyph lineToPoint:NSMakePoint(3.8, 8.6)];
        [glyph lineToPoint:NSMakePoint(6.0, 5.8)];
        [glyph lineToPoint:NSMakePoint(8.2, 8.6)];
        [glyph lineToPoint:NSMakePoint(8.2, 3.8)];
        [glyph moveToPoint:NSMakePoint(10.8, 8.6)];
        [glyph lineToPoint:NSMakePoint(10.8, 4.0)];
        [glyph moveToPoint:NSMakePoint(9.5, 5.4)];
        [glyph lineToPoint:NSMakePoint(10.8, 3.8)];
        [glyph lineToPoint:NSMakePoint(12.1, 5.4)];
        glyph.lineWidth = 1.1;
        glyph.lineCapStyle = NSLineCapStyleRound;
        glyph.lineJoinStyle = NSLineJoinStyleRound;
        [glyph stroke];
    } else if ([extension isEqualToString:@"json"]) {
        QRDrawCenteredMark(@"{}", 7.6, NSFontWeightBold, YES, accent, NSMakePoint(8.0, 6.4));
    } else if ([extension isEqualToString:@"csv"]) {
        [[accent colorWithAlphaComponent:0.20] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(4.0, 7.5, 8.0, 2.1) xRadius:0.4 yRadius:0.4] fill];
        NSBezierPath *grid = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(4.0, 3.2, 8.0, 6.4) xRadius:0.8 yRadius:0.8];
        [grid moveToPoint:NSMakePoint(4.0, 7.5)]; [grid lineToPoint:NSMakePoint(12.0, 7.5)];
        [grid moveToPoint:NSMakePoint(4.0, 5.35)]; [grid lineToPoint:NSMakePoint(12.0, 5.35)];
        [grid moveToPoint:NSMakePoint(7.6, 3.2)]; [grid lineToPoint:NSMakePoint(7.6, 9.6)];
        grid.lineWidth = 0.85;
        [grid stroke];
    } else if ([extension isEqualToString:@"html"]) {
        NSBezierPath *glyph = [NSBezierPath bezierPath];
        [glyph moveToPoint:NSMakePoint(5.8, 8.4)]; [glyph lineToPoint:NSMakePoint(3.8, 6.2)]; [glyph lineToPoint:NSMakePoint(5.8, 4.0)];
        [glyph moveToPoint:NSMakePoint(8.8, 8.8)]; [glyph lineToPoint:NSMakePoint(7.2, 3.6)];
        [glyph moveToPoint:NSMakePoint(10.2, 8.4)]; [glyph lineToPoint:NSMakePoint(12.2, 6.2)]; [glyph lineToPoint:NSMakePoint(10.2, 4.0)];
        glyph.lineWidth = 1.05;
        glyph.lineCapStyle = NSLineCapStyleRound;
        glyph.lineJoinStyle = NSLineJoinStyleRound;
        [glyph stroke];
    } else if ([extension isEqualToString:@"yaml"]) {
        QRDrawCenteredMark(@"Y:", 7.2, NSFontWeightBold, NO, accent, NSMakePoint(8.1, 6.3));
    } else if ([extension isEqualToString:@"xml"]) {
        NSBezierPath *brackets = [NSBezierPath bezierPath];
        [brackets moveToPoint:NSMakePoint(6.0, 8.4)]; [brackets lineToPoint:NSMakePoint(3.9, 6.2)]; [brackets lineToPoint:NSMakePoint(6.0, 4.0)];
        [brackets moveToPoint:NSMakePoint(10.0, 8.4)]; [brackets lineToPoint:NSMakePoint(12.1, 6.2)]; [brackets lineToPoint:NSMakePoint(10.0, 4.0)];
        brackets.lineWidth = 1.05;
        brackets.lineCapStyle = NSLineCapStyleRound;
        brackets.lineJoinStyle = NSLineJoinStyleRound;
        [brackets stroke];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(7.1, 5.3, 1.8, 1.8)] fill];
    } else if ([extension isEqualToString:@"sh"]) {
        NSBezierPath *prompt = [NSBezierPath bezierPath];
        [prompt moveToPoint:NSMakePoint(4.1, 8.6)]; [prompt lineToPoint:NSMakePoint(6.9, 6.3)]; [prompt lineToPoint:NSMakePoint(4.1, 4.0)];
        [prompt moveToPoint:NSMakePoint(7.9, 4.0)]; [prompt lineToPoint:NSMakePoint(11.7, 4.0)];
        prompt.lineWidth = 1.15;
        prompt.lineCapStyle = NSLineCapStyleRound;
        prompt.lineJoinStyle = NSLineJoinStyleRound;
        [prompt stroke];
    } else if ([extension isEqualToString:@"py"]) {
        QRDrawCenteredMark(@"Py", 6.8, NSFontWeightBold, NO, accent, NSMakePoint(8.0, 6.2));
    } else if ([extension isEqualToString:@"js"]) {
        QRDrawCenteredMark(@"JS", 6.8, NSFontWeightBold, NO, accent, NSMakePoint(8.0, 6.2));
    } else if ([extension isEqualToString:@"ts"]) {
        QRDrawCenteredMark(@"TS", 6.8, NSFontWeightBold, NO, accent, NSMakePoint(8.0, 6.2));
    } else if ([extension isEqualToString:@"css"]) {
        NSBezierPath *hash = [NSBezierPath bezierPath];
        [hash moveToPoint:NSMakePoint(6.1, 3.6)]; [hash lineToPoint:NSMakePoint(7.1, 9.0)];
        [hash moveToPoint:NSMakePoint(9.1, 3.6)]; [hash lineToPoint:NSMakePoint(10.1, 9.0)];
        [hash moveToPoint:NSMakePoint(4.6, 7.4)]; [hash lineToPoint:NSMakePoint(11.6, 7.4)];
        [hash moveToPoint:NSMakePoint(4.2, 5.2)]; [hash lineToPoint:NSMakePoint(11.2, 5.2)];
        hash.lineWidth = 1.1;
        hash.lineCapStyle = NSLineCapStyleRound;
        [hash stroke];
    } else if ([extension isEqualToString:@"png"] || [extension isEqualToString:@"jpeg"] || [extension isEqualToString:@"webp"]) {
        NSBezierPath *accentBar = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(4.0, 10.6, 4.8, 1.3) xRadius:0.65 yRadius:0.65];
        [[accent colorWithAlphaComponent:0.45] setFill];
        [accentBar fill];
        NSString *label = [extension isEqualToString:@"png"] ? @"PNG" : [extension isEqualToString:@"jpeg"] ? @"JPG" : @"WP";
        CGFloat size = label.length == 2 ? 6.0 : 4.9;
        QRDrawCenteredMark(label, size, NSFontWeightBold, NO, accent, NSMakePoint(8.0, 5.8));
    }
}

// Render concrete 2x bitmap images for Finder, which presents the menu in another process.
static inline NSImage *QRMenuIcon(NSString *symbol, NSString *mark, NSColor *color) {
    static NSCache *images;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ images = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%@/%@/%@", symbol ?: @"", mark ?: @"", color ?: @""];
    NSImage *image = [images objectForKey:key];
    if (image) return image;

    image = QRRenderMenuImage(^{
        if (mark) {
            QRDrawDocumentBase(2.0, 14.0, color);
            CGFloat size = mark.length == 1 ? 7.6 : mark.length == 2 ? 6.6 : 4.9;
            QRDrawCenteredMark(mark, size, NSFontWeightBold, NO, color, NSMakePoint(8.0, 6.2));
        } else {
            NSImage *glyph = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil] ?:
                             [NSImage imageWithSystemSymbolName:@"doc" accessibilityDescription:nil];
            NSImageSymbolConfiguration *sizeConfig = [NSImageSymbolConfiguration configurationWithPointSize:13.0 weight:NSFontWeightMedium];
            NSImageSymbolConfiguration *palette = [NSImageSymbolConfiguration configurationWithPaletteColors:@[color]];
            glyph = [glyph imageWithSymbolConfiguration:[sizeConfig configurationByApplyingConfiguration:palette]];
            CGFloat maxDimension = MAX(glyph.size.width, glyph.size.height);
            if (maxDimension > 0) {
                CGFloat scale = 13.5 / maxDimension;
                NSSize size = NSMakeSize(glyph.size.width * scale, glyph.size.height * scale);
                [glyph drawInRect:NSMakeRect(8.0 - size.width / 2.0, 8.0 - size.height / 2.0, size.width, size.height)
                         fromRect:NSZeroRect
                        operation:NSCompositingOperationSourceOver
                         fraction:1.0];
            }
        }
    });
    [images setObject:image forKey:key];
    return image;
}

static inline NSColor *QRCategoryColor(NSString *category) {
    return @{@"复制": NSColor.systemIndigoColor, @"复制到": NSColor.systemCyanColor,
             @"移动到": NSColor.systemOrangeColor, @"图片工具": NSColor.systemPurpleColor,
             @"文本工具": NSColor.systemGreenColor, @"PDF 与识别": NSColor.systemRedColor,
             @"文件操作": NSColor.systemPinkColor, @"打开方式": NSColor.systemIndigoColor,
             @"文件清单": NSColor.systemBrownColor}[category] ?: NSColor.systemBlueColor;
}

static inline NSImage *QRCategoryIcon(NSString *category) {
    NSString *symbol = @{@"新建文件": @"doc.badge.plus", @"复制": @"doc.on.doc", @"复制到": @"folder.badge.plus",
                         @"移动到": @"folder", @"文件操作": @"wrench.and.screwdriver", @"图片工具": @"photo",
                         @"文本工具": @"textformat", @"打开方式": @"square.grid.2x2", @"PDF 与识别": @"doc.viewfinder",
                         @"文件清单": @"list.bullet"}[category];
    return QRMenuIcon(symbol, nil, QRCategoryColor(category));
}

static inline NSImage *QRFileIcon(NSString *extension) {
    static NSDictionary<NSString *, NSNumber *> *colors;
    static NSCache *fileImages;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fileImages = [NSCache new];
        colors = @{
            @"txt": @0x586776, @"md": @0x2B384A, @"json": @0xC27600,
            @"csv": @0x0F856B, @"html": @0xD84D24, @"yaml": @0xC23862,
            @"xml": @0x7D46C0, @"sh": @0x2F3E4E, @"py": @0x2E6CA8,
            @"js": @0xB67E00, @"ts": @0x246FD1, @"css": @0x5E42C8,
            @"docx": @0x1E5CC8, @"xlsx": @0x157F4E, @"pptx": @0xD24726,
            @"png": @0x2471B8, @"jpeg": @0xA8427C, @"webp": @0x168370
        };
    });
    if (!extension.length) return nil;
    NSNumber *hex = colors[extension];
    if (!hex) return nil;
    NSImage *cached = [fileImages objectForKey:extension];
    if (cached) return cached;
    NSColor *accent = QRColorFromHex(hex.unsignedIntValue);
    NSImage *image = QRRenderMenuImage(^{
        QRDrawMinimalFileIcon(extension, accent);
    });
    [fileImages setObject:image forKey:extension];
    return image;
}

static inline NSImage *QRFeatureIcon(NSDictionary *row) {
    NSString *action = row[@"action"];
    NSString *extension = [action hasPrefix:@"image-convert-"] ? [action substringFromIndex:@"image-convert-".length] : action;
    return QRFileIcon(extension) ?: QRMenuIcon(row[@"symbol"], nil, QRCategoryColor(row[@"category"]));
}
