#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <math.h>
#include <string.h>

static inline bool huayuarc_islandbarfit_matchesDevice(const char *hardware, long major) {
    return major == 17 && hardware && strcmp(hardware, "iPhone16,1") == 0;
}

// 1290 × 2796 at scale 3; nativeBounds may continue to describe the physical panel.
static inline bool huayuarc_islandbarfit_matchesCanvas(double width, double height, double scale) {
    return fabs(width - 430.0) <= 0.5 && fabs(height - 932.0) <= 0.5 && fabs(scale - 3.0) <= 0.01;
}

// All callers are on the main thread; a stale completion never updates the bar.
typedef struct {
    uint64_t generation;
    bool pending;
} HuayuarcIslandBarFitGate;

static inline uint64_t huayuarc_islandbarfit_scheduleGate(HuayuarcIslandBarFitGate *gate) {
    if (gate->pending) return 0;
    gate->pending = true;
    return ++gate->generation;
}

static inline void huayuarc_islandbarfit_cancelGate(HuayuarcIslandBarFitGate *gate) {
    ++gate->generation;
    gate->pending = false;
}

static inline bool huayuarc_islandbarfit_gateIsCurrent(const HuayuarcIslandBarFitGate *gate, uint64_t ticket) {
    return gate->pending && ticket != 0 && ticket == gate->generation;
}

static inline bool huayuarc_islandbarfit_consumeGate(HuayuarcIslandBarFitGate *gate, uint64_t ticket) {
    if (!huayuarc_islandbarfit_gateIsCurrent(gate, ticket)) return false;
    gate->pending = false;
    return true;
}
