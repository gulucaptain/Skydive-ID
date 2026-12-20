// Load the built plug-in in this process. No HAL installation or device
// changes.
#include <CoreAudio/AudioServerPlugIn.h>
#include <CoreFoundation/CFPlugInCOM.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
  assert(argc == 2);
  void *bundle = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
  if (!bundle) {
    fprintf(stderr, "%s\n", dlerror());
    return 1;
  }
  void *(*factory)(CFAllocatorRef, CFUUIDRef) =
      dlsym(bundle, "SkydiveMicFactory");
  assert(factory && !factory(NULL, IUnknownUUID));
  AudioServerPlugInDriverRef d = factory(NULL, kAudioServerPlugInTypeUUID);
  assert(d && *d);
  void *queried = NULL;
  assert((*d)->QueryInterface(
             d, CFUUIDGetUUIDBytes(kAudioServerPlugInDriverInterfaceUUID),
             &queried) == S_OK);
  assert(queried == d);
  AudioServerPlugInHostInterface mockHost = {0};
  assert((*d)->Initialize(d, &mockHost) == 0);
  AudioObjectPropertyAddress a = {kAudioPlugInPropertyDeviceList,
                                  kAudioObjectPropertyScopeGlobal, 0};
  UInt32 used = 0, dev = 0;
  assert((*d)->GetPropertyDataSize(d, 1, 0, &a, 0, NULL, &used) == 0 &&
         used == 4);
  assert((*d)->GetPropertyData(d, 1, 0, &a, 0, NULL, 4, &used, &dev) == 0 &&
         dev != 0);
  a.mSelector = kAudioDevicePropertyDeviceUID;
  CFStringRef uid = NULL;
  assert((*d)->GetPropertyData(d, dev, 0, &a, 0, NULL, sizeof(uid), &used,
                               &uid) == 0);
  assert(CFEqual(uid, CFSTR("local.voicefilter.SkydiveMic.device")));
  CFRelease(uid);
  UInt32 streams[2];
  for (int i = 0; i < 2; i++) {
    a.mSelector = kAudioDevicePropertyStreams;
    a.mScope =
        i ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput;
    assert((*d)->GetPropertyData(d, dev, 0, &a, 0, NULL, 4, &used,
                                 &streams[i]) == 0 &&
           used == 4);
    a.mSelector = kAudioStreamPropertyPhysicalFormat;
    a.mScope = kAudioObjectPropertyScopeGlobal;
    AudioStreamBasicDescription asbd;
    assert((*d)->GetPropertyData(d, streams[i], 0, &a, 0, NULL, 4, &used,
                                 &asbd) == kAudioHardwareBadPropertySizeError);
    assert((*d)->GetPropertyData(d, streams[i], 0, &a, 0, NULL, sizeof(asbd),
                                 &used, &asbd) == 0);
    assert(asbd.mChannelsPerFrame == 2 && asbd.mSampleRate == 48000 &&
           asbd.mBytesPerFrame == 8);
  }
  a.mSelector = kAudioDevicePropertyLatency;
  a.mScope = kAudioObjectPropertyScopeInput;
  UInt32 latency = 0;
  assert((*d)->GetPropertyData(d, dev, 0, &a, 0, NULL, 4, &used, &latency) ==
         0);
  assert((*d)->StartIO(d, dev, 1) == 0 && (*d)->StartIO(d, dev, 2) == 0);
  UInt64 ticks, gen;
  Float64 sample;
  assert((*d)->GetZeroTimeStamp(d, dev, 1, &sample, &ticks, &gen) == 0 &&
         ticks > 0);
  enum { n = 512 };
  float source[n * 2], sink[n * 2], zero[n * 2] = {0};
  for (int i = 0; i < 2 * n; i++)
    source[i] = (float)i / 1024;
  AudioServerPlugInIOCycleInfo cycle = {0};
  cycle.mOutputTime.mSampleTime = 65536 - 50;
  cycle.mInputTime.mSampleTime = cycle.mOutputTime.mSampleTime + latency;
  const UInt32 read = kAudioServerPlugInIOOperationReadInput,
               write = kAudioServerPlugInIOOperationWriteMix;
#define READ()                                                                 \
  assert((*d)->DoIOOperation(d, dev, streams[0], 1, read, n, &cycle, sink,     \
                             NULL) == 0)
  READ();
  assert(!memcmp(sink, zero, sizeof(sink)));
  assert((*d)->DoIOOperation(d, dev, streams[1], 2, write, n, &cycle, source,
                             NULL) == 0);
  READ();
  assert(!memcmp(source, sink, sizeof(sink)));
  cycle.mInputTime.mSampleTime += 65536;
  READ();
  assert(!memcmp(sink, zero, sizeof(sink)));
  assert((*d)->StopIO(d, dev, 1) == 0 && (*d)->StopIO(d, dev, 2) == 0);
  assert((*d)->StartIO(d, dev, 1) == 0);
  cycle.mInputTime.mSampleTime -= 65536;
  READ();
  assert(!memcmp(sink, zero, sizeof(sink)));
  assert((*d)->StopIO(d, dev, 1) == 0);
  (*d)->Release(d);
  (*d)->Release(d);
  puts("PASS driver factory, UID, format, clock, multi-client loopback, "
       "wraparound, silence, restart");
}
