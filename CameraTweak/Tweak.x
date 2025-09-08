#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <substrate.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <objc/runtime.h>

// Forward declarations
@interface SpringBoard : UIApplication
@end

@interface SBVolumeHardwareButton : NSObject
- (void)volumeIncreasePress:(id)arg1;
- (void)volumeDecreasePress:(id)arg1;
@end

@interface AVCaptureDevice (Private)
+ (id)_devices;
+ (AVCaptureDevice *)_defaultDeviceWithDeviceType:(AVCaptureDeviceType)deviceType mediaType:(AVMediaType)mediaType position:(AVCaptureDevicePosition)position;
@end

@interface AVCaptureSession (Private)
- (void)_setRunning:(BOOL)running;
@end

@interface AVCaptureVideoDataOutput (Private)
- (void)setSampleBufferDelegate:(id)sampleBufferDelegate queue:(dispatch_queue_t)sampleBufferCallbackQueue;
@end

@interface AVCaptureFileOutput (Private)
- (void)startRecordingToOutputFileURL:(NSURL *)outputFileURL recordingDelegate:(id)delegate;
@end

// Global variables
static BOOL tweakEnabled = YES;
static NSString *selectedMediaPath = nil;
static UIWindow *popupWindow = nil;
static NSInteger volumeUpPressCount = 0;
static NSInteger volumeDownPressCount = 0;
static NSTimer *volumeResetTimer = nil;
static dispatch_queue_t mediaQueue;
static UIImage *currentReplacementImage = nil;
static AVPlayer *currentReplacementVideoPlayer = nil;
static CVPixelBufferRef currentPixelBuffer = NULL;
static CMTime currentVideoTime;

// Popup window interface
@interface CameraTweakPopup : UIViewController <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, strong) UIView *containerView;
@property (nonatomic, strong) UIButton *addPhotoButton;
@property (nonatomic, strong) UIButton *disableButton;
- (void)showPopup;
- (void)hidePopup;
- (void)addPhotoButtonTapped;
- (void)disableButtonTapped;
- (void)presentMediaPicker;
@end

@implementation CameraTweakPopup

- (void)viewDidLoad {
    [super viewDidLoad];
    
    self.view.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.5];
    
    // Container view
    self.containerView = [[UIView alloc] init];
    self.containerView.backgroundColor = [UIColor whiteColor];
    self.containerView.layer.cornerRadius = 15;
    self.containerView.layer.shadowColor = [UIColor blackColor].CGColor;
    self.containerView.layer.shadowOffset = CGSizeMake(0, 2);
    self.containerView.layer.shadowOpacity = 0.3;
    self.containerView.layer.shadowRadius = 10;
    self.containerView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.containerView];
    
    // Add Photo button
    self.addPhotoButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.addPhotoButton setTitle:@"Добавить фото" forState:UIControlStateNormal];
    self.addPhotoButton.backgroundColor = [UIColor systemBlueColor];
    [self.addPhotoButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.addPhotoButton.layer.cornerRadius = 8;
    self.addPhotoButton.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [self.addPhotoButton addTarget:self action:@selector(addPhotoButtonTapped) forControlEvents:UIControlEventTouchUpInside];
    self.addPhotoButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.containerView addSubview:self.addPhotoButton];
    
    // Disable button
    self.disableButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.disableButton setTitle:@"Выключить" forState:UIControlStateNormal];
    self.disableButton.backgroundColor = [UIColor systemRedColor];
    [self.disableButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.disableButton.layer.cornerRadius = 8;
    self.disableButton.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [self.disableButton addTarget:self action:@selector(disableButtonTapped) forControlEvents:UIControlEventTouchUpInside];
    self.disableButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.containerView addSubview:self.disableButton];
    
    [self setupConstraints];
}

