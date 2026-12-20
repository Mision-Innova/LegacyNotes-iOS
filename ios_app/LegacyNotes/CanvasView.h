#import <UIKit/UIKit.h>

@interface CanvasView : UIView
- (void)clearCanvas;
- (BOOL)hasDrawing;
- (NSData *)exportPNGData;
@end
