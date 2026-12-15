#import <Cocoa/Cocoa.h>
#import <ServiceManagement/ServiceManagement.h>
#import <IOKit/IOKitLib.h>
#import <CoreAudio/CoreAudio.h>
#import "Listener.h"
#import "VoiceControl.h"
#import <ApplicationServices/ApplicationServices.h>
#include "Detector.hpp"
#include "Activation.hpp"
#import "SkydiveState.h"

static NSUserDefaults *prefs() { return NSUserDefaults.standardUserDefaults; }
static double now() { return NSProcessInfo.processInfo.systemUptime; }

static bool unlockedConsole() {
    NSDictionary *session = CFBridgingRelease(CGSessionCopyCurrentDictionary());
    return [session[(__bridge NSString *)kCGSessionOnConsoleKey] boolValue] &&
           ![session[@"CGSSessionScreenIsLocked"] boolValue];
}

static bool chatOpen() {
    for (NSString *identifier in @[@"com.openai.codex", @"com.openai.chat"]) {
        for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:identifier]) {
            if (!app.terminated && app.finishedLaunching &&
                [app.bundleURL.lastPathComponent isEqualToString:@"ChatGPT.app"]) return true;
        }
    }
    return false;
}

static bool lidClosed() {
    io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    if (!root) return false;
    NSNumber *closed = CFBridgingRelease(IORegistryEntryCreateCFProperty(root,
        CFSTR("AppleClamshellState"), kCFAllocatorDefault, 0));
    IOObjectRelease(root);
    return closed.boolValue;
}

static NSArray<AVCaptureDevice *> *microphones() {
    return [AVCaptureDeviceDiscoverySession discoverySessionWithDeviceTypes:@[AVCaptureDeviceTypeMicrophone]
        mediaType:AVMediaTypeAudio position:AVCaptureDevicePositionUnspecified].devices;
}

static BOOL internalMic(AVCaptureDevice *d) {
    return d.transportType == kAudioDeviceTransportTypeBuiltIn;
}

static AVCaptureDevice *selectedMic(bool closed) {
    NSString *choice = [prefs() stringForKey:@"Input"];
    AVCaptureDevice *builtin = nil;
    for (AVCaptureDevice *d in microphones()) {
        if (choice && [choice isEqualToString:d.uniqueID]) return closed && internalMic(d) ? nil : d;
        if (internalMic(d)) builtin = d;
    }
    if (choice) return nil;  // Don't silently switch a pinned microphone.
    if (!closed && builtin) return builtin;
    AVCaptureDevice *device = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio];
    return closed && internalMic(device) ? nil : device;
}

static void askForAccessibility() {
    NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}

@interface App : NSObject <NSApplicationDelegate, NSMenuDelegate>
@end

@implementation App {
    NSStatusItem *_icon;
    Listener *_listener;
    dispatch_queue_t _sessions;
    NSString *_status;
    VoiceControl *_voice;
    NSSet<NSNumber *> *_observed;
    AudioObjectPropertyListenerBlock _inputChanged;
    double _lastTrigger, _started, _readySince;
    NSTimer *_recovery;
    BOOL _waitingForVoice, _locked, _asleep, _inactive, _askedMic, _askedAccessibility;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    [prefs() registerDefaults:@{@"Sensitivity": @(levels[0].name)}];
    _voice = [VoiceControl new];
    __weak App *weakSelf = self;
    _inputChanged = ^(UInt32, const AudioObjectPropertyAddress *){ [weakSelf refresh]; };
    _sessions = dispatch_queue_create("skywake.sessions", DISPATCH_QUEUE_SERIAL);
    _icon = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    _icon.menu = [NSMenu new];
    _icon.menu.delegate = self;
    NSNotificationCenter *workspace = NSWorkspace.sharedWorkspace.notificationCenter;
    for (NSString *event in @[NSWorkspaceWillSleepNotification, NSWorkspaceDidWakeNotification,
            NSWorkspaceSessionDidResignActiveNotification, NSWorkspaceSessionDidBecomeActiveNotification,
            NSWorkspaceDidLaunchApplicationNotification, NSWorkspaceDidTerminateApplicationNotification]) {
        [workspace addObserver:self selector:@selector(change:) name:event object:nil];
    }
    for (NSString *event in @[@"com.apple.screenIsLocked", @"com.apple.screenIsUnlocked"]) {
        [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(change:)
            name:event object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
    }
    if (![prefs() boolForKey:@"ReviewedSetup"]) {
        [prefs() setBool:YES forKey:@"Paused"];
        NSAlert *setup = [NSAlert new];
        setup.messageText = @"Listen for “Hey Sky” and “Hey Skydive”?";
        setup.informativeText = @"While ChatGPT is open, this helper uses the microphone locally, even after you tell Skydive to stop listening. Anyone nearby can trigger it.\n\nAccessibility lets the helper select Start Voice in Skydive. It checks audio input before acting. You can pause from the waveform menu or turn on Open at Login there.";
        [setup addButtonWithTitle:@"Enable Listening"];
        [setup addButtonWithTitle:@"Keep Paused"];
        [NSApp activate];
        BOOL enable = [setup runModal] == NSAlertFirstButtonReturn;
        [prefs() setBool:!enable forKey:@"Paused"];
        [prefs() setBool:YES forKey:@"ReviewedSetup"];
    }
    for (NSString *event in @[AVCaptureDeviceWasConnectedNotification, AVCaptureDeviceWasDisconnectedNotification,
                              AVCaptureSessionRuntimeErrorNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:event object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *){ [self refresh]; }];
    }
    for (AudioObjectPropertySelector selector : {kAudioHardwarePropertyDefaultInputDevice,
                                                 kAudioHardwarePropertyProcessObjectList}) {
        AudioObjectPropertyAddress address = {selector, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
        AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject, &address, dispatch_get_main_queue(),
            ^(UInt32, const AudioObjectPropertyAddress *){ [self refresh]; });
    }
    [self refresh];
}

