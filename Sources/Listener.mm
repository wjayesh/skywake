#import "Listener.h"
#include "WakeStream.hpp"
#include <memory>
#include <vector>

@interface Listener ()
@property (readwrite) double lastBuffer;
@property (atomic) BOOL invalidated;
@property (readwrite, copy) NSString *error;
@end

@implementation Listener {
    AVCaptureSession *_session;
    dispatch_queue_t _audio;
    std::unique_ptr<WakeStream> _stream;
    std::vector<float> _samples;
    void (^_wake)(Listener *, double);
}

- (instancetype)initWithDevice:(AVCaptureDevice *)device wake:(void (^)(Listener *, double))wake {
    if ((self = [super init])) {
        _device = device;
        _wake = [wake copy];
    }
    return self;
}

// The controller serializes session setup and teardown off the UI thread.
- (void)start {
    if (self.invalidated) return;
    try {
        // Session queue serializes ownership. stop drains the old audio queue
        // before the next device can reuse the model.
        static std::unique_ptr<Detector> model;
        static const Tuning *loaded;
        auto tuning = &levels[0];
        NSString *name = [NSUserDefaults.standardUserDefaults stringForKey:@"Sensitivity"];
        for (const auto &option : levels)
            if ([name isEqualToString:@(option.name)]) tuning = &option;
        if (loaded != tuning) {
            model = std::make_unique<Detector>(NSBundle.mainBundle.resourcePath.fileSystemRepresentation, *tuning);
            loaded = tuning;
        }
        _stream = std::make_unique<WakeStream>(*model);
    } catch (const std::exception &e) {
        self.error = @(e.what());
        return;
    }
    if (self.invalidated) return;
    NSError *error = nil;
    AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:_device error:&error];
    AVCaptureAudioDataOutput *output = [AVCaptureAudioDataOutput new];
    _session = [AVCaptureSession new];
    if (!input || ![_session canAddInput:input]) {
        self.error = error.localizedDescription ?: @"Microphone unavailable";
        return;
    }
    [_session addInput:input];
    if (![_session canAddOutput:output]) {
        self.error = @"Audio output unavailable";
        return;
    }
    [_session addOutput:output];
    output.audioSettings = @{
        AVFormatIDKey: @(kAudioFormatLinearPCM), AVSampleRateKey: @16000,
        AVNumberOfChannelsKey: @1, AVLinearPCMBitDepthKey: @32,
        AVLinearPCMIsFloatKey: @YES, AVLinearPCMIsBigEndianKey: @NO,
        AVLinearPCMIsNonInterleaved: @NO
    };
    _audio = dispatch_queue_create("skywake.audio", DISPATCH_QUEUE_SERIAL);
    [output setSampleBufferDelegate:self queue:_audio];
    if (self.invalidated) return;
    [_session startRunning];
    if (!_session.running) self.error = @"Couldn’t start microphone";
}

- (void)invalidate { self.invalidated = YES; }

- (void)stop {
    for (AVCaptureAudioDataOutput *output in _session.outputs)
        [output setSampleBufferDelegate:nil queue:NULL];
    [_session stopRunning];
    if (_audio) dispatch_sync(_audio, ^{});
    _stream.reset();
    _samples.clear();
    _session = nil;
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)buffer
       fromConnection:(AVCaptureConnection *)connection {
    if (self.invalidated || self.error || !CMSampleBufferDataIsReady(buffer)) return;
    auto description = CMSampleBufferGetFormatDescription(buffer);
    if (!description) return;
    auto format = CMAudioFormatDescriptionGetStreamBasicDescription(description);
    if (!format || format->mFormatID != kAudioFormatLinearPCM || format->mSampleRate != 16000 ||
        format->mChannelsPerFrame != 1 || format->mBitsPerChannel != 32 ||
        !(format->mFormatFlags & kAudioFormatFlagIsFloat)) {
        self.error = @"Unsupported microphone format";
        return;
    }
    auto data = CMSampleBufferGetDataBuffer(buffer);
    if (!data) return;
    auto bytes = CMBlockBufferGetDataLength(data);
    if (!bytes || bytes % sizeof(float)) return;
    _samples.resize(bytes / sizeof(float));
    if (CMBlockBufferCopyDataBytes(data, 0, bytes, _samples.data()) != noErr) return;
    const double timestamp = NSProcessInfo.processInfo.systemUptime;
    self.lastBuffer = timestamp;
    bool hit;
    try {
        hit = _stream->feed(_samples.data(), (int)_samples.size());
    } catch (const std::exception &e) {
        self.error = @(e.what());
        return;
    }
    if (hit) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (!self.invalidated) self->_wake(self, timestamp); });
    }
}
@end
