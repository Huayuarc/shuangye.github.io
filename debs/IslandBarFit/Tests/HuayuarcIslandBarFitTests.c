#include <assert.h>
#include <stdio.h>
#include "HuayuarcIslandBarFitGate.h"

int main(void) {
    assert(huayuarc_islandbarfit_matchesDevice("iPhone16,1", 17));
    assert(!huayuarc_islandbarfit_matchesDevice("iPhone16,2", 17));
    assert(!huayuarc_islandbarfit_matchesDevice("iPhone15,2", 16));
    assert(!huayuarc_islandbarfit_matchesDevice("iPhone16,1", 18));
    assert(!huayuarc_islandbarfit_matchesDevice(NULL, 17));
    assert(huayuarc_islandbarfit_matchesCanvas(430, 932, 3));
    assert(!huayuarc_islandbarfit_matchesCanvas(393, 852, 3));
    assert(!huayuarc_islandbarfit_matchesCanvas(932, 430, 3));
    assert(!huayuarc_islandbarfit_matchesCanvas(430, 932, 2));
    assert(!huayuarc_islandbarfit_matchesCanvas(NAN, 932, 3));
    HuayuarcIslandBarFitGate gate = {0};
    assert(!huayuarc_islandbarfit_consumeGate(&gate, 0));
    uint64_t first = huayuarc_islandbarfit_scheduleGate(&gate);
    assert(first && huayuarc_islandbarfit_scheduleGate(&gate) == 0);
    huayuarc_islandbarfit_cancelGate(&gate);
    assert(!huayuarc_islandbarfit_consumeGate(&gate, first));
    uint64_t second = huayuarc_islandbarfit_scheduleGate(&gate);
    assert(second && second != first);
    assert(!huayuarc_islandbarfit_consumeGate(&gate, first));
    assert(huayuarc_islandbarfit_consumeGate(&gate, second));
    assert(!huayuarc_islandbarfit_consumeGate(&gate, second));
    puts("Device, canvas and transition gate tests passed.");
}