// Core Audio can attribute voice to a shared service. In that case stopping
// voice changes the Session menu without a process input notification.
- (void)checkAgainAfter:(double)seconds {
    if (_recovery.valid && _recovery.timeInterval == seconds) return;
    [_recovery invalidate];
    _recovery = [NSTimer timerWithTimeInterval:seconds repeats:YES block:^(NSTimer *){ [self refresh]; }];
    _recovery.tolerance = seconds * .1;
    [NSRunLoop.mainRunLoop addTimer:_recovery forMode:NSRunLoopCommonModes];
}

- (void)change:(NSNotification *)note {
    NSString *n = note.name;
    if ([n isEqualToString:@"com.apple.screenIsLocked"]) _locked = YES;
    if ([n isEqualToString:@"com.apple.screenIsUnlocked"]) _locked = NO;
    if ([n isEqualToString:NSWorkspaceWillSleepNotification]) _asleep = YES;
    if ([n isEqualToString:NSWorkspaceDidWakeNotification]) _asleep = NO;
    if ([n isEqualToString:NSWorkspaceSessionDidResignActiveNotification]) _inactive = YES;
    if ([n isEqualToString:NSWorkspaceSessionDidBecomeActiveNotification]) _inactive = NO;
    [self refresh];
}

- (void)stop {
    [_voice cancel];
    Listener *old = _listener;
    [old invalidate];
    _listener = nil;
    _readySince = 0;
    if (old) dispatch_async(_sessions, ^{ [old stop]; });
}

- (void)show:(NSString *)text listening:(BOOL)live {
    if ([_status isEqualToString:text]) return;
    _status = text;
    if (getenv("SKYWAKE_STATUS")) fprintf(stderr, "%s\n", live ? "Listening" : text.UTF8String);
    _icon.button.toolTip = [@"Skywake • " stringByAppendingString:text];
    NSString *symbol = live ? @"waveform.circle.fill" : @"waveform.circle";
    if ([text hasPrefix:@"Skydive is listening"]) symbol = @"mic.fill";
    if ([text isEqualToString:@"Checking Skydive voice…"]) symbol = @"ellipsis.circle";
    _icon.button.image = [NSImage imageWithSystemSymbolName:symbol
                                  accessibilityDescription:_icon.button.toolTip];
}

- (void)idle:(NSString *)message {
    [self stop];
    [self show:message listening:NO];
}

