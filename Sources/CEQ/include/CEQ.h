#ifndef CEQ_H
#define CEQ_H

#include <CoreAudio/CoreAudio.h>

#define EQ_BANDS 8

typedef struct EQ EQ;

typedef struct {
    float frequency, gain, q;
} EQBand;

EQ *_Nonnull EQCreate(void);
void EQDestroy(EQ *_Nonnull eq);

// Call only while no IO is running. Channels are zero-based output channels.
void EQPrepare(EQ *_Nonnull eq, double sampleRate, int leftChannel, int rightChannel);

// Safe to call from any thread while audio is running.
void EQSetBand(EQ *_Nonnull eq, int index, EQBand band);
void EQSetPreamp(EQ *_Nonnull eq, float dB);
// -1 is fully left, 0 centred, 1 fully right. Turns down the opposite side, so it never adds level.
void EQSetPan(EQ *_Nonnull eq, float pan);

// Peak since the previous call.
float EQTakeInputPeak(EQ *_Nonnull eq);
float EQTakeOutputPeak(EQ *_Nonnull eq);

float EQResponse(const EQBand *_Nonnull bands, double sampleRate, double frequency);

void EQProcess(EQ *_Nonnull eq, float *_Nonnull left, float *_Nonnull right, int stride, int frames);

OSStatus EQStart(EQ *_Nonnull eq, AudioObjectID device, AudioDeviceIOProcID _Nullable *_Nonnull outProc);
void EQStop(AudioObjectID device, AudioDeviceIOProcID _Nonnull proc);

#endif
