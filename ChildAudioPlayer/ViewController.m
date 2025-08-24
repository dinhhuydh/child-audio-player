#import "ViewController.h"
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <MediaPlayer/MediaPlayer.h>
#import <Security/Security.h>
#if __has_include(<MobileCoreServices/MobileCoreServices.h>)
#import <MobileCoreServices/MobileCoreServices.h>
#endif

@interface AudioItem : NSObject
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, strong) NSData *bookmarkData;
@end

@implementation AudioItem
@end

@interface ViewController () <UITableViewDelegate, UITableViewDataSource, UIDocumentPickerDelegate, AVAudioPlayerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableArray<AudioItem *> *items;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, strong) UIToolbar *toolbar;
@property (nonatomic, strong) UIBarButtonItem *playPauseButton;
@property (nonatomic, strong) UIBarButtonItem *back5Button;
@property (nonatomic, strong) UIBarButtonItem *forward5Button;
@property (nonatomic, strong) UIBarButtonItem *prevTrackButton;
@property (nonatomic, strong) UIBarButtonItem *nextTrackButton;
@property (nonatomic, strong) UIBarButtonItem *addFilesButton;
@property (nonatomic, strong) UIBarButtonItem *addFolderButton;
@property (nonatomic, strong) UIBarButtonItem *removeButton;
@property (nonatomic, strong) UISegmentedControl *speedControl;
@property (nonatomic) NSInteger currentIndex;
@property (nonatomic, strong) UIBarButtonItem *repeatButton;
@property (nonatomic, strong) UIBarButtonItem *shuffleButton;
@property (nonatomic, assign) BOOL shuffleEnabled;
// 0 = off, 1 = all, 2 = one
@property (nonatomic, assign) NSInteger repeatMode;
@property (nonatomic, strong) NSTimer *progressTimer;
@property (nonatomic, strong) UIBarButtonItem *timerButton;
@property (nonatomic, strong) NSTimer *sleepTimer;
@property (nonatomic, strong) NSDate *sleepEndDate;
@property (nonatomic, assign) BOOL sleepLocked;
@property (nonatomic, assign) BOOL autoResumeEnabled;
@property (nonatomic, strong) UIBarButtonItem *autoResumeButton;
@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Audio Player";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.items = [NSMutableArray array];
    self.currentIndex = NSNotFound;
    self.repeatMode = 0;
    self.shuffleEnabled = NO;
    self.sleepLocked = NO;
    self.autoResumeEnabled = [[NSUserDefaults standardUserDefaults] boolForKey:@"cap_autoResume"];

    [self setupTableView];
    [self setupToolbar];
    [self setupSpeedControl];

    [self loadItemsFromDisk];
    [self restorePlaybackState];
    [self restoreSleepTimerIfAny];
}

- (void)setupTableView {
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    [self.view addSubview:self.tableView];
}

- (void)setupToolbar {
    self.toolbar = [[UIToolbar alloc] init];
    self.toolbar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.toolbar];

    self.playPauseButton = [self largeBarButtonWithTitle:@"Play" action:@selector(togglePlayPause)];
    self.back5Button = [self largeBarButtonWithTitle:@"-5s" action:@selector(back5)];
    self.forward5Button = [self largeBarButtonWithTitle:@"+5s" action:@selector(forward5)];
    self.prevTrackButton = [self largeBarButtonWithTitle:@"Prev" action:@selector(prevTrack)];
    self.nextTrackButton = [self largeBarButtonWithTitle:@"Next" action:@selector(nextTrack)];
    self.repeatButton = [self largeBarButtonWithTitle:@"RptOff" color:[UIColor systemPurpleColor] action:@selector(toggleRepeat)];
    self.shuffleButton = [self largeBarButtonWithTitle:@"Shuffle" color:[UIColor systemTealColor] action:@selector(toggleShuffle)];
    self.timerButton = [self largeBarButtonWithTitle:@"Timer" color:[UIColor systemPinkColor] action:@selector(showTimerOptions)];
    self.autoResumeButton = [self largeBarButtonWithTitle:(self.autoResumeEnabled?@"Auto✓":@"Auto▶︎") color:[UIColor systemIndigoColor] action:@selector(toggleAutoResume)];
    self.addFilesButton = [self largeBarButtonWithTitle:@"Add" action:@selector(addFiles)];
    self.addFolderButton = [self largeBarButtonWithTitle:@"Folder" action:@selector(addFolder)];
    self.removeButton = [self largeBarButtonWithTitle:@"Trash" action:@selector(removeSelected)];

    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    self.toolbar.items = @[self.addFilesButton, self.addFolderButton, self.timerButton, self.autoResumeButton, self.shuffleButton, self.repeatButton, flex, self.prevTrackButton, self.back5Button, self.playPauseButton, self.forward5Button, self.nextTrackButton, flex, self.removeButton];
    self.navigationItem.rightBarButtonItem = self.editButtonItem;
}

