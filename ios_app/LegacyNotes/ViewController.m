#import "ViewController.h"
#import "CanvasView.h"
#import <AVFoundation/AVFoundation.h>

static NSString * const kServerURLKey = @"LegacyNotesServerURL";
static NSString * const kDefaultServerURL = @"http://192.168.1.8:8000";

@interface ViewController () <AVAudioRecorderDelegate>
@property (strong, nonatomic) UIView *headerCard;
@property (strong, nonatomic) UIView *statusDot;
@property (strong, nonatomic) UILabel *statusLabel;
@property (strong, nonatomic) UILabel *timerLabel;

@property (strong, nonatomic) UIButton *btnRecord;
@property (strong, nonatomic) UIButton *btnTranscribe;
@property (strong, nonatomic) UIButton *btnCopyText;
@property (strong, nonatomic) UIButton *btnClear;

@property (strong, nonatomic) UISegmentedControl *modeSegment;
@property (strong, nonatomic) UIView *editorCard;
@property (strong, nonatomic) UITextView *textView;
@property (strong, nonatomic) CanvasView *canvasView;

@property (strong, nonatomic) AVAudioRecorder *recorder;
@property (strong, nonatomic) NSURL *currentAudioURL;
@property (strong, nonatomic) NSTimer *recordTimer;
@property (assign, nonatomic) NSInteger elapsedSeconds;
@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"LegacyNotes";
    self.view.backgroundColor = [UIColor colorWithRed:0.95 green:0.96 blue:0.98 alpha:1.0];
    if ([self respondsToSelector:@selector(setEdgesForExtendedLayout:)]) {
        self.edgesForExtendedLayout = UIRectEdgeNone;
    }

    UIBarButtonItem *settingsItem = [[UIBarButtonItem alloc] initWithTitle:@"IP"
                                                                     style:UIBarButtonItemStylePlain
                                                                    target:self
                                                                    action:@selector(editServerURL)];
    self.navigationItem.rightBarButtonItem = settingsItem;

    [self setupUI];
    [self refreshPendingStatus];
}

