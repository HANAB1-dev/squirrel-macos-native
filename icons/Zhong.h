// A five-stroke geometric mark drawn on a 100 x 110 design grid.
// No typeface, font outlines, external artwork or runtime font lookup.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

static int writeZhong(const char *filename, bool menu) {
    const CGRect media = CGRectMake(0, 0, 22, 16);
    const CGFloat scale = menu ? 0.093 : 0.089;
    const CGAffineTransform center = CGAffineTransformMake(scale, 0, 0, scale, 11, 8);
    const CGRect strokes[] = {
        CGRectMake(-50, -23, 16, 60), CGRectMake(34, -23, 16, 60),
        CGRectMake(-50, 22, 100, 15), CGRectMake(-50, -17.5, 100, 15),
        CGRectMake(-8, -55, 16, 110)
    };
    CGPathRef mark = NULL;
    for (int i = 0; i < 5; ++i) {
        CGPathRef stroke = CGPathCreateWithRoundedRect(strokes[i], 5, 5, NULL);
        if (!mark) { mark = stroke; continue; }
        CGPathRef joined = CGPathCreateCopyByUnioningPath(mark, stroke, false);
        CGPathRelease(stroke);
        CGPathRelease(mark);
        mark = joined;
    }
    CGMutablePathRef template = CGPathCreateMutable();
    if (menu) CGPathAddRoundedRect(template, NULL, media, 5.8, 5.8);
    CGPathAddPath(template, &center, mark);
    CGPathRelease(mark);
    NSURL *url = [NSURL fileURLWithPath:@(filename)];
    CGContextRef pdf = CGPDFContextCreateWithURL((__bridge CFURLRef)url, &media, NULL);
    if (!pdf) { CGPathRelease(template); return 4; }
    CGPDFContextBeginPage(pdf, NULL);
    CGContextAddPath(pdf, template);
    CGContextSetGrayFillColor(pdf, 0, 1);
    CGContextEOFillPath(pdf);
    CGPDFContextEndPage(pdf);
    CGPDFContextClose(pdf);
    CGContextRelease(pdf);
    CGPathRelease(template);
    return 0;
}