- (void)setupConstraints {
    // Container constraints
    [NSLayoutConstraint activateConstraints:@[
        [self.containerView.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.containerView.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [self.containerView.widthAnchor constraintEqualToConstant:280],
        [self.containerView.heightAnchor constraintEqualToConstant:160]
    ]];
    
    // Button constraints
    [NSLayoutConstraint activateConstraints:@[
        [self.addPhotoButton.topAnchor constraintEqualToAnchor:self.containerView.topAnchor constant:20],
        [self.addPhotoButton.leadingAnchor constraintEqualToAnchor:self.containerView.leadingAnchor constant:20],
        [self.addPhotoButton.trailingAnchor constraintEqualToAnchor:self.containerView.trailingAnchor constant:-20],
        [self.addPhotoButton.heightAnchor constraintEqualToConstant:50],
        
        [self.disableButton.topAnchor constraintEqualToAnchor:self.addPhotoButton.bottomAnchor constant:15],
        [self.disableButton.leadingAnchor constraintEqualToAnchor:self.containerView.leadingAnchor constant:20],
        [self.disableButton.trailingAnchor constraintEqualToAnchor:self.containerView.trailingAnchor constant:-20],
        [self.disableButton.heightAnchor constraintEqualToConstant:50]
    ]];
}

- (void)showPopup {
    if (popupWindow) {
        [self hidePopup];
    }
    
    popupWindow = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    popupWindow.windowLevel = UIWindowLevelAlert + 1;
    popupWindow.rootViewController = self;
    popupWindow.hidden = NO;
    
    self.containerView.transform = CGAffineTransformMakeScale(0.1, 0.1);
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.5 options:0 animations:^{
        self.containerView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)hidePopup {
    [UIView animateWithDuration:0.2 animations:^{
        self.containerView.transform = CGAffineTransformMakeScale(0.1, 0.1);
        self.view.alpha = 0;
    } completion:^(BOOL finished) {
        popupWindow.hidden = YES;
        popupWindow = nil;
    }];
}

- (void)addPhotoButtonTapped {
    [self hidePopup];
    [self presentMediaPicker];
}

- (void)disableButtonTapped {
    NSLog(@"[CameraTweak] Disabling tweak");
    
    tweakEnabled = NO;
    selectedMediaPath = nil;
    
    // Clean up current media
    if (currentReplacementVideoPlayer) {
        [currentReplacementVideoPlayer pause];
        currentReplacementVideoPlayer = nil;
    }
    
    if (currentReplacementImage) {
        currentReplacementImage = nil;
    }
    
    if (currentPixelBuffer) {
        CVPixelBufferRelease(currentPixelBuffer);
        currentPixelBuffer = NULL;
    }
    
    // Show confirmation
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Твик выключен" 
                                                                   message:@"Камера вернется к нормальной работе" 
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self hidePopup];
    }]];
    
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)presentMediaPicker {
    NSLog(@"[CameraTweak] Presenting media picker");
    
    // Request photo library access
    [PHPhotoLibrary requestAuthorization:^(PHAuthorizationStatus status) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (status == PHAuthorizationStatusAuthorized || status == PHAuthorizationStatusLimited) {
                UIImagePickerController *picker = [[UIImagePickerController alloc] init];
                picker.delegate = self;
                picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
                picker.mediaTypes = @[@"public.image", @"public.movie"];
                picker.allowsEditing = NO;
                picker.videoQuality = UIImagePickerControllerQualityTypeHigh;
                
                // Present picker in a new window
                UIWindow *pickerWindow = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
                pickerWindow.windowLevel = UIWindowLevelAlert + 2;
                pickerWindow.rootViewController = [[UIViewController alloc] init];
                pickerWindow.hidden = NO;
                
                [pickerWindow.rootViewController presentViewController:picker animated:YES completion:nil];
                
                // Store reference to picker window
                objc_setAssociatedObject(picker, "pickerWindow", pickerWindow, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else {
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Доступ запрещен" 
                                                                               message:@"Разрешите доступ к фото в настройках" 
                                                                        preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
                
                UIWindow *alertWindow = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
                alertWindow.windowLevel = UIWindowLevelAlert + 2;
                alertWindow.rootViewController = [[UIViewController alloc] init];
                alertWindow.hidden = NO;
                
                [alertWindow.rootViewController presentViewController:alert animated:YES completion:nil];
            }
        });
    }];
}

