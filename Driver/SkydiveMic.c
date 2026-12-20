// A single, fixed-format Core Audio loopback device. AudioQueue handles
// conversion between the application's mono 16 kHz PCM and the device format.
#include <CoreAudio/AudioServerPlugIn.h>
#include <CoreFoundation/CFPlugInCOM.h>
#include <mach/mach_time.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <string.h>

typedef AudioServerPlugInDriverRef Driver;
typedef const AudioObjectPropertyAddress *Address;
typedef const AudioServerPlugInClientInfo *Client;
typedef const AudioServerPlugInIOCycleInfo *Cycle;
enum {
  Plugin = kAudioObjectPlugInObject,
  Device = 2,
  Input = 3,
  Output = 4,
  Rate = 48000,
  Period = 512,
  Delay = 1024,
  Capacity = 65536
};
#define UID CFSTR("local.voicefilter.SkydiveMic.device")
#define NAME CFSTR("Skydive Mic")
static AudioServerPlugInDriverInterface methods;
static AudioServerPlugInDriverInterface *table = &methods;
static _Atomic UInt32 refs = 1, users = 0, enabled[2] = {1, 1};
static pthread_mutex_t stateLock = PTHREAD_MUTEX_INITIALIZER;
static _Atomic UInt64 startTime, seed = 1;
static double ticksPerFrame;
static AudioServerPlugInHostRef host;

// Exact frame tags prevent stale samples from being played after a gap or wrap.
// No allocation or locks on the render path. A missing or racing frame is
// silence.
typedef struct {
  _Atomic UInt64 tag, samples;
} Frame;
_Static_assert(ATOMIC_LLONG_LOCK_FREE == 2, "64-bit atomics required");
static Frame ring[Capacity];

static HRESULT query(void *self, REFIID id, LPVOID *out) {
  if (!out)
    return E_POINTER;
  *out = NULL;
  CFUUIDRef uuid = CFUUIDCreateFromUUIDBytes(NULL, id);
  bool ok = CFEqual(uuid, IUnknownUUID) ||
            CFEqual(uuid, kAudioServerPlugInDriverInterfaceUUID);
  CFRelease(uuid);
  if (!ok)
    return E_NOINTERFACE;
  ++refs;
  *out = &table;
  return S_OK;
}
static ULONG retain(void *self) { return ++refs; }
static ULONG releaseRef(void *self) { return --refs; }
void *SkydiveMicFactory(CFAllocatorRef allocator, CFUUIDRef type) {
  if (!type || !CFEqual(type, kAudioServerPlugInTypeUUID))
    return NULL;
  retain(NULL);
  return &table;
}
static OSStatus initialize(Driver d, AudioServerPlugInHostRef h) {
  host = h;
  mach_timebase_info_data_t t;
  mach_timebase_info(&t);
  ticksPerFrame = 1e9 * t.denom / t.numer / Rate;
  startTime = mach_absolute_time();
  return noErr;
}
static OSStatus create(Driver d, CFDictionaryRef desc, Client client,
                       AudioObjectID *out) {
  return kAudioHardwareUnsupportedOperationError;
}
static OSStatus destroy(Driver d, AudioObjectID obj) {
  return kAudioHardwareUnsupportedOperationError;
}
static OSStatus client(Driver d, AudioObjectID dev, Client c) {
  return dev == Device ? noErr : kAudioHardwareBadDeviceError;
}
static OSStatus config(Driver d, AudioObjectID dev, UInt64 action, void *data) {
  return kAudioHardwareUnsupportedOperationError;
}
static const AudioStreamBasicDescription format = {
    .mSampleRate = Rate,
    .mFormatID = kAudioFormatLinearPCM,
    .mFormatFlags = kAudioFormatFlagsNativeFloatPacked,
    .mBytesPerPacket = 8,
    .mFramesPerPacket = 1,
    .mBytesPerFrame = 8,
    .mChannelsPerFrame = 2,
    .mBitsPerChannel = 32};