- (void)setupUI {
    CGFloat pad = 14.0;

    // Tarjeta superior de estado y temporizador
    self.headerCard = [[UIView alloc] initWithFrame:CGRectZero];
    self.headerCard.backgroundColor = [UIColor whiteColor];
    self.headerCard.layer.cornerRadius = 14.0;
    self.headerCard.layer.shadowColor = [UIColor blackColor].CGColor;
    self.headerCard.layer.shadowOpacity = 0.06;
    self.headerCard.layer.shadowRadius = 8.0;
    self.headerCard.layer.shadowOffset = CGSizeMake(0, 2);
    self.headerCard.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.headerCard];

    self.statusDot = [[UIView alloc] initWithFrame:CGRectZero];
    self.statusDot.backgroundColor = [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1.0];
    self.statusDot.layer.cornerRadius = 5.0;
    self.statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    [self.headerCard addSubview:self.statusDot];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.statusLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    self.statusLabel.textColor = [UIColor colorWithRed:0.22 green:0.25 blue:0.32 alpha:1.0];
    self.statusLabel.numberOfLines = 2;
    self.statusLabel.text = @"Listo para grabar";
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.headerCard addSubview:self.statusLabel];

    self.timerLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.timerLabel.font = [UIFont monospacedDigitSystemFontOfSize:20.0 weight:UIFontWeightSemibold];
    self.timerLabel.textColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.18 alpha:1.0];
    self.timerLabel.textAlignment = NSTextAlignmentRight;
    self.timerLabel.text = @"00:00";
    self.timerLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.headerCard addSubview:self.timerLabel];

    NSDictionary *hViews = @{@"dot": self.statusDot, @"sts": self.statusLabel, @"tmr": self.timerLabel};
    [self.headerCard addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-14-[dot(10)]-10-[sts]-8-[tmr(68)]-14-|" options:NSLayoutFormatAlignAllCenterY metrics:nil views:hViews]];
    [self.headerCard addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:|-12-[sts(>=24)]-12-|" options:0 metrics:nil views:hViews]];
    [self.headerCard addConstraint:[NSLayoutConstraint constraintWithItem:self.statusDot attribute:NSLayoutAttributeHeight relatedBy:NSLayoutRelationEqual toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1.0 constant:10.0]];

    // 4 botones principales: Grabar (#FF7F76), Guardar Transcrip (#12B7A4), Copiar, Limpiar
    UIColor *salmonSashimi = [UIColor colorWithRed:(255.0/255.0) green:(127.0/255.0) blue:(118.0/255.0) alpha:1.0];
    UIColor *turquoiseTopaz = [UIColor colorWithRed:(18.0/255.0) green:(183.0/255.0) blue:(164.0/255.0) alpha:1.0];
    UIColor *melrose = [UIColor colorWithRed:(189.0/255.0) green:(183.0/255.0) blue:(219.0/255.0) alpha:1.0];

    self.btnRecord = [self makeButtonWithTitle:@"Grabar" color:salmonSashimi];
    [self.btnRecord addTarget:self action:@selector(toggleRecord) forControlEvents:UIControlEventTouchUpInside];

    self.btnTranscribe = [self makeButtonWithTitle:@"Guardar Transcrip" color:turquoiseTopaz];
    [self.btnTranscribe addTarget:self action:@selector(transcribeAndSave) forControlEvents:UIControlEventTouchUpInside];

    self.btnCopyText = [self makeButtonWithTitle:@"Copiar" color:[UIColor colorWithRed:0.29 green:0.33 blue:0.41 alpha:1.0]];
    [self.btnCopyText addTarget:self action:@selector(copyText) forControlEvents:UIControlEventTouchUpInside];

    self.btnClear = [self makeButtonWithTitle:@"Limpiar" color:[UIColor colorWithRed:0.58 green:0.64 blue:0.72 alpha:1.0]];
    [self.btnClear addTarget:self action:@selector(clearAll) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *row1 = [[UIStackView alloc] initWithArrangedSubviews:@[self.btnRecord, self.btnTranscribe]];
    row1.axis = UILayoutConstraintAxisHorizontal;
    row1.distribution = UIStackViewDistributionFillEqually;
    row1.spacing = 10.0;
    row1.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:row1];

    UIStackView *row2 = [[UIStackView alloc] initWithArrangedSubviews:@[self.btnCopyText, self.btnClear]];
    row2.axis = UILayoutConstraintAxisHorizontal;
    row2.distribution = UIStackViewDistributionFillEqually;
    row2.spacing = 10.0;
    row2.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:row2];

    // Selector limpio: Texto | Lápiz
    self.modeSegment = [[UISegmentedControl alloc] initWithItems:@[@"Texto", @"Lápiz"]];
    self.modeSegment.selectedSegmentIndex = 0;
    self.modeSegment.tintColor = melrose;
    [self.modeSegment addTarget:self action:@selector(modeChanged) forControlEvents:UIControlEventValueChanged];
    self.modeSegment.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.modeSegment];

    // Tarjeta contenedora del editor (Texto o Lápiz)
    self.editorCard = [[UIView alloc] initWithFrame:CGRectZero];
    self.editorCard.backgroundColor = [UIColor whiteColor];
    self.editorCard.layer.cornerRadius = 14.0;
    self.editorCard.layer.borderColor = melrose.CGColor;
    self.editorCard.layer.borderWidth = 1.5;
    self.editorCard.layer.shadowColor = [UIColor blackColor].CGColor;
    self.editorCard.layer.shadowOpacity = 0.06;
    self.editorCard.layer.shadowRadius = 8.0;
    self.editorCard.layer.shadowOffset = CGSizeMake(0, 2);
    self.editorCard.clipsToBounds = NO;
    self.editorCard.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.editorCard];

    self.textView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.textView.font = [UIFont systemFontOfSize:16.0];
    self.textView.textColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.18 alpha:1.0];
    self.textView.backgroundColor = [UIColor clearColor];
    self.textView.textContainerInset = UIEdgeInsetsMake(12, 10, 12, 10);
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.editorCard addSubview:self.textView];

    self.canvasView = [[CanvasView alloc] initWithFrame:CGRectZero];
    self.canvasView.layer.cornerRadius = 14.0;
    self.canvasView.clipsToBounds = YES;
    self.canvasView.hidden = YES;
    self.canvasView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.editorCard addSubview:self.canvasView];

    NSDictionary *eViews = @{@"txt": self.textView, @"cnv": self.canvasView};
    [self.editorCard addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|[txt]|" options:0 metrics:nil views:eViews]];
    [self.editorCard addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:|[txt]|" options:0 metrics:nil views:eViews]];
    [self.editorCard addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|[cnv]|" options:0 metrics:nil views:eViews]];
    [self.editorCard addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:|[cnv]|" options:0 metrics:nil views:eViews]];

    NSDictionary *views = @{
        @"hdr": self.headerCard,
        @"r1": row1,
        @"r2": row2,
        @"seg": self.modeSegment,
        @"edt": self.editorCard
    };
    NSDictionary *metrics = @{@"p": @(pad)};
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[hdr]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[r1]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[r2]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[seg]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[edt]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:|-p-[hdr]-12-[r1(48)]-10-[r2(42)]-12-[seg(32)]-12-[edt]-p-|" options:0 metrics:metrics views:views]];
}

- (UIButton *)makeButtonWithTitle:(NSString *)title color:(UIColor *)color {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    btn.backgroundColor = color;
    btn.layer.cornerRadius = 12.0;
    return btn;
}

- (void)editServerURL {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Servidor PC"
                                                                   message:@"Direccion HTTP del servidor Python"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [self currentServerBaseURL];
        tf.keyboardType = UIKeyboardTypeURL;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Guardar" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *val = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([val hasSuffix:@"/"]) {
            val = [val substringToIndex:val.length - 1];
        }
        if (val.length > 0) {
            [[NSUserDefaults standardUserDefaults] setObject:val forKey:kServerURLKey];
            self.statusLabel.text = [NSString stringWithFormat:@"Servidor: %@", val];
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSString *)currentServerBaseURL {
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kServerURLKey];
    return saved.length > 0 ? saved : kDefaultServerURL;
}

- (NSString *)queueDirectoryPath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *qDir = [docs stringByAppendingPathComponent:@"queue"];
    [[NSFileManager defaultManager] createDirectoryAtPath:qDir withIntermediateDirectories:YES attributes:nil error:nil];
    return qDir;
}

- (NSArray<NSURL *> *)pendingQueueURLs {
    NSString *qDir = [self queueDirectoryPath];
    NSArray<NSString *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:qDir error:nil];
    NSArray<NSString *> *sorted = [files sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (NSString *name in sorted) {
        if (![name hasPrefix:@"."]) {
            [urls addObject:[NSURL fileURLWithPath:[qDir stringByAppendingPathComponent:name]]];
        }
    }
    return urls;
}

- (void)refreshPendingStatus {
    NSInteger count = [self pendingQueueURLs].count;
    if (count > 0) {
        self.statusDot.backgroundColor = [UIColor colorWithRed:0.96 green:0.62 blue:0.04 alpha:1.0];
        self.statusLabel.text = [NSString stringWithFormat:@"%ld audio(s) en cola offline", (long)count];
    } else {
        self.statusDot.backgroundColor = [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1.0];
        self.statusLabel.text = @"Listo para grabar";
    }
}

- (void)modeChanged {
    BOOL showCanvas = (self.modeSegment.selectedSegmentIndex == 1);
    self.textView.hidden = showCanvas;
    self.canvasView.hidden = !showCanvas;
    if (showCanvas) {
        [self.textView resignFirstResponder];
    }
}

- (void)loadIncomingAudioURL:(NSURL *)url {
    if (!url) return;
    BOOL accessing = NO;
    if ([url respondsToSelector:@selector(startAccessingSecurityScopedResource)]) {
        accessing = [url startAccessingSecurityScopedResource];
    }
    NSString *ext = url.pathExtension.length > 0 ? url.pathExtension : @"m4a";
    NSString *stamp = [NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970]];
    NSURL *dest = [NSURL fileURLWithPath:[[self queueDirectoryPath] stringByAppendingPathComponent:[NSString stringWithFormat:@"import_%@.%@", stamp, ext]]];
    NSError *err = nil;
    [[NSFileManager defaultManager] copyItemAtURL:url toURL:dest error:&err];
    if (accessing) {
        [url stopAccessingSecurityScopedResource];
    }
    if (!err) {
        self.currentAudioURL = dest;
        [self refreshPendingStatus];
    } else {
        self.statusLabel.text = [NSString stringWithFormat:@"Error importando: %@", err.localizedDescription];
    }
}