// Observe input transitions on the two Skydive processes. The system can
// recycle audio objects, so rebuild subscriptions when the list changes.
- (void)observeInputs:(NSSet<NSNumber *> *)inputs {
    if ([_observed isEqualToSet:inputs]) return;
    AudioObjectPropertyAddress address = {kAudioProcessPropertyIsRunningInput,
        kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    for (NSNumber *object in _observed)
        if (![inputs containsObject:object])
            AudioObjectRemovePropertyListenerBlock(object.unsignedIntValue, &address,
                dispatch_get_main_queue(), _inputChanged);
    NSMutableSet *registered = [NSMutableSet set];
    for (NSNumber *object in inputs)
        if ([_observed containsObject:object] ||
            AudioObjectAddPropertyListenerBlock(object.unsignedIntValue, &address,
                dispatch_get_main_queue(), _inputChanged) == noErr)
            [registered addObject:object];
    _observed = registered;
}

- (void)refresh {
    // Check quickly during transitions only. Never reset the timer on a
    // notification that leaves us in the same state.
    [self updateListening];
    [self checkAgainAfter:recoverySeconds(_waitingForVoice, _listener != nil, _listener.lastBuffer, now(), _started)];
}

- (void)updateListening {
    _waitingForVoice = NO;
    if ([prefs() boolForKey:@"Paused"]) {
        [self observeInputs:[NSSet set]];
        return [self idle:@"Paused"];
    }
    if (_locked || _asleep || _inactive || !unlockedConsole()) return [self idle:@"Waiting for unlock"];
    if (!chatOpen()) return [self idle:@"Waiting for ChatGPT"];
    AVAuthorizationStatus mic = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (mic != AVAuthorizationStatusAuthorized) {
        [self idle:@"Allow Microphone access"];
        if (mic == AVAuthorizationStatusNotDetermined && !_askedMic) {
            _askedMic = YES;
            [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL){
                dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
            }];
        }
        return;
    }
    if (!AXIsProcessTrusted()) {
        [self idle:@"Allow Accessibility access"];
        if (!_askedAccessibility) {
            _askedAccessibility = YES;
            askForAccessibility();
        }
        return;
    }
    if (_voice.pending) return [self show:@"Checking Skydive voice…" listening:NO];
    NSMutableSet *inputs = [NSMutableSet set];
    MicState state = [_voice readStateObserving:inputs];
    [self observeInputs:inputs];
    _waitingForVoice = state != MicState::idle;
    switch (state) {
        case MicState::active: return [self idle:@"Skydive is listening • Wake word paused"];
        case MicState::unknown: return [self idle:@"Checking Skydive microphone…"];
        case MicState::idle: break;
    }
    bool closed = lidClosed();
    AVCaptureDevice *device = selectedMic(closed);
    if (!device) return [self idle:closed ? @"Open lid or choose an external mic" : @"Choose an available microphone"];
    if (_listener && ![_listener.device.uniqueID isEqualToString:device.uniqueID]) [self stop];
    if (_listener && now() - MAX(_started, _listener.lastBuffer) > 3) {
        [self stop];
    }
    if (!_listener) {
        __weak App *weakSelf = self;
        _started = now();
        Listener *listener = [[Listener alloc] initWithDevice:device wake:^(Listener *source, double timestamp){
            [weakSelf trigger:source detectedAt:timestamp];
        }];
        _listener = listener;
        dispatch_async(_sessions, ^{ [listener start]; });
    }
    if (_listener.error) return [self show:_listener.error listening:NO];
    if (_listener.lastBuffer == 0) return [self show:@"Starting microphone…" listening:NO];
    if (!_readySince) _readySince = now();
    [self show:[NSString stringWithFormat:@"Hey Sky or Hey Skydive  •  %@", device.localizedName]
        listening:YES];
}