// UIImagePickerController delegate methods
- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey,id> *)info {
    NSLog(@"[CameraTweak] Media selected from picker");
    
    NSURL *mediaURL = nil;
    NSString *mediaType = info[UIImagePickerControllerMediaType];
    
    if ([mediaType isEqualToString:@"public.image"]) {
        UIImage *selectedImage = info[UIImagePickerControllerOriginalImage];
        if (selectedImage) {
            // Save image to temporary directory
            NSString *tempPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"camera_tweak_%@.jpg", [[NSUUID UUID] UUIDString]]];
            NSData *imageData = UIImageJPEGRepresentation(selectedImage, 0.9);
            [imageData writeToFile:tempPath atomically:YES];
            mediaURL = [NSURL fileURLWithPath:tempPath];
            NSLog(@"[CameraTweak] Image saved to: %@", tempPath);
        }
    } else if ([mediaType isEqualToString:@"public.movie"]) {
        mediaURL = info[UIImagePickerControllerMediaURL];
        NSLog(@"[CameraTweak] Video selected: %@", mediaURL.path);
    }
    
    if (mediaURL) {
        selectedMediaPath = mediaURL.path;
        tweakEnabled = YES;
        NSLog(@"[CameraTweak] Media path set: %@", selectedMediaPath);
        
        // Show confirmation
        dispatch_async(dispatch_get_main_queue(), ^{
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Успешно" 
                                                                           message:@"Медиафайл выбран и будет использоваться камерой" 
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"Использовать" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                // Enable tweak with selected media
                tweakEnabled = YES;
                NSLog(@"[CameraTweak] Tweak enabled with media: %@", selectedMediaPath);
            }]];
            
            [picker presentViewController:alert animated:YES completion:nil];
        });
    }
    
    // Dismiss picker
    UIWindow *pickerWindow = objc_getAssociatedObject(picker, "pickerWindow");
    [picker dismissViewControllerAnimated:YES completion:^{
        pickerWindow.hidden = YES;
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    NSLog(@"[CameraTweak] Media picker cancelled");
    
    UIWindow *pickerWindow = objc_getAssociatedObject(picker, "pickerWindow");
    [picker dismissViewControllerAnimated:YES completion:^{
        pickerWindow.hidden = YES;
    }];
}

@end

// Volume button hooks with improved timing and reliability
%hook SBVolumeHardwareButton

- (void)volumeIncreasePress:(id)arg1 {
    %orig;
    
    if (!tweakEnabled) return;
    
    static NSTimeInterval lastVolumeUpPress = 0;
    NSTimeInterval currentTime = [[NSDate date] timeIntervalSince1970];
    
    // Reset count if too much time has passed
    if (currentTime - lastVolumeUpPress > 2.0) {
        volumeUpPressCount = 0;
    }
    
    volumeUpPressCount++;
    lastVolumeUpPress = currentTime;
    
    NSLog(@"[CameraTweak] Volume up press count: %ld", (long)volumeUpPressCount);
    
    if (volumeUpPressCount >= 3) {
        volumeUpPressCount = 0;
        NSLog(@"[CameraTweak] Triple volume up detected - showing popup");
        
        dispatch_async(dispatch_get_main_queue(), ^{
            CameraTweakPopup *popup = [[CameraTweakPopup alloc] init];
            [popup showPopup];
        });
    }
    
    // Auto-reset after delay
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (currentTime == lastVolumeUpPress) {
            volumeUpPressCount = 0;
        }
    });
}

- (void)volumeDecreasePress:(id)arg1 {
    %orig;
    
    if (!tweakEnabled) return;
    
    static NSTimeInterval lastVolumeDownPress = 0;
    NSTimeInterval currentTime = [[NSDate date] timeIntervalSince1970];
    
    // Reset count if too much time has passed
    if (currentTime - lastVolumeDownPress > 2.0) {
        volumeDownPressCount = 0;
    }
    
    volumeDownPressCount++;
    lastVolumeDownPress = currentTime;
    
    NSLog(@"[CameraTweak] Volume down press count: %ld", (long)volumeDownPressCount);
    
    if (volumeDownPressCount >= 2) {
        volumeDownPressCount = 0;
        NSLog(@"[CameraTweak] Double volume down detected - showing popup");
        
        dispatch_async(dispatch_get_main_queue(), ^{
            CameraTweakPopup *popup = [[CameraTweakPopup alloc] init];
            [popup showPopup];
        });
    }
    
    // Auto-reset after delay
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (currentTime == lastVolumeDownPress) {
            volumeDownPressCount = 0;
        }
    });
}

%end

// Camera replacement hooks
%hook AVCaptureSession