- (void)toggleRecord {
    [self.view endEditing:YES];
    if (self.recorder.isRecording) {
        [self.recorder stop];
        [self.recordTimer invalidate];
        self.recordTimer = nil;
        [self.btnRecord setTitle:@"Grabar" forState:UIControlStateNormal];
        self.btnRecord.backgroundColor = [UIColor colorWithRed:(255.0/255.0) green:(127.0/255.0) blue:(118.0/255.0) alpha:1.0];
        [self refreshPendingStatus];
        return;
    }

    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session requestRecordPermission:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!granted) {
                self.statusLabel.text = @"Permiso de microfono denegado";
                return;
            }
            NSError *err = nil;
            [session setCategory:AVAudioSessionCategoryPlayAndRecord error:&err];
            [session setActive:YES error:&err];

            NSDateFormatter *df = [[NSDateFormatter alloc] init];
            df.dateFormat = @"yyyyMMdd_HHmmss";
            NSString *fileName = [NSString stringWithFormat:@"rec_%@.m4a", [df stringFromDate:[NSDate date]]];
            self.currentAudioURL = [NSURL fileURLWithPath:[[self queueDirectoryPath] stringByAppendingPathComponent:fileName]];

            NSDictionary *settings = @{
                AVFormatIDKey: @(kAudioFormatMPEG4AAC),
                AVSampleRateKey: @16000.0,
                AVNumberOfChannelsKey: @1,
                AVEncoderAudioQualityKey: @(AVAudioQualityHigh)
            };
            self.recorder = [[AVAudioRecorder alloc] initWithURL:self.currentAudioURL settings:settings error:&err];
            if (err || ![self.recorder record]) {
                self.statusLabel.text = [NSString stringWithFormat:@"Error al grabar: %@", err.localizedDescription];
                return;
            }
            self.elapsedSeconds = 0;
            self.timerLabel.text = @"00:00";
            [self.btnRecord setTitle:@"Detener" forState:UIControlStateNormal];
            self.btnRecord.backgroundColor = [UIColor colorWithRed:0.15 green:0.15 blue:0.18 alpha:1.0];
            self.statusDot.backgroundColor = [UIColor colorWithRed:0.90 green:0.22 blue:0.21 alpha:1.0];
            self.statusLabel.text = @"Grabando...";
            self.recordTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(updateRecordTimer) userInfo:nil repeats:YES];
        });
    }];
}

