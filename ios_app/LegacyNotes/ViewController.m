#import "ViewController.h"
#import "CanvasView.h"
#import <AVFoundation/AVFoundation.h>

static NSString * const kServerURLKey = @"LegacyNotesServerURL";
static NSString * const kDefaultServerURL = @"http://192.168.1.8:8000";

@interface ViewController () <AVAudioRecorderDelegate>
@property (strong, nonatomic) UITextField *serverField;
@property (strong, nonatomic) UILabel *statusLabel;
@property (strong, nonatomic) UIButton *recordButton;
@property (strong, nonatomic) UIButton *transcribeButton;
@property (strong, nonatomic) UIButton *copyTextButton;
@property (strong, nonatomic) UIButton *sendNoteButton;
@property (strong, nonatomic) UIButton *clearButton;
@property (strong, nonatomic) UISegmentedControl *modeSegment;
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
    self.view.backgroundColor = [UIColor colorWithWhite:0.95 alpha:1.0];
    if ([self respondsToSelector:@selector(setEdgesForExtendedLayout:)]) {
        self.edgesForExtendedLayout = UIRectEdgeNone;
    }

    [self setupUI];
}

- (void)setupUI {
    CGFloat pad = 10.0;

    self.serverField = [[UITextField alloc] initWithFrame:CGRectZero];
    self.serverField.borderStyle = UITextBorderStyleRoundedRect;
    self.serverField.font = [UIFont systemFontOfSize:14.0];
    self.serverField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.serverField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.serverField.keyboardType = UIKeyboardTypeURL;
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kServerURLKey];
    self.serverField.text = saved.length > 0 ? saved : kDefaultServerURL;
    self.serverField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.serverField];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.statusLabel.font = [UIFont systemFontOfSize:13.0];
    self.statusLabel.textColor = [UIColor darkGrayColor];
    self.statusLabel.text = @"Listo para grabar o escribir.";
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.statusLabel];

    self.recordButton = [self makeButtonWithTitle:@"Grabar" color:[UIColor colorWithRed:0.85 green:0.18 blue:0.18 alpha:1.0]];
    [self.recordButton addTarget:self action:@selector(toggleRecord) forControlEvents:UIControlEventTouchUpInside];

    self.transcribeButton = [self makeButtonWithTitle:@"Transcribir" color:[UIColor colorWithRed:0.0 green:0.48 blue:1.0 alpha:1.0]];
    [self.transcribeButton addTarget:self action:@selector(transcribeAudio) forControlEvents:UIControlEventTouchUpInside];

    self.copyTextButton = [self makeButtonWithTitle:@"Copiar" color:[UIColor colorWithRed:0.35 green:0.35 blue:0.4 alpha:1.0]];
    [self.copyTextButton addTarget:self action:@selector(copyText) forControlEvents:UIControlEventTouchUpInside];

    self.sendNoteButton = [self makeButtonWithTitle:@"Guardar Nota" color:[UIColor colorWithRed:0.16 green:0.65 blue:0.27 alpha:1.0]];
    [self.sendNoteButton addTarget:self action:@selector(sendNote) forControlEvents:UIControlEventTouchUpInside];

    self.clearButton = [self makeButtonWithTitle:@"Limpiar" color:[UIColor colorWithWhite:0.45 alpha:1.0]];
    [self.clearButton addTarget:self action:@selector(clearAll) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *row1 = [[UIStackView alloc] initWithArrangedSubviews:@[self.recordButton, self.transcribeButton]];
    row1.axis = UILayoutConstraintAxisHorizontal;
    row1.distribution = UIStackViewDistributionFillEqually;
    row1.spacing = 8.0;
    row1.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:row1];

    UIStackView *row2 = [[UIStackView alloc] initWithArrangedSubviews:@[self.copyTextButton, self.sendNoteButton, self.clearButton]];
    row2.axis = UILayoutConstraintAxisHorizontal;
    row2.distribution = UIStackViewDistributionFillEqually;
    row2.spacing = 8.0;
    row2.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:row2];

    self.modeSegment = [[UISegmentedControl alloc] initWithItems:@[@"Texto / Transcripcion", @"Lienzo Lapiz"]];
    self.modeSegment.selectedSegmentIndex = 0;
    [self.modeSegment addTarget:self action:@selector(modeChanged) forControlEvents:UIControlEventValueChanged];
    self.modeSegment.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.modeSegment];

    self.textView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.textView.font = [UIFont systemFontOfSize:16.0];
    self.textView.backgroundColor = [UIColor whiteColor];
    self.textView.layer.cornerRadius = 8.0;
    self.textView.layer.borderColor = [UIColor lightGrayColor].CGColor;
    self.textView.layer.borderWidth = 1.0;
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.textView];

    self.canvasView = [[CanvasView alloc] initWithFrame:CGRectZero];
    self.canvasView.layer.cornerRadius = 8.0;
    self.canvasView.layer.borderColor = [UIColor lightGrayColor].CGColor;
    self.canvasView.layer.borderWidth = 1.0;
    self.canvasView.clipsToBounds = YES;
    self.canvasView.hidden = YES;
    self.canvasView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.canvasView];

    NSDictionary *views = @{
        @"srv": self.serverField,
        @"sts": self.statusLabel,
        @"r1": row1,
        @"r2": row2,
        @"seg": self.modeSegment,
        @"txt": self.textView,
        @"cnv": self.canvasView
    };
    NSDictionary *metrics = @{@"p": @(pad)};
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[srv]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[sts]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[r1]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[r2]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[seg]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[txt]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-p-[cnv]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:|-p-[srv(34)]-6-[sts(20)]-8-[r1(42)]-8-[r2(38)]-8-[seg(30)]-8-[txt]-p-|" options:0 metrics:metrics views:views]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:[seg]-8-[cnv]-p-|" options:0 metrics:metrics views:views]];
}