// Size queries and reads share a single dispatch to keep properties consistent.
static OSStatus property(AudioObjectID obj, Address a, UInt32 qsize,
                         const void *qual, UInt32 capacity, UInt32 *used,
                         void *out) {
  if (!a || !used || obj < Plugin || obj > Output)
    return kAudioHardwareBadObjectError;
  *used = 0;
  UInt32 u = 0;
  Float64 rate = Rate;
  CFStringRef str = NULL;
  AudioValueRange range = {Rate, Rate};
  AudioStreamRangedDescription ranged = {format, range};
  UInt32 ids[2] = {Input, Output};
  const void *value = &u;
  UInt32 size = sizeof(u);
  bool list = false;
  bool stream = obj == Input || obj == Output;
  bool input = a->mScope == kAudioObjectPropertyScopeInput;
  bool output = a->mScope == kAudioObjectPropertyScopeOutput;
  switch (a->mSelector) {
  case kAudioObjectPropertyBaseClass:
    u = kAudioObjectClassID;
    break;
  case kAudioObjectPropertyClass:
    u = obj == Plugin   ? kAudioPlugInClassID
        : obj == Device ? kAudioDeviceClassID
                        : kAudioStreamClassID;
    break;
  case kAudioObjectPropertyOwner:
    u = obj == Plugin ? kAudioObjectUnknown : obj == Device ? Plugin : Device;
    break;
  case kAudioObjectPropertyName:
    str = stream ? (obj == Input ? CFSTR("Skydive Mic Input")
                                 : CFSTR("Skydive Mic Output"))
                 : NAME;
    break;
  case kAudioObjectPropertyManufacturer:
    str = CFSTR("Skydive ID");
    break;
  case kAudioObjectPropertyOwnedObjects:
  case kAudioPlugInPropertyDeviceList:
  case kAudioDevicePropertyStreams:
    if (a->mSelector == kAudioPlugInPropertyDeviceList && obj != Plugin)
      goto unknown;
    if (a->mSelector == kAudioDevicePropertyStreams && obj != Device)
      goto unknown;
    list = true;
    value = ids;
    if (obj == Plugin) {
      ids[0] = Device;
    } else if (stream)
      size = 0;
    else if (output)
      ids[0] = Output;
    else if (!input)
      size = sizeof(ids);
    break;
  default:
    if (obj == Plugin) {
      switch (a->mSelector) {
      case kAudioPlugInPropertyResourceBundle:
        str = CFSTR("");
        break;
      case kAudioPlugInPropertyTranslateUIDToDevice:
        if (out) {
          if (!qual || qsize != sizeof(CFStringRef))
            return kAudioHardwareBadPropertySizeError;
          CFStringRef search = *(const CFStringRef *)qual;
          u = search && CFEqual(search, UID) ? Device : kAudioObjectUnknown;
        }
        break;
      default:
        goto unknown;
      }
    } else if (obj == Device) {
      switch (a->mSelector) {
      case kAudioDevicePropertyDeviceUID:
        str = UID;
        break;
      case kAudioDevicePropertyModelUID:
        str = CFSTR("local.voicefilter.SkydiveMic.model");
        break;
      case kAudioDevicePropertyTransportType:
        u = kAudioDeviceTransportTypeVirtual;
        break;
      case kAudioDevicePropertyRelatedDevices:
        u = Device;
        list = true;
        break;
      case kAudioDevicePropertyClockDomain:
      case kAudioDevicePropertyIsHidden:
      case kAudioDevicePropertySafetyOffset:
      case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice:
        u = 0;
        break;
      case kAudioDevicePropertyDeviceCanBeDefaultDevice:
        u = input;
        break;
      case kAudioDevicePropertyDeviceIsAlive:
      case kAudioDevicePropertyClockIsStable:
        u = 1;
        break;
      case kAudioDevicePropertyDeviceIsRunning:
        u = users > 0;
        break;
      case kAudioDevicePropertyLatency:
        u = input ? Delay : 0;
        break;
      case kAudioObjectPropertyControlList:
        size = 0;
        break;
      case kAudioDevicePropertyNominalSampleRate:
        value = &rate;
        size = sizeof(rate);
        break;
      case kAudioDevicePropertyAvailableNominalSampleRates:
        value = &range;
        size = sizeof(range);
        break;
      case kAudioDevicePropertyPreferredChannelsForStereo:
        ids[0] = 1;
        ids[1] = 2;
        value = ids;
        size = sizeof(ids);
        break;
      case kAudioDevicePropertyZeroTimeStampPeriod:
        u = Period;
        break;
      case kAudioDevicePropertyClockAlgorithm:
        u = kAudioDeviceClockAlgorithmRaw;
        break;
      default:
        goto unknown;
      }
    } else {
      switch (a->mSelector) {
      case kAudioStreamPropertyIsActive:
        u = enabled[obj - Input];
        break;
      case kAudioStreamPropertyDirection:
        u = obj == Input;
        break;
      case kAudioStreamPropertyTerminalType:
        u = obj == Input ? kAudioStreamTerminalTypeMicrophone
                         : kAudioStreamTerminalTypeSpeaker;
        break;
      case kAudioStreamPropertyStartingChannel:
        u = 1;
        break;
      case kAudioStreamPropertyLatency:
        u = 0;
        break;
      case kAudioStreamPropertyVirtualFormat:
      case kAudioStreamPropertyPhysicalFormat:
        value = &format;
        size = sizeof(format);
        break;
      case kAudioStreamPropertyAvailableVirtualFormats:
      case kAudioStreamPropertyAvailablePhysicalFormats:
        value = &ranged;
        size = sizeof(ranged);
        break;
      default:
        goto unknown;
      }
    }
  }
  if (str) {
    value = &str;
    size = sizeof(str);
  }
  if (out) {
    if (list && capacity < size)
      size = capacity / sizeof(UInt32) * sizeof(UInt32);
    if (capacity < size)
      return kAudioHardwareBadPropertySizeError;
    if (str)
      CFRetain(str);
    memcpy(out, value, size);
  }
  *used = size;
  return noErr;
unknown:
  return kAudioHardwareUnknownPropertyError;
}
static Boolean has(Driver d, AudioObjectID obj, pid_t pid, Address a) {
  UInt32 n;
  return property(obj, a, 0, NULL, 0, &n, NULL) == noErr;
}
static OSStatus writable(Driver d, AudioObjectID obj, pid_t pid, Address a,
                         Boolean *yes) {
  if (!yes || !has(d, obj, pid, a))
    return kAudioHardwareUnknownPropertyError;
  *yes = a->mSelector == kAudioStreamPropertyIsActive;
  return noErr;
}
static OSStatus sizeOf(Driver d, AudioObjectID obj, pid_t pid, Address a,
                       UInt32 n, const void *q, UInt32 *size) {
  return property(obj, a, n, q, 0, size, NULL);
}
static OSStatus get(Driver d, AudioObjectID obj, pid_t pid, Address a, UInt32 n,
                    const void *q, UInt32 cap, UInt32 *used, void *out) {
  if (!out && cap)
    return kAudioHardwareBadPropertySizeError;
  return property(obj, a, n, q, cap, used, out);
}
static OSStatus set(Driver d, AudioObjectID obj, pid_t pid, Address a, UInt32 n,
                    const void *q, UInt32 bytes, const void *value) {
  Boolean yes = false;
  if (writable(d, obj, pid, a, &yes) || !yes)
    return kAudioHardwareUnsupportedOperationError;
  if (!value || bytes != sizeof(UInt32))
    return kAudioHardwareBadPropertySizeError;
  UInt32 active = *(const UInt32 *)value != 0;
  if (atomic_exchange(&enabled[obj - Input], active) != active && host)
    return host->PropertiesChanged(host, obj, 1, a);
  return noErr;
}
static OSStatus start(Driver d, AudioObjectID dev, UInt32 clientID) {
  if (dev != Device)
    return kAudioHardwareBadDeviceError;
  pthread_mutex_lock(&stateLock);
  if (!users) {
    for (size_t i = 0; i < Capacity; i++)
      ring[i].tag = 0;
    startTime = mach_absolute_time();
    ++seed;
  }
  ++users;
  pthread_mutex_unlock(&stateLock);
  return noErr;
}
static OSStatus stop(Driver d, AudioObjectID dev, UInt32 clientID) {
  if (dev != Device)
    return kAudioHardwareBadDeviceError;
  pthread_mutex_lock(&stateLock);
  if (users)
    --users;
  pthread_mutex_unlock(&stateLock);
  return noErr;
}
static OSStatus clockTime(Driver d, AudioObjectID dev, UInt32 clientID,
                          Float64 *samples, UInt64 *ticks, UInt64 *gen) {
  if (dev != Device || !samples || !ticks || !gen)
    return kAudioHardwareBadDeviceError;
  UInt64 anchor = startTime;
  double frame =
      floor((mach_absolute_time() - anchor) / (ticksPerFrame * Period)) *
      Period;
  *samples = frame;
  *ticks = anchor + (UInt64)(frame * ticksPerFrame);
  *gen = seed;
  return noErr;
}
static OSStatus will(Driver d, AudioObjectID dev, UInt32 clientID, UInt32 op,
                     Boolean *doIt, Boolean *inPlace) {
  *doIt = op == kAudioServerPlugInIOOperationReadInput ||
          op == kAudioServerPlugInIOOperationWriteMix;
  *inPlace = true;
  return noErr;
}
static OSStatus boundary(Driver d, AudioObjectID dev, UInt32 clientID,
                         UInt32 op, UInt32 n, Cycle cycle) {
  return noErr;
}
static OSStatus transfer(Driver d, AudioObjectID dev, AudioObjectID stream,
                         UInt32 clientID, UInt32 op, UInt32 n, Cycle cycle,
                         void *buffer, void *other) {
  if (dev != Device || !buffer || !cycle || n > Capacity)
    return kAudioHardwareIllegalOperationError;
  bool read = op == kAudioServerPlugInIOOperationReadInput;
  if ((!read && op != kAudioServerPlugInIOOperationWriteMix) ||
      stream != (read ? Input : Output))
    return kAudioHardwareUnsupportedOperationError;
  double pos = read ? cycle->mInputTime.mSampleTime - Delay
                    : cycle->mOutputTime.mSampleTime;
  if (!isfinite(pos) || fabs(pos) > 9e15)
    return kAudioHardwareIllegalOperationError;
  SInt64 first = (SInt64)pos;
  bool on = enabled[stream - Input];
  for (UInt32 i = 0; i < n; i++) {
    SInt64 time = first + i;
    Frame *slot = &ring[(UInt64)time % Capacity];
    UInt64 tag = (UInt64)time + 1;
    UInt64 pair = 0;
    char *p = (char *)buffer + i * sizeof(pair);
    if (read) {
      if (on && time >= 0 && slot->tag == tag) {
        pair = slot->samples;
        if (slot->tag != tag)
          pair = 0;
      }
      memcpy(p, &pair, sizeof(pair));
    } else if (time >= 0) {
      if (on)
        memcpy(&pair, p, sizeof(pair));
      slot->tag = 0;
      slot->samples = pair;
      slot->tag = tag;
    }
  }
  return noErr;
}
static AudioServerPlugInDriverInterface methods = {
    NULL,      query,  retain,   releaseRef, initialize, create,
    destroy,   client, client,   config,     config,     has,
    writable,  sizeOf, get,      set,        start,      stop,
    clockTime, will,   boundary, transfer,   boundary};