- (void)setupSpeedControl {
    self.speedControl = [[UISegmentedControl alloc] initWithItems:@[@"0.5x", @"0.75x", @"1.0x", @"1.25x"]];
    self.speedControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedControl.selectedSegmentIndex = 2; // 1.0x
    [self.speedControl addTarget:self action:@selector(speedChanged:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.speedControl];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UILayoutGuide *guide = self.view.safeAreaLayoutGuide;

    // Autolayout using frames for simplicity
    CGFloat toolbarHeight = 44.0;
    CGFloat speedHeight = 36.0;
    CGFloat width = self.view.bounds.size.width;
    CGFloat top = guide.layoutFrame.origin.y;
    CGFloat bottom = CGRectGetMaxY(guide.layoutFrame);
    self.toolbar.frame = CGRectMake(0, bottom - toolbarHeight, width, toolbarHeight);
    self.speedControl.frame = CGRectMake(16, bottom - toolbarHeight - 8 - speedHeight, width - 32, speedHeight);
    CGFloat tableBottom = CGRectGetMinY(self.speedControl.frame) - 8.0;
    self.tableView.frame = CGRectMake(0, top, width, tableBottom - top);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self configureRemoteCommands];
    [[UIApplication sharedApplication] beginReceivingRemoteControlEvents];
    [self becomeFirstResponder];
}

- (BOOL)canBecomeFirstResponder { return YES; }

#pragma mark - Table View

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"cell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
    }
    AudioItem *item = self.items[indexPath.row];
    cell.textLabel.text = item.displayName ?: item.url.lastPathComponent;
    cell.detailTextLabel.text = item.url.path;
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self playItemAtIndex:indexPath.row];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [self.items removeObjectAtIndex:indexPath.row];
        [self.tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
}

#pragma mark - Actions

- (void)togglePlayPause {
    if (self.sleepLocked) { [self promptForPasscodeUnlockWithCompletion:nil]; return; }
    if (self.player.isPlaying) {
        [self.player pause];
        self.playPauseButton = [self largeBarButtonWithTitle:@"Play" color:[UIColor systemGreenColor] action:@selector(togglePlayPause)];
    } else {
        if (!self.player && self.items.count > 0) {
            NSInteger idx = (self.currentIndex == NSNotFound) ? 0 : self.currentIndex;
            [self playItemAtIndex:idx];
        } else {
            [self.player play];
        }
        self.playPauseButton = [self largeBarButtonWithTitle:@"Pause" color:[UIColor systemGreenColor] action:@selector(togglePlayPause)];
    }
    [self updateToolbarItems];
    [self updateNowPlayingInfo];
    [self scheduleProgressTimerIfNeeded];
    [self savePlaybackState];
}

- (void)back5 {
    if (!self.player) return;
    [self hapticTap];
    NSTimeInterval t = MAX(0, self.player.currentTime - 5.0);
    self.player.currentTime = t;
}

- (void)forward5 {
    if (!self.player) return;
    [self hapticTap];
    NSTimeInterval t = MIN(self.player.duration, self.player.currentTime + 5.0);
    self.player.currentTime = t;
    [self updateNowPlayingInfo];
}