- (UIButton *)makeButtonWithTitle:(NSString *)title color:(UIColor *)color {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
    btn.backgroundColor = color;
    btn.layer.cornerRadius = 8.0;
    return btn;
}

- (void)modeChanged {
    BOOL showCanvas = (self.modeSegment.selectedSegmentIndex == 1);
    self.textView.hidden = showCanvas;
    self.canvasView.hidden = !showCanvas;
    if (showCanvas) {
        [self.textView resignFirstResponder];
    }
}

- (NSString *)currentServerBaseURL {
    NSString *val = [self.serverField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([val hasSuffix:@"/"]) {
        val = [val substringToIndex:val.length - 1];
    }
    [[NSUserDefaults standardUserDefaults] setObject:val forKey:kServerURLKey];
    return val;
}

- (void)loadIncomingAudioURL:(NSURL *)url {
    if (!url) return;
    BOOL accessing = NO;
    if ([url respondsToSelector:@selector(startAccessingSecurityScopedResource)]) {
        accessing = [url startAccessingSecurityScopedResource];
    }
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *ext = url.pathExtension.length > 0 ? url.pathExtension : @"m4a";
    NSURL *dest = [NSURL fileURLWithPath:[docs stringByAppendingPathComponent:[NSString stringWithFormat:@"shared_audio.%@", ext]]];
    [[NSFileManager defaultManager] removeItemAtURL:dest error:nil];
    NSError *err = nil;
    [[NSFileManager defaultManager] copyItemAtURL:url toURL:dest error:&err];
    if (accessing) {
        [url stopAccessingSecurityScopedResource];
    }
    if (!err) {
        self.currentAudioURL = dest;
        self.statusLabel.text = [NSString stringWithFormat:@"Audio importado (%@). Toca Transcribir.", dest.lastPathComponent];
    } else {
        self.statusLabel.text = [NSString stringWithFormat:@"Error importando audio: %@", err.localizedDescription];
    }
}

- (void)toggleRecord {
    [self.view endEditing:YES];
    if (self.recorder.isRecording) {
        [self.recorder stop];
        [self.recordTimer invalidate];
        self.recordTimer = nil;
        [self.recordButton setTitle:@"Grabar" forState:UIControlStateNormal];
        self.statusLabel.text = [NSString stringWithFormat:@"Grabado (%lds). Toca Transcribir.", (long)self.elapsedSeconds];
        return;
    }

    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session requestRecordPermission:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!granted) {
                self.statusLabel.text = @"Permiso de microfono denegado en Ajustes.";
                return;
            }
            NSError *err = nil;
            [session setCategory:AVAudioSessionCategoryPlayAndRecord error:&err];
            [session setActive:YES error:&err];

            NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
            self.currentAudioURL = [NSURL fileURLWithPath:[docs stringByAppendingPathComponent:@"recording.m4a"]];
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
            [self.recordButton setTitle:@"Detener" forState:UIControlStateNormal];
            self.statusLabel.text = @"Grabando 00:00...";
            self.recordTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(updateRecordTimer) userInfo:nil repeats:YES];
        });
    }];
}

