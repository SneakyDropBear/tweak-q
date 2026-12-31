#include "CEQ.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

#define CHUNK 64
#define MAX_FRAMES 8192

typedef struct { double b0, b1, b2, a1, a2; } Coefs;

struct EQ {
    _Atomic float targetFrequency[EQ_BANDS], targetGain[EQ_BANDS], targetQ[EQ_BANDS];
    _Atomic float targetPreamp, targetPan;
    _Atomic float inputPeak, outputPeak;

    // Owned by the audio thread while IO is running.
    double sampleRate;
    int leftChannel, rightChannel;
    EQBand band[EQ_BANDS];
    float level[2];
    Coefs coefs[EQ_BANDS];
    double z[EQ_BANDS][2][2];
    float scratch[MAX_FRAMES * 2];
};

static Coefs peaking(double fs, EQBand band) {
    double f = band.frequency, dB = band.gain;
    if (dB == 0 || f >= fs * 0.49) return (Coefs){1, 0, 0, 0, 0};
    double A = pow(10, dB / 40), w = 2 * M_PI * f / fs;
    double alpha = sin(w) / (2 * band.q), c = -2 * cos(w), a0 = 1 + alpha / A;
    return (Coefs){(1 + alpha * A) / a0, c / a0, (1 - alpha * A) / a0, c / a0, (1 - alpha / A) / a0};
}

static EQBand target(EQ *eq, int b) {
    return (EQBand){atomic_load(&eq->targetFrequency[b]), atomic_load(&eq->targetGain[b]), atomic_load(&eq->targetQ[b])};
}

EQ *EQCreate(void) {
    EQ *eq = calloc(1, sizeof(EQ));
    for (int b = 0; b < EQ_BANDS; b++) EQSetBand(eq, b, (EQBand){1000, 0, 1});
    EQPrepare(eq, 48000, 0, 1);
    return eq;
}

void EQDestroy(EQ *eq) { free(eq); }

void EQPrepare(EQ *eq, double sampleRate, int left, int right) {
    eq->sampleRate = sampleRate;
    eq->leftChannel = left;
    eq->rightChannel = right;
    memset(eq->level, 0, sizeof eq->level);
    memset(eq->z, 0, sizeof eq->z);
    for (int b = 0; b < EQ_BANDS; b++) {
        eq->band[b] = target(eq, b);
        eq->coefs[b] = peaking(sampleRate, eq->band[b]);
    }
    atomic_store(&eq->inputPeak, 0);
    atomic_store(&eq->outputPeak, 0);
}

void EQSetBand(EQ *eq, int index, EQBand band) {
    atomic_store(&eq->targetFrequency[index], band.frequency);
    atomic_store(&eq->targetGain[index], band.gain);
    atomic_store(&eq->targetQ[index], band.q);
}
void EQSetPreamp(EQ *eq, float dB) { atomic_store(&eq->targetPreamp, dB); }
void EQSetPan(EQ *eq, float pan) { atomic_store(&eq->targetPan, pan); }
float EQTakeInputPeak(EQ *eq) { return atomic_exchange(&eq->inputPeak, 0); }
float EQTakeOutputPeak(EQ *eq) { return atomic_exchange(&eq->outputPeak, 0); }

float EQResponse(const EQBand *bands, double fs, double f) {
    double w = 2 * M_PI * f / fs, dB = 0;
    double c1 = cos(w), s1 = sin(w), c2 = cos(2 * w), s2 = sin(2 * w);
    for (int b = 0; b < EQ_BANDS; b++) {
        Coefs k = peaking(fs, bands[b]);
        double nr = k.b0 + k.b1 * c1 + k.b2 * c2, ni = k.b1 * s1 + k.b2 * s2;
        double dr = 1 + k.a1 * c1 + k.a2 * c2, di = k.a1 * s1 + k.a2 * s2;
        dB += 10 * log10((nr * nr + ni * ni) / (dr * dr + di * di));
    }
    return (float)dB;
}

static void filter(const Coefs *k, double z[2], float *x, int stride, int n) {
    double z0 = z[0], z1 = z[1];
    for (int i = 0; i < n; i++, x += stride) {
        double in = *x, out = k->b0 * in + z0;
        z0 = k->b1 * in - k->a1 * out + z1;
        z1 = k->b2 * in - k->a2 * out;
        *x = (float)out;
    }
    z[0] = fabs(z0) < 1e-20 ? 0 : z0;
    z[1] = fabs(z1) < 1e-20 ? 0 : z1;
}

static void notePeak(_Atomic float *peak, float value) {
    float current = atomic_load(peak);
    while (value > current && !atomic_compare_exchange_weak(peak, &current, value)) {}
}

static float approach(float from, float to, float amount, float snap) {
    float next = from + (to - from) * amount;
    return fabsf(to - next) < snap ? to : next;
}