- (void)removeSelected {
    NSIndexPath *indexPath = [self.tableView indexPathForSelectedRow];
    if (!indexPath) return;
    [self.items removeObjectAtIndex:indexPath.row];
    [self.tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    [self saveItemsToDisk];
}

- (void)addFiles {
    if (@available(iOS 14.0, *)) {
        UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeAudio] asCopy:NO];
        picker.allowsMultipleSelection = YES;
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        NSArray<NSString *> *utis = @[(NSString *)kUTTypeAudio];
        UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:utis inMode:UIDocumentPickerModeOpen];
        picker.allowsMultipleSelection = YES;
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
#pragma clang diagnostic pop
    }
}

- (void)addFolder {
    if (@available(iOS 14.0, *)) {
        UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
        picker.allowsMultipleSelection = NO;
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    } else {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Not Supported" message:@"Folder picking requires iOS 14+" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

- (void)speedChanged:(UISegmentedControl *)seg {
    CGFloat rates[] = {0.5, 0.75, 1.0, 1.25};
    NSUInteger idx = seg.selectedSegmentIndex;
    CGFloat rate = (idx < 4) ? rates[idx] : 1.0;
    if (self.player) {
        self.player.enableRate = YES;
        self.player.rate = rate;
        if (self.player.isPlaying == NO) {
            [self.player play];
        }
    }
    [self updateNowPlayingInfo];
}

#pragma mark - Playback

- (void)playItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= self.items.count) return;
    if (![self createPlayerForIndex:index]) return;
    [self.player play];
    self.currentIndex = index;
    self.playPauseButton = [self largeBarButtonWithTitle:@"Pause" color:[UIColor systemGreenColor] action:@selector(togglePlayPause)];
    [self updateToolbarItems];
    [self updateNowPlayingInfo];
    [self scheduleProgressTimerIfNeeded];
    [self savePlaybackState];
}

- (BOOL)createPlayerForIndex:(NSInteger)index {
    AudioItem *item = self.items[index];
    NSError *error = nil;
    if (item.url.isFileURL == NO) return NO;
    self.player = [[AVAudioPlayer alloc] initWithContentsOfURL:item.url error:&error];
    if (error || !self.player) {
        NSLog(@"Player init error: %@", error);
        return NO;
    }
    self.player.delegate = self;
    self.player.enableRate = YES;
    CGFloat rates[] = {0.5, 0.75, 1.0, 1.25};
    self.player.rate = rates[self.speedControl.selectedSegmentIndex];
    [self.player prepareToPlay];
    self.currentIndex = index;
    return YES;
}

#pragma mark - Document Picker

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    for (NSURL *url in urls) {
        BOOL accessing = [url startAccessingSecurityScopedResource];
        [self addURL:url];
        if (accessing) { [url stopAccessingSecurityScopedResource]; }
    }
    [self.tableView reloadData];
    [self saveItemsToDisk];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    // No-op
}