- (void)updateRecordTimer {
    self.elapsedSeconds++;
    NSInteger mins = self.elapsedSeconds / 60;
    NSInteger secs = self.elapsedSeconds % 60;
    self.timerLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)mins, (long)secs];
}

- (void)transcribeAndSave {
    [self.view endEditing:YES];
    NSArray<NSURL *> *queue = [self pendingQueueURLs];
    if (queue.count > 0) {
        self.btnTranscribe.enabled = NO;
        [self processQueueAtIndex:0 urls:queue];
        return;
    }

    // Si no hay audios pendientes, guardar texto/dibujo en una sola nota
    NSString *txt = self.textView.text ?: @"";
    NSData *pngData = [self.canvasView hasDrawing] ? [self.canvasView exportPNGData] : nil;
    if (txt.length == 0 && pngData.length == 0) {
        self.statusLabel.text = @"Graba un audio o escribe una nota";
        return;
    }
    [self uploadNoteOnlyWithText:txt imageData:pngData];
}

- (void)processQueueAtIndex:(NSInteger)idx urls:(NSArray<NSURL *> *)urls {
    if (idx >= urls.count) {
        self.btnTranscribe.enabled = YES;
        [self refreshPendingStatus];
        self.statusLabel.text = @"Transcripcion guardada en el PC";
        return;
    }

    NSURL *fileURL = urls[idx];
    NSData *audioData = [NSData dataWithContentsOfURL:fileURL];
    if (audioData.length == 0) {
        [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
        [self processQueueAtIndex:idx + 1 urls:urls];
        return;
    }

    self.statusDot.backgroundColor = [UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:1.0];
    self.statusLabel.text = [NSString stringWithFormat:@"Transcribiendo %ld de %ld...", (long)(idx + 1), (long)urls.count];

    NSString *urlStr = [NSString stringWithFormat:@"%@/transcribe", [self currentServerBaseURL]];
    NSString *boundary = [NSString stringWithFormat:@"Boundary-%@", [[NSUUID UUID] UUIDString]];
    NSMutableData *body = [NSMutableData data];
    [self appendField:@"language" value:@"es" toData:body boundary:boundary];
    [self appendField:@"device_name" value:[UIDevice currentDevice].model toData:body boundary:boundary];
    [self appendField:@"note_text" value:(idx == 0 ? (self.textView.text ?: @"") : @"") toData:body boundary:boundary];
    [self appendField:@"save_note" value:@"true" toData:body boundary:boundary];
    [self appendFileField:@"audio" filename:fileURL.lastPathComponent mimeType:@"audio/m4a" data:audioData toData:body boundary:boundary];
    [body appendData:[[NSString stringWithFormat:@"--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 180.0;
    [req setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                self.btnTranscribe.enabled = YES;
                self.statusDot.backgroundColor = [UIColor colorWithRed:0.96 green:0.62 blue:0.04 alpha:1.0];
                self.statusLabel.text = @"PC desconectado. Guardado en cola offline.";
                return;
            }
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([json[@"ok"] boolValue]) {
                NSString *txt = json[@"text"] ?: @"";
                if (txt.length > 0) {
                    if (self.textView.text.length > 0) {
                        self.textView.text = [NSString stringWithFormat:@"%@\n\n%@", self.textView.text, txt];
                    } else {
                        self.textView.text = txt;
                    }
                }
                [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
                self.modeSegment.selectedSegmentIndex = 0;
                [self modeChanged];
                [self processQueueAtIndex:idx + 1 urls:urls];
            } else {
                self.btnTranscribe.enabled = YES;
                self.statusLabel.text = json[@"detail"] ?: @"Error del servidor";
            }
        });
    }] resume];
}