void EQProcess(EQ *eq, float *left, float *right, int stride, int frames) {
    float *ch[2] = {left, right};
    float inPeak = 0, outPeak = 0;
    float preamp = powf(10, atomic_load(&eq->targetPreamp) / 20), pan = atomic_load(&eq->targetPan);
    float targetLevel[2] = {preamp * fminf(1, 1 - pan), preamp * fminf(1, 1 + pan)};

    // Settings glide towards their targets in short chunks so slider moves don't click.
    for (int start = 0; start < frames; start += CHUNK) {
        int n = frames - start < CHUNK ? frames - start : CHUNK;
        float glide = 1 - expf(-n / (0.02f * (float)eq->sampleRate));

        for (int b = 0; b < EQ_BANDS; b++) {
            EQBand to = target(eq, b), *now = &eq->band[b];
            if (now->frequency == to.frequency && now->gain == to.gain && now->q == to.q) continue;
            now->frequency = approach(now->frequency, to.frequency, glide, to.frequency * 0.001f);
            now->gain = approach(now->gain, to.gain, glide, 0.01f);
            now->q = approach(now->q, to.q, glide, 0.005f);
            eq->coefs[b] = peaking(eq->sampleRate, *now);
        }

        for (int c = 0; c < 2; c++) {
            float from = eq->level[c], to = approach(from, targetLevel[c], glide, 1e-5f);
            eq->level[c] = to;
            float *x = ch[c] + start * stride;
            for (int i = 0; i < n; i++) inPeak = fmaxf(inPeak, fabsf(x[i * stride]));
            for (int b = 0; b < EQ_BANDS; b++) filter(&eq->coefs[b], eq->z[b][c], x, stride, n);
            for (int i = 0; i < n; i++) {
                float y = x[i * stride] * (from + (to - from) * (i + 1) / n);
                y = fmaxf(-1, fminf(1, y));
                x[i * stride] = y;
                outPeak = fmaxf(outPeak, fabsf(y));
            }
        }
    }
    notePeak(&eq->inputPeak, inPeak);
    notePeak(&eq->outputPeak, outPeak);
}

static OSStatus ioProc(AudioObjectID device, const AudioTimeStamp *now, const AudioBufferList *in,
                       const AudioTimeStamp *inTime, AudioBufferList *out, const AudioTimeStamp *outTime,
                       void *client) {
    EQ *eq = client;
    for (UInt32 i = 0; i < out->mNumberBuffers; i++)
        if (out->mBuffers[i].mData) memset(out->mBuffers[i].mData, 0, out->mBuffers[i].mDataByteSize);
    if (!in || in->mNumberBuffers == 0) return noErr;

    // The aggregate lists the tap after any inputs of the hardware device itself.
    const AudioBuffer *tap = &in->mBuffers[in->mNumberBuffers - 1];
    if (!tap->mData || tap->mNumberChannels == 0) return noErr;
    int inCh = tap->mNumberChannels;
    int frames = tap->mDataByteSize / (sizeof(float) * inCh);
    if (frames > MAX_FRAMES) frames = MAX_FRAMES;
    const float *src = tap->mData;
    for (int i = 0; i < frames; i++) {
        eq->scratch[i * 2] = src[i * inCh];
        eq->scratch[i * 2 + 1] = src[i * inCh + (inCh > 1)];
    }
    EQProcess(eq, eq->scratch, eq->scratch + 1, 2, frames);

    int total = 0;
    for (UInt32 i = 0; i < out->mNumberBuffers; i++) total += out->mBuffers[i].mNumberChannels;

    int base = 0;
    for (UInt32 i = 0; i < out->mNumberBuffers; i++) {
        AudioBuffer *buf = &out->mBuffers[i];
        int channels = buf->mNumberChannels;
        if (buf->mData && channels) {
            int n = buf->mDataByteSize / (sizeof(float) * channels);
            if (n > frames) n = frames;
            float *dst = buf->mData;
            if (total == 1) {
                for (int f = 0; f < n; f++) dst[f] = (eq->scratch[f * 2] + eq->scratch[f * 2 + 1]) * 0.5f;
            } else {
                int l = eq->leftChannel - base, r = eq->rightChannel - base;
                if (l >= 0 && l < channels) for (int f = 0; f < n; f++) dst[f * channels + l] = eq->scratch[f * 2];
                if (r >= 0 && r < channels) for (int f = 0; f < n; f++) dst[f * channels + r] = eq->scratch[f * 2 + 1];
            }
        }
        base += channels;
    }
    return noErr;
}

// Leaves the hardware device's own inputs (microphones) closed; only the tap is read.
static void disableHardwareInputs(AudioObjectID device, AudioDeviceIOProcID proc) {
    AudioObjectPropertyAddress addr = {kAudioDevicePropertyIOProcStreamUsage, kAudioObjectPropertyScopeInput, 0};
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(device, &addr, 0, NULL, &size) || size == 0) return;
    AudioHardwareIOProcStreamUsage *usage = calloc(1, size);
    usage->mIOProc = (void *)proc;
    if (!AudioObjectGetPropertyData(device, &addr, 0, NULL, &size, usage) && usage->mNumberStreams > 1) {
        for (UInt32 i = 0; i + 1 < usage->mNumberStreams; i++) usage->mStreamIsOn[i] = 0;
        AudioObjectSetPropertyData(device, &addr, 0, NULL, size, usage);
    }
    free(usage);
}

OSStatus EQStart(EQ *eq, AudioObjectID device, AudioDeviceIOProcID *outProc) {
    OSStatus err = AudioDeviceCreateIOProcID(device, ioProc, eq, outProc);
    if (err) return err;
    disableHardwareInputs(device, *outProc);
    err = AudioDeviceStart(device, *outProc);
    if (err) {
        AudioDeviceDestroyIOProcID(device, *outProc);
        *outProc = NULL;
    }
    return err;
}

void EQStop(AudioObjectID device, AudioDeviceIOProcID proc) {
    AudioDeviceStop(device, proc);
    AudioDeviceDestroyIOProcID(device, proc);
}