- (void)addURL:(NSURL *)url {
    BOOL isDir = NO;
    [[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&isDir];
    if (isDir) {
        // Enumerate folder for audio files
        NSDirectoryEnumerator *enumerator = [[NSFileManager defaultManager] enumeratorAtURL:url includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles errorHandler:nil];
        for (NSURL *fileURL in enumerator) {
            if ([self isSupportedAudio:fileURL]) {
                [self appendItemWithURL:fileURL];
            }
        }
    } else {
        if ([self isSupportedAudio:url]) {
            [self appendItemWithURL:url];
        }
    }
}

- (BOOL)isSupportedAudio:(NSURL *)url {
    NSString *ext = url.pathExtension.lowercaseString;
    return [@[@"mp3", @"m4a", @"aac", @"wav", @"caf"] containsObject:ext];
}

- (void)appendItemWithURL:(NSURL *)url {
    AudioItem *item = [AudioItem new];
    item.url = url;
    item.displayName = url.lastPathComponent;
    NSError *error = nil;
    item.bookmarkData = [url bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:&error];
    if (error) {
        NSLog(@"Bookmark error: %@", error);
    }
    [self.items addObject:item];
}

#pragma mark - Next/Prev

- (void)nextTrack {
    if (self.sleepLocked) { [self promptForPasscodeUnlockWithCompletion:nil]; return; }
    if (self.items.count == 0) return;
    [self hapticTap];
    NSInteger next = [self nextIndexFrom:self.currentIndex];
    if (next == NSNotFound) return;
    [self playItemAtIndex:next];
}

- (void)prevTrack {
    if (self.sleepLocked) { [self promptForPasscodeUnlockWithCompletion:nil]; return; }
    if (self.items.count == 0) return;
    [self hapticTap];
    NSInteger prev = [self previousIndexFrom:self.currentIndex];
    if (prev == NSNotFound) return;
    [self playItemAtIndex:prev];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    // Auto-advance
    NSInteger next = [self nextIndexFrom:self.currentIndex];
    if (next != NSNotFound) {
        [self playItemAtIndex:next];
    } else {
        // Reached end with repeat off
        self.playPauseButton = [self largeBarButtonWithTitle:@"Play" action:@selector(togglePlayPause)];
        [self updateToolbarItems];
        [self updateNowPlayingInfo];
    }
}

- (NSInteger)nextIndexFrom:(NSInteger)idx {
    if (self.items.count == 0) return NSNotFound;
    if (self.repeatMode == 2) { // repeat one
        return idx == NSNotFound ? 0 : idx;
    }
    if (self.shuffleEnabled) {
        if (self.items.count == 1) return idx;
        NSInteger r;
        do { r = arc4random_uniform((uint32_t)self.items.count); } while (r == idx);
        return r;
    }
    NSInteger next = (idx == NSNotFound) ? 0 : idx + 1;
    if (next >= self.items.count) {
        return (self.repeatMode == 1) ? 0 : NSNotFound; // repeat all wraps
    }
    return next;
}

- (NSInteger)previousIndexFrom:(NSInteger)idx {
    if (self.items.count == 0) return NSNotFound;
    if (self.repeatMode == 2) return idx; // repeat one
    if (self.shuffleEnabled) {
        if (self.items.count == 1) return idx;
        NSInteger r;
        do { r = arc4random_uniform((uint32_t)self.items.count); } while (r == idx);
        return r;
    }
    NSInteger prev = (idx == NSNotFound) ? 0 : idx - 1;
    if (prev < 0) {
        return (self.repeatMode == 1) ? (self.items.count - 1) : NSNotFound;
    }
    return prev;
}

#pragma mark - Reorder support

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath { return YES; }
- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath toIndexPath:(NSIndexPath *)destinationIndexPath {
    if (sourceIndexPath.row == destinationIndexPath.row) return;
    AudioItem *item = self.items[sourceIndexPath.row];
    [self.items removeObjectAtIndex:sourceIndexPath.row];
    [self.items insertObject:item atIndex:destinationIndexPath.row];
    [self saveItemsToDisk];
}

#pragma mark - Toolbar helpers

- (UIBarButtonItem *)largeBarButtonWithTitle:(NSString *)title action:(SEL)action { return [self largeBarButtonWithTitle:title color:nil action:action]; }
- (UIBarButtonItem *)largeBarButtonWithTitle:(NSString *)title color:(UIColor *)color action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:26.0];
    btn.contentEdgeInsets = UIEdgeInsetsMake(8, 14, 8, 14);
    if (color) { [btn setTitleColor:color forState:UIControlStateNormal]; }
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [btn sizeToFit];
    return [[UIBarButtonItem alloc] initWithCustomView:btn];
}

- (void)updateToolbarItems {
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    [self.toolbar setItems:@[self.addFilesButton, self.addFolderButton, self.timerButton, self.autoResumeButton, self.shuffleButton, self.repeatButton, flex, self.prevTrackButton, self.back5Button, self.playPauseButton, self.forward5Button, self.nextTrackButton, flex, self.removeButton] animated:YES];
}

#pragma mark - Persistence

- (NSURL *)itemsFileURL {
    NSArray<NSURL *> *dirs = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask];
    NSURL *dir = dirs.firstObject;
    dir = [dir URLByAppendingPathComponent:@"ChildAudioPlayer" isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir URLByAppendingPathComponent:@"bookmarks.plist"];
}