- (void)uploadNoteOnlyWithText:(NSString *)txt imageData:(NSData *)pngData {
    self.btnTranscribe.enabled = NO;
    self.statusLabel.text = @"Guardando nota en PC...";
    NSString *urlStr = [NSString stringWithFormat:@"%@/notes", [self currentServerBaseURL]];
    NSString *boundary = [NSString stringWithFormat:@"Boundary-%@", [[NSUUID UUID] UUIDString]];
    NSMutableData *body = [NSMutableData data];
    [self appendField:@"note_text" value:txt toData:body boundary:boundary];
    [self appendField:@"device_name" value:[UIDevice currentDevice].model toData:body boundary:boundary];
    if (pngData.length > 0) {
        [self appendFileField:@"image" filename:@"canvas.png" mimeType:@"image/png" data:pngData toData:body boundary:boundary];
    }
    [body appendData:[[NSString stringWithFormat:@"--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 30.0;
    [req setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.btnTranscribe.enabled = YES;
            if (error) {
                self.statusLabel.text = @"PC desconectado";
                return;
            }
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            self.statusLabel.text = [json[@"ok"] boolValue] ? @"Nota guardada en el PC" : @"Error al guardar";
        });
    }] resume];
}

- (void)copyText {
    [UIPasteboard generalPasteboard].string = self.textView.text ?: @"";
    self.statusLabel.text = @"Texto copiado al portapapeles";
}

- (void)clearAll {
    self.textView.text = @"";
    [self.canvasView clearCanvas];
    self.timerLabel.text = @"00:00";
    [self refreshPendingStatus];
}

- (void)appendField:(NSString *)name value:(NSString *)value toData:(NSMutableData *)data boundary:(NSString *)boundary {
    [data appendData:[[NSString stringWithFormat:@"--%@\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
    [data appendData:[[NSString stringWithFormat:@"Content-Disposition: form-data; name=\"%@\"\r\n\r\n%@\r\n", name, value] dataUsingEncoding:NSUTF8StringEncoding]];
}

- (void)appendFileField:(NSString *)name filename:(NSString *)filename mimeType:(NSString *)mime data:(NSData *)fileData toData:(NSMutableData *)data boundary:(NSString *)boundary {
    [data appendData:[[NSString stringWithFormat:@"--%@\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
    [data appendData:[[NSString stringWithFormat:@"Content-Disposition: form-data; name=\"%@\"; filename=\"%@\"\r\n", name, filename] dataUsingEncoding:NSUTF8StringEncoding]];
    [data appendData:[[NSString stringWithFormat:@"Content-Type: %@\r\n\r\n", mime] dataUsingEncoding:NSUTF8StringEncoding]];
    [data appendData:fileData];
    [data appendData:[@"\r\n" dataUsingEncoding:NSUTF8StringEncoding]];
}

@end