- (void)trigger:(Listener *)source detectedAt:(double)timestamp {
    if (!source || source != _listener || _asleep || _locked || _inactive || [prefs() boolForKey:@"Paused"]) return;
    if (_voice.pending || (_lastTrigger && now() - _lastTrigger < 2.0)) return;
    const Activation activation{timestamp};
    if (!activation.eligible(now(), source.lastBuffer, source == _listener,
                             !unlockedConsole(), !source.error && source.device.connected,
                             AXIsProcessTrusted(), chatOpen(), [_voice readState])) return;
    _lastTrigger = now();
    [self show:@"Checking Skydive voice…" listening:NO];
    __weak App *weakSelf = self;
    [_voice beginWhile:^BOOL{
        App *app = weakSelf;
        return app && source == app->_listener && !app->_locked && !app->_asleep &&
               !app->_inactive && ![prefs() boolForKey:@"Paused"] && unlockedConsole() &&
               !source.error && source.device.connected && now()-source.lastBuffer < 1 &&
               [source.device.uniqueID isEqualToString:selectedMic(lidClosed()).uniqueID] &&
               [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusAuthorized &&
               AXIsProcessTrusted() && chatOpen();
    } completion:^{
        App *app = weakSelf;
        if (!app) return;
        [app refresh];
    }];
}

- (void)selectOption:(NSMenuItem *)item {
    if ([[prefs() stringForKey:item.representedObject] isEqualToString:item.title]) return;
    [prefs() setObject:item.title forKey:item.representedObject];
    [self stop];
    [self refresh];
}

- (void)addOption:(NSString *)name key:(NSString *)key to:(NSMenu *)menu {
    NSMenuItem *item = [self item:name inMenu:menu action:@selector(selectOption:)];
    item.representedObject = key;
    if ([[prefs() stringForKey:key] isEqualToString:name]) item.state = NSControlStateValueOn;
}

- (NSMenuItem *)item:(NSString *)title inMenu:(NSMenu *)menu action:(SEL)action {
    NSMenuItem *item = [menu addItemWithTitle:title action:action keyEquivalent:@""];
    item.target = action ? self : nil;
    return item;
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    [self item:@"Skywake" inMenu:menu action:NULL];
    [self item:_status ?: @"Starting…" inMenu:menu action:NULL];
    if (_readySince) {
        [self item:[NSString stringWithFormat:@"Listening for %.0f seconds", now()-_readySince] inMenu:menu action:NULL];
    }
    if (_voice.result) [self item:[@"Last wake • " stringByAppendingString:_voice.result] inMenu:menu action:NULL];
    [menu addItem:NSMenuItem.separatorItem];
    if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized)
        [self item:@"Allow Microphone…" inMenu:menu action:@selector(privacy:)].representedObject = @"Microphone";
    if (!AXIsProcessTrusted())
        [self item:@"Allow Accessibility…" inMenu:menu action:@selector(privacy:)].representedObject = @"Accessibility";
    [self item:[prefs() boolForKey:@"Paused"] ? @"Resume Listening" : @"Pause Listening"
         inMenu:menu action:@selector(pause:)];
    NSMenu *sensitivity = [NSMenu new];
    [self item:@"Sensitivity" inMenu:menu action:NULL].submenu = sensitivity;
    for (auto level : levels) [self addOption:@(level.name) key:@"Sensitivity" to:sensitivity];
    NSMenu *inputs = [NSMenu new];
    [self item:@"Microphone" inMenu:menu action:NULL].submenu = inputs;
    NSString *choice = [prefs() stringForKey:@"Input"];
    [self item:@"Automatic" inMenu:inputs action:@selector(selectInput:)].state = choice ? NSControlStateValueOff : NSControlStateValueOn;
    [inputs addItem:NSMenuItem.separatorItem];
    for (AVCaptureDevice *device in microphones()) {
        NSMenuItem *option = [self item:device.localizedName inMenu:inputs action:@selector(selectInput:)];
        option.representedObject = device.uniqueID;
        if ([choice isEqualToString:device.uniqueID]) option.state = NSControlStateValueOn;
    }
    if (_listener.lastBuffer && !_listener.error && !_voice.pending) [self item:@"Test Start Voice" inMenu:menu action:@selector(test:)];
    [menu addItem:NSMenuItem.separatorItem];
    SMAppServiceStatus login = SMAppService.mainAppService.status;
    NSMenuItem *toggle = [self item:login == SMAppServiceStatusRequiresApproval ? @"Approve Open at Login…" : @"Open at Login"
        inMenu:menu action:@selector(login:)];
    toggle.state = login == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [self item:@"Quit Skywake" inMenu:menu action:@selector(quit:)].keyEquivalent = @"q";
}

- (void)privacy:(NSMenuItem *)item {
    if ([item.representedObject isEqual:@"Accessibility"]) askForAccessibility();
    NSString *url = [@"x-apple.systempreferences:com.apple.preference.security?Privacy_" stringByAppendingString:item.representedObject];
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:url]];
}

- (void)pause:(id)sender {
    [prefs() setBool:![prefs() boolForKey:@"Paused"] forKey:@"Paused"];
    [self refresh];
}

- (void)selectInput:(NSMenuItem *)sender {
    [prefs() setObject:sender.representedObject forKey:@"Input"];
    [self refresh];
}

- (void)test:(id)sender {
    Listener *source = _listener;
    double timestamp = now();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [self trigger:source detectedAt:timestamp];
    });
}

- (void)login:(id)sender {
    SMAppService *service = SMAppService.mainAppService;
    NSError *error = nil;
    if (service.status == SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
        return;
    }
    if (service.status == SMAppServiceStatusEnabled) [service unregisterAndReturnError:&error];
    else [service registerAndReturnError:&error];
    if (error) [NSApp presentError:error];
}

- (void)quit:(id)sender { [NSApp terminate:nil]; }
- (void)applicationWillTerminate:(NSNotification *)note {
    [_recovery invalidate];
    [self observeInputs:[NSSet set]];
    [self stop];
}
@end

int main() {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        NS_VALID_UNTIL_END_OF_SCOPE App *delegate = [App new];
        app.delegate = delegate;
        [app run];
    }
}