- (void)saveItemsToDisk {
    NSMutableArray *array = [NSMutableArray arrayWithCapacity:self.items.count];
    for (AudioItem *item in self.items) {
        if (!item.bookmarkData && item.url) {
            NSError *error = nil;
            item.bookmarkData = [item.url bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:&error];
            if (error) NSLog(@"Bookmark create error: %@", error);
        }
        NSMutableDictionary *dict = [NSMutableDictionary dictionary];
        if (item.bookmarkData) dict[@"bookmark"] = item.bookmarkData;
        if (item.displayName) dict[@"name"] = item.displayName;
        [array addObject:dict];
    }
    NSURL *fileURL = [self.itemsFileURL copy];
    BOOL ok = [array writeToURL:fileURL atomically:YES];
    if (!ok) NSLog(@"Failed to write bookmarks");
}

- (void)loadItemsFromDisk {
    NSURL *fileURL = [self.itemsFileURL copy];
    NSArray *array = [NSArray arrayWithContentsOfURL:fileURL];
    if (![array isKindOfClass:[NSArray class]]) return;
    for (NSDictionary *dict in array) {
        NSData *data = dict[@"bookmark"];
        if (![data isKindOfClass:[NSData class]]) continue;
        BOOL stale = NO; NSError *error = nil;
        NSURL *url = [NSURL URLByResolvingBookmarkData:data options:0 relativeToURL:nil bookmarkDataIsStale:&stale error:&error];
        if (error || !url) { NSLog(@"Resolve bookmark error: %@", error); continue; }
        AudioItem *item = [AudioItem new];
        item.url = url;
        item.bookmarkData = data;
        item.displayName = dict[@"name"] ?: url.lastPathComponent;
        [self.items addObject:item];
    }
    [self.tableView reloadData];
}

#pragma mark - Sleep Timer & Passcode

- (void)showTimerOptions {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Sleep Timer" message:@"Select a duration" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    void (^startWithMinutes)(NSInteger) = ^(NSInteger minutes){ [weakSelf startSleepTimerWithMinutes:minutes]; };
    [sheet addAction:[UIAlertAction actionWithTitle:@"15 minutes" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){ startWithMinutes(15); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"30 minutes" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){ startWithMinutes(30); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"60 minutes" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){ startWithMinutes(60); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Custom…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){ [weakSelf showTimerCustomEntry]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentAlertControllerOnMain:sheet];
}

- (void)showTimerCustomEntry {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *storedPIN = [self keychainGetPasscode];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Sleep Timer" message:(storedPIN?@"Enter minutes and parent passcode":@"Enter minutes and set a parent passcode") preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull tf) {
        tf.placeholder = @"Minutes";
        tf.keyboardType = UIKeyboardTypeNumberPad;
    }];
    if (storedPIN) {
        [ac addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull tf) {
            tf.placeholder = @"Parent Passcode";
            tf.secureTextEntry = YES;
            tf.keyboardType = UIKeyboardTypeNumberPad;
        }];
    } else {
        [ac addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull tf) {
            tf.placeholder = @"Create Passcode";
            tf.secureTextEntry = YES;
            tf.keyboardType = UIKeyboardTypeNumberPad;
        }];
        [ac addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull tf) {
            tf.placeholder = @"Confirm Passcode";
            tf.secureTextEntry = YES;
            tf.keyboardType = UIKeyboardTypeNumberPad;
        }];
    }
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Start" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSArray<UITextField *> *tfs = ac.textFields;
        NSInteger minutes = tfs.firstObject.text.integerValue;
        if (minutes <= 0) { return; }
        if (storedPIN) {
            NSString *pin = (tfs.count>1)?tfs[1].text:@"";
            if (![pin isEqualToString:storedPIN]) { return; }
        } else {
            if (tfs.count < 3) return;
            NSString *pin1 = tfs[1].text ?: @"";
            NSString *pin2 = tfs[2].text ?: @"";
            if (pin1.length == 0 || ![pin1 isEqualToString:pin2]) { return; }
            [weakSelf keychainSetPasscode:pin1];
        }
        [weakSelf startSleepTimerWithMinutes:minutes];
    }]];
    [self presentAlertControllerOnMain:ac];
}