- (void)updateRecordTimer {
    self.elapsedSeconds++;
    NSInteger mins = self.elapsedSeconds / 60;
    NSInteger secs = self.elapsedSeconds % 60;
    self.statusLabel.text = [NSString stringWithFormat:@"Grabando %02ld:%02ld...", (long)mins, (long)secs];
}

- (void)transcribeAudio {
    [self.view endEditing:YES];
    if (!self.currentAudioURL || ![[NSFileManager defaultManager] fileExistsAtPath:self.currentAudioURL.path]) {
        self.statusLabel.text = @"Primero graba o comparte un audio.";
        return;
    }
    NSData *audioData = [NSData dataWithContentsOfURL:self.currentAudioURL];
    if (audioData.length == 0) {
        self.statusLabel.text = @"El audio esta vacio.";
        return;
    }

    NSString *urlStr = [NSString stringWithFormat:@"%@/transcribe", [self currentServerBaseURL]];
    self.statusLabel.text = @"Enviando y transcribiendo...";
    self.transcribeButton.enabled = NO;

    NSString *boundary = [NSString stringWithFormat:@"Boundary-%@", [[NSUUID UUID] UUIDString]];
    NSMutableData *body = [NSMutableData data];
    [self appendField:@"language" value:@"es" toData:body boundary:boundary];
    [self appendField:@"device_name" value:[UIDevice currentDevice].model toData:body boundary:boundary];
    [self appendField:@"note_text" value:(self.textView.text ?: @"") toData:body boundary:boundary];
    [self appendFileField:@"audio" filename:self.currentAudioURL.lastPathComponent mimeType:@"audio/m4a" data:audioData toData:body boundary:boundary];
    [body appendData:[[NSString stringWithFormat:@"--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 180.0;
    [req setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.transcribeButton.enabled = YES;
            if (error) {
                self.statusLabel.text = [NSString stringWithFormat:@"Error red: %@", error.localizedDescription];
                return;
            }
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([json[@"ok"] boolValue]) {
                NSString *txt = json[@"text"] ?: @"";
                if (self.textView.text.length > 0 && txt.length > 0) {
                    self.textView.text = [NSString stringWithFormat:@"%@\n\n%@", self.textView.text, txt];
                } else if (txt.length > 0) {
                    self.textView.text = txt;
                }
                self.modeSegment.selectedSegmentIndex = 0;
                [self modeChanged];
                self.statusLabel.text = [NSString stringWithFormat:@"Transcrito (%@s).", json[@"duration_sec"] ?: @"?"];
            } else {
                self.statusLabel.text = json[@"detail"] ?: @"Error del servidor.";
            }
        });
    }] resume];
}

- (void)sendNote {
    [self.view endEditing:YES];
    NSString *txt = self.textView.text ?: @"";
    NSData *pngData = [self.canvasView hasDrawing] ? [self.canvasView exportPNGData] : nil;
    if (txt.length == 0 && pngData.length == 0) {
        self.statusLabel.text = @"Escribe algo o dibuja en el lienzo.";
        return;
    }

    NSString *urlStr = [NSString stringWithFormat:@"%@/notes", [self currentServerBaseURL]];
    self.statusLabel.text = @"Guardando nota en PC...";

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
            if (error) {
                self.statusLabel.text = [NSString stringWithFormat:@"Error red: %@", error.localizedDescription];
                return;
            }
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            self.statusLabel.text = [json[@"ok"] boolValue] ? @"Nota guardada en el PC." : @"Error al guardar nota.";
        });
    }] resume];
}

- (void)copyText {
    [UIPasteboard generalPasteboard].string = self.textView.text ?: @"";
    self.statusLabel.text = @"Texto copiado al portapapeles.";
}

- (void)clearAll {
    self.textView.text = @"";
    [self.canvasView clearCanvas];
    self.statusLabel.text = @"Limpio.";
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