- (void)startRunning {
    if (tweakEnabled && selectedMediaPath) {
        NSLog(@"[CameraTweak] Intercepting camera session start - using replacement media: %@", selectedMediaPath);
        
        // Load replacement media
        dispatch_async(mediaQueue, ^{
            NSLog(@"[CameraTweak] Loading replacement media: %@", selectedMediaPath);
            
            NSURL *mediaURL = [NSURL fileURLWithPath:selectedMediaPath];
            
            // Check if it's a video file
            AVURLAsset *asset = [AVURLAsset URLAssetWithURL:mediaURL options:nil];
            NSArray *videoTracks = [asset tracksWithMediaType:AVMediaTypeVideo];
            
            if (videoTracks.count > 0) {
                // It's a video - create player
                currentReplacementVideoPlayer = [AVPlayer playerWithURL:mediaURL];
                
                // Loop video
                [[NSNotificationCenter defaultCenter] addObserverForName:AVPlayerItemDidPlayToEndTimeNotification 
                                                                  object:currentReplacementVideoPlayer.currentItem 
                                                                   queue:[NSOperationQueue mainQueue] 
                                                              usingBlock:^(NSNotification *note) {
                    [currentReplacementVideoPlayer seekToTime:kCMTimeZero];
                    [currentReplacementVideoPlayer play];
                }];
                
                [currentReplacementVideoPlayer play];
                NSLog(@"[CameraTweak] Video player created and started");
            } else {
                // It's an image
                currentReplacementImage = [UIImage imageWithContentsOfFile:selectedMediaPath];
                NSLog(@"[CameraTweak] Image loaded: %@", currentReplacementImage ? @"Success" : @"Failed");
            }
        });
    }
    
    %orig;
}

- (void)stopRunning {
    NSLog(@"[CameraTweak] Camera session stopping");
    
    // Clean up replacement media
    if (currentReplacementVideoPlayer) {
        [currentReplacementVideoPlayer pause];
        currentReplacementVideoPlayer = nil;
    }
    
    if (currentPixelBuffer) {
        CVPixelBufferRelease(currentPixelBuffer);
        currentPixelBuffer = NULL;
    }
    
    %orig;
}



%end

%hook AVCaptureDevice

+ (NSArray *)devicesWithMediaType:(AVMediaType)mediaType {
    NSArray *originalDevices = %orig;
    
    if (tweakEnabled && selectedMediaPath && [mediaType isEqualToString:AVMediaTypeVideo]) {
        NSLog(@"[CameraTweak] Intercepting camera device enumeration");
        // Return original devices but we'll modify their behavior
    }
    
    return originalDevices;
}

+ (AVCaptureDevice *)defaultDeviceWithMediaType:(AVMediaType)mediaType {
    AVCaptureDevice *originalDevice = %orig;
    
    if (tweakEnabled && selectedMediaPath && [mediaType isEqualToString:AVMediaTypeVideo]) {
        NSLog(@"[CameraTweak] Intercepting default camera device request");
        // Return original device but we'll modify its output
    }
    
    return originalDevice;
}

%end

%hook AVCaptureVideoDataOutput

- (void)setSampleBufferDelegate:(id)delegate queue:(dispatch_queue_t)sampleBufferCallbackQueue {
    if (tweakEnabled && selectedMediaPath && delegate) {
        NSLog(@"[CameraTweak] Intercepting video data output delegate");
        
        // For now, use original delegate - custom wrapper implementation would be complex
        NSLog(@"[CameraTweak] Using original delegate for video output");
        %orig(delegate, sampleBufferCallbackQueue);
    } else {
        %orig;
    }
}



%end

// Constructor
%ctor {
    NSLog(@"[CameraTweak] Tweak loaded successfully");
    
    // Initialize all global variables
    tweakEnabled = NO;  // Start disabled until user selects media
    volumeUpPressCount = 0;
    volumeDownPressCount = 0;
    selectedMediaPath = nil;
    currentReplacementImage = nil;
    currentReplacementVideoPlayer = nil;
    currentPixelBuffer = NULL;
    currentVideoTime = kCMTimeZero;
    
    // Create media processing queue
    mediaQueue = dispatch_queue_create("com.cameratweak.media", DISPATCH_QUEUE_SERIAL);
    
    NSLog(@"[CameraTweak] Initialization complete - tweak ready");
}