- (void)startSleepTimerWithMinutes:(NSInteger)minutes {
    if (minutes <= 0) return;
    NSString *storedPIN = [self keychainGetPasscode];
    if (storedPIN.length > 0) {
        // Ask for PIN to authorize timer change
        UIAlertController *pin = [UIAlertController alertControllerWithTitle:@"Parent Passcode" message:@"Enter passcode to start timer" preferredStyle:UIAlertControllerStyleAlert];
        [pin addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull tf) { tf.secureTextEntry = YES; tf.keyboardType = UIKeyboardTypeNumberPad; }];
        __weak typeof(self) weakSelf = self;
        [pin addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [pin addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            NSString *v = pin.textFields.firstObject.text ?: @"";
            if (![v isEqualToString:storedPIN]) return;
            weakSelf.sleepEndDate = [NSDate dateWithTimeIntervalSinceNow:minutes * 60.0];
            weakSelf.sleepLocked = NO;
            [weakSelf scheduleSleepTimer];
            [weakSelf persistSleepTimerState];
            [weakSelf updateTimerButtonTitle];
        }]];
        [self presentAlertControllerOnMain:pin];
    } else {
        // No PIN; require creation first via custom entry
        [self showTimerCustomEntry];
    }
}

- (void)scheduleSleepTimer {
    [self.sleepTimer invalidate];
    if (!self.sleepEndDate) return;
    NSTimeInterval interval = [self.sleepEndDate timeIntervalSinceNow];
    if (interval <= 0) { [self sleepTimerFired]; return; }
    self.sleepTimer = [NSTimer scheduledTimerWithTimeInterval:interval target:self selector:@selector(sleepTimerFired) userInfo:nil repeats:NO];
}

- (void)sleepTimerFired {
    self.sleepLocked = YES;
    self.sleepEndDate = nil;
    [self.sleepTimer invalidate];
    [self.player pause];
    self.playPauseButton = [self largeBarButtonWithTitle:@"Play" color:[UIColor systemGreenColor] action:@selector(togglePlayPause)];
    [self updateToolbarItems];
    [self updateNowPlayingInfo];
    [self persistSleepTimerState];
    [self promptForPasscodeUnlockWithCompletion:nil];
}

- (void)promptForPasscodeUnlockWithCompletion:(void (^)(BOOL unlocked))completion {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *storedPIN = [self keychainGetPasscode] ?: @"";
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Time's up" message:@"Enter parent passcode to continue" preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull tf) {
        tf.placeholder = @"Parent Passcode";
        tf.secureTextEntry = YES;
        tf.keyboardType = UIKeyboardTypeNumberPad;
    }];
    __weak typeof(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
        if (completion) completion(NO);
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Unlock" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *pin = ac.textFields.firstObject.text ?: @"";
        if ([pin isEqualToString:storedPIN] && storedPIN.length > 0) {
            weakSelf.sleepLocked = NO;
            [weakSelf persistSleepTimerState];
            if (weakSelf.autoResumeEnabled) {
                if (!weakSelf.player && weakSelf.items.count>0) {
                    [weakSelf playItemAtIndex:(weakSelf.currentIndex==NSNotFound?0:weakSelf.currentIndex)];
                } else {
                    [weakSelf.player play];
                }
            }
            if (completion) completion(YES);
        } else {
            if (completion) completion(NO);
        }
    }]];
    [self presentAlertControllerOnMain:ac];
}

- (void)persistSleepTimerState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:self.sleepLocked forKey:@"cap_sleepLocked"];
    if (self.sleepEndDate) {
        [ud setObject:self.sleepEndDate forKey:@"cap_sleepEndDate"]; // NSDate is plist-serializable
    } else {
        [ud removeObjectForKey:@"cap_sleepEndDate"];
    }
    [ud synchronize];
}

