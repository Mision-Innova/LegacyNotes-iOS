#import "CanvasView.h"

@interface CanvasView ()
@property (strong, nonatomic) NSMutableArray<UIBezierPath *> *paths;
@property (strong, nonatomic) UIBezierPath *currentPath;
@end

@implementation CanvasView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor whiteColor];
        self.multipleTouchEnabled = NO;
        _paths = [NSMutableArray array];
    }
    return self;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = [touches anyObject];
    CGPoint pt = [touch locationInView:self];
    self.currentPath = [UIBezierPath bezierPath];
    self.currentPath.lineWidth = 2.5;
    self.currentPath.lineCapStyle = kCGLineCapRound;
    self.currentPath.lineJoinStyle = kCGLineJoinRound;
    [self.currentPath moveToPoint:pt];
    [self.paths addObject:self.currentPath];
    [self setNeedsDisplay];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = [touches anyObject];
    CGPoint pt = [touch locationInView:self];
    [self.currentPath addLineToPoint:pt];
    [self setNeedsDisplay];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    self.currentPath = nil;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    [[UIColor colorWithWhite:0.1 alpha:1.0] setStroke];
    for (UIBezierPath *path in self.paths) {
        [path stroke];
    }
}

- (void)clearCanvas {
    [self.paths removeAllObjects];
    self.currentPath = nil;
    [self setNeedsDisplay];
}

- (BOOL)hasDrawing {
    return self.paths.count > 0;
}

- (NSData *)exportPNGData {
    UIGraphicsBeginImageContextWithOptions(self.bounds.size, YES, 1.0);
    [self.layer renderInContext:UIGraphicsGetCurrentContext()];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return UIImagePNGRepresentation(img);
}

@end
