// WolkaraForever fork: the Built-in JIT network guide's decisions. Foundation only.
#import <Foundation/Foundation.h>
#import "../launcher/App/WKJITNetworkGuide.h"
#include <stdio.h>

static int failures = 0, checks = 0;
#define CHECK(condition, description) do { checks++; \
    if (!(condition)) { failures++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, description); } } while (0)

static WKJITGuideStep Step(BOOL jit, BOOL wifi, BOOL cellular, BOOL vpn) {
    return WKJITGuideStepFor((WKJITNetworkState){ .jitReady = jit, .wifi = wifi, .cellular = cellular, .vpn = vpn });
}

int main(void) {
    @autoreleasepool {
        // On Wi-Fi nothing is shown, with or without JIT, with or without mobile data.
        for (int jit = 0; jit < 2; jit++) for (int cell = 0; cell < 2; cell++) for (int vpn = 0; vpn < 2; vpn++)
            CHECK(Step(jit, YES, cell, vpn) == WKJITGuideStepNone, "Wi-Fi: no guide");
        // Mobile data, no JIT: LocalDevVPN first, then Airplane Mode.
        CHECK(Step(NO, NO, YES, NO) == WKJITGuideStepConnectVPNThenAirplane, "data, no VPN");
        CHECK(Step(NO, NO, YES, YES) == WKJITGuideStepTurnOnAirplane, "data, VPN");
        // Offline (Airplane Mode), no JIT.
        CHECK(Step(NO, NO, NO, NO) == WKJITGuideStepConnectVPN, "offline, no VPN");
        CHECK(Step(NO, NO, NO, YES) == WKJITGuideStepEnabling, "offline, VPN");
        // JIT ready: stay until online again; online is fine whatever the VPN does.
        CHECK(Step(YES, NO, NO, YES) == WKJITGuideStepTurnOffAirplane, "ready, offline");
        CHECK(Step(YES, NO, NO, NO) == WKJITGuideStepTurnOffAirplane, "ready, offline, VPN gone");
        CHECK(Step(YES, NO, YES, NO) == WKJITGuideStepNone, "ready, data");
        CHECK(Step(YES, NO, YES, YES) == WKJITGuideStepNone, "ready, data, VPN");
        // Only the enabling step attempts.
        CHECK(WKJITGuideStepWantsAttempt(WKJITGuideStepEnabling), "enabling attempts");
        WKJITGuideStep others[] = { WKJITGuideStepNone, WKJITGuideStepConnectVPNThenAirplane, WKJITGuideStepTurnOnAirplane,
                                    WKJITGuideStepConnectVPN, WKJITGuideStepTurnOffAirplane };
        for (size_t i = 0; i < sizeof others / sizeof *others; i++)
            CHECK(!WKJITGuideStepWantsAttempt(others[i]), "only enabling attempts");
        // Names for the log are distinct.
        NSMutableSet *names = [NSMutableSet set];
        for (WKJITGuideStep step = WKJITGuideStepNone; step <= WKJITGuideStepTurnOffAirplane; step++)
            [names addObject:WKJITGuideStepName(step)];
        CHECK(names.count == 6, "distinct step names");
        // LocalDevVPN's addresses.
        CHECK(WKJITAddressIsLocalDevVPN(0x0A070000u), "10.7.0.0");
        CHECK(WKJITAddressIsLocalDevVPN(0x0A070002u), "10.7.0.2");
        CHECK(WKJITAddressIsLocalDevVPN(0x0A0700FFu), "10.7.0.255");
        CHECK(!WKJITAddressIsLocalDevVPN(0x0A070100u), "10.7.1.0");
        CHECK(!WKJITAddressIsLocalDevVPN(0xC0A80102u), "192.168.1.2");
        CHECK(!WKJITAddressIsLocalDevVPN(0x0A000001u), "10.0.0.1");
    }
    printf("%s: %d of %d checks\n", failures ? "FAIL" : "PASS", checks - failures, checks);
    return failures ? 1 : 0;
}