- (void)restoreSleepTimerIfAny {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    self.sleepLocked = [ud boolForKey:@"cap_sleepLocked"];
    NSDate *end = [ud objectForKey:@"cap_sleepEndDate"];
    if ([end isKindOfClass:[NSDate class]]) {
        self.sleepEndDate = end;
        [self scheduleSleepTimer];
    } else if (self.sleepLocked) {
        // remain locked
    }
    [self updateTimerButtonTitle];
}

- (void)presentAlertControllerOnMain:(UIAlertController *)ac {
    if ([NSThread isMainThread]) {
        [self presentViewController:ac animated:YES completion:nil];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{ [self presentViewController:ac animated:YES completion:nil]; });
    }
}

- (void)updateTimerButtonTitle {
    if (!self.timerButton) return;
    NSString *base = @"Timer";
    if (self.sleepEndDate) {
        NSTimeInterval remain = [self.sleepEndDate timeIntervalSinceNow];
        if (remain > 0) {
            NSInteger mins = (NSInteger)ceil(remain / 60.0);
            base = [NSString stringWithFormat:@"Timer %ldm", (long)mins];
        }
    }
    UIButton *btn = (UIButton *)self.timerButton.customView;
    if ([btn isKindOfClass:[UIButton class]]) {
        [btn setTitle:base forState:UIControlStateNormal];
        [btn sizeToFit];
    }
}

#pragma mark - Auto-resume toggle

- (void)toggleAutoResume {
    self.autoResumeEnabled = !self.autoResumeEnabled;
    [[NSUserDefaults standardUserDefaults] setBool:self.autoResumeEnabled forKey:@"cap_autoResume"];
    self.autoResumeButton = [self largeBarButtonWithTitle:(self.autoResumeEnabled?@"Auto✓":@"Auto▶︎") color:[UIColor systemIndigoColor] action:@selector(toggleAutoResume)];
    [self updateToolbarItems];
}

#pragma mark - Keychain helpers

- (NSString *)keychainService { return @"com.example.ChildAudioPlayer"; }
- (NSString *)keychainAccount { return @"parentPIN"; }

- (NSString *)keychainGetPasscode {
    NSDictionary *query = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                             (__bridge id)kSecAttrService: [self keychainService],
                             (__bridge id)kSecAttrAccount: [self keychainAccount],
                             (__bridge id)kSecReturnData: @YES};
    CFTypeRef dataRef = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &dataRef);
    if (status == errSecSuccess && dataRef) {
        NSData *data = (__bridge_transfer NSData *)dataRef;
        NSString *pin = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        return pin;
    }
    return nil;
}

- (void)keychainSetPasscode:(NSString *)pin {
    NSData *data = [pin dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *query = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                             (__bridge id)kSecAttrService: [self keychainService],
                             (__bridge id)kSecAttrAccount: [self keychainAccount]};
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, NULL);
    if (status == errSecSuccess) {
        NSDictionary *attrs = @{(__bridge id)kSecValueData: data};
        SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)attrs);
    } else {
        NSMutableDictionary *add = [query mutableCopy];
        add[(__bridge id)kSecValueData] = data;
        SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    }
}

- (void)keychainDeletePasscode {
    NSDictionary *query = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                             (__bridge id)kSecAttrService: [self keychainService],
                             (__bridge id)kSecAttrAccount: [self keychainAccount]};
    SecItemDelete((__bridge CFDictionaryRef)query);
}

#pragma mark - Haptics

- (void)hapticTap {
    if (@available(iOS 10.0, *)) {
        UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [gen impactOccurred];
    }
}

- (void)toggleRepeat {
    self.repeatMode = (self.repeatMode + 1) % 3; // off -> all -> one
    NSString *title = @"RptOff";
    if (self.repeatMode == 1) title = @"RptAll";
    else if (self.repeatMode == 2) title = @"Rpt1";
    self.repeatButton = [self largeBarButtonWithTitle:title color:[UIColor systemPurpleColor] action:@selector(toggleRepeat)];
    [self updateToolbarItems];
    [self savePlaybackState];
}

- (void)toggleShuffle {
    self.shuffleEnabled = !self.shuffleEnabled;
    NSString *title = self.shuffleEnabled ? @"Shuffle✓" : @"Shuffle";
    self.shuffleButton = [self largeBarButtonWithTitle:title color:[UIColor systemTealColor] action:@selector(toggleShuffle)];
    [self updateToolbarItems];
    [self savePlaybackState];
}

#pragma mark - Now Playing + Remote Commands

- (void)configureRemoteCommands {
    MPRemoteCommandCenter *center = [MPRemoteCommandCenter sharedCommandCenter];
    __weak typeof(self) weakSelf = self;
    [center.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        [weakSelf remotePlay]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        [weakSelf remotePause]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        [weakSelf nextTrack]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    [center.previousTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        [weakSelf prevTrack]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    center.skipForwardCommand.preferredIntervals = @[@5];
    [center.skipForwardCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        [weakSelf forward5]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    center.skipBackwardCommand.preferredIntervals = @[@5];
    [center.skipBackwardCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent * _Nonnull event) {
        [weakSelf back5]; return MPRemoteCommandHandlerStatusSuccess;
    }];
}

- (void)updateNowPlayingInfo {
    if (self.currentIndex == NSNotFound || self.currentIndex >= self.items.count || !self.player) { return; }
    AudioItem *item = self.items[self.currentIndex];
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = item.displayName ?: item.url.lastPathComponent;
    info[MPMediaItemPropertyArtist] = @"";
    info[MPMediaItemPropertyPlaybackDuration] = @(self.player.duration);
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(self.player.currentTime);
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(self.player.isPlaying ? self.player.rate : 0.0);
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
}

- (void)scheduleProgressTimerIfNeeded {
    [self.progressTimer invalidate];
    if (self.player) {
        self.progressTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(progressTick) userInfo:nil repeats:YES];
    }
}

- (void)progressTick {
    [self updateNowPlayingInfo];
    [self savePlaybackState];
    [self updateTimerButtonTitle];
}

- (void)remotePlay { if (self.sleepLocked) { return; } if (!self.player) { [self playItemAtIndex:(self.currentIndex==NSNotFound?0:self.currentIndex)]; } else { [self.player play]; } [self updateNowPlayingInfo]; }
- (void)remotePause { [self.player pause]; [self updateNowPlayingInfo]; }

#pragma mark - Playback state persistence

- (void)savePlaybackState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:(self.currentIndex == NSNotFound ? -1 : (NSInteger)self.currentIndex) forKey:@"cap_currentIndex"];
    [ud setDouble:self.player ? self.player.currentTime : 0.0 forKey:@"cap_currentTime"];
    [ud setBool:self.shuffleEnabled forKey:@"cap_shuffle"];
    [ud setInteger:self.repeatMode forKey:@"cap_repeatMode"];
    [ud synchronize];
}

- (void)restorePlaybackState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSInteger idx = [ud integerForKey:@"cap_currentIndex"];
    if (idx >= 0 && idx < (NSInteger)self.items.count) {
        self.currentIndex = idx;
        if ([self createPlayerForIndex:idx]) {
            NSTimeInterval t = [ud doubleForKey:@"cap_currentTime"];
            if (t > 0 && t < self.player.duration) { self.player.currentTime = t; }
            self.playPauseButton = [self largeBarButtonWithTitle:@"Play" action:@selector(togglePlayPause)];
            [self updateToolbarItems];
            [self updateNowPlayingInfo];
        }
    }
    self.shuffleEnabled = [ud boolForKey:@"cap_shuffle"];
    self.repeatMode = [ud integerForKey:@"cap_repeatMode"];
    // Update button titles to reflect state
    NSString *rt = @"RptOff"; if (self.repeatMode==1) rt=@"RptAll"; else if (self.repeatMode==2) rt=@"Rpt1";
    self.repeatButton = [self largeBarButtonWithTitle:rt action:@selector(toggleRepeat)];
    self.shuffleButton = [self largeBarButtonWithTitle:(self.shuffleEnabled?@"Shuffle✓":@"Shuffle") action:@selector(toggleShuffle)];
    [self updateToolbarItems];
}

@end
