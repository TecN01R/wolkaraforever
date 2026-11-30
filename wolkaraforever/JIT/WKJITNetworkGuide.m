#import "WKJITNetworkGuide.h"

WKJITGuideStep WKJITGuideStepFor(WKJITNetworkState state) {
    BOOL online = state.wifi || state.cellular;
    if (state.jitReady) return online ? WKJITGuideStepNone : WKJITGuideStepTurnOffAirplane;
    // On Wi-Fi the usual quiet preparation works; its failures are reported as before.
    if (state.wifi) return WKJITGuideStepNone;
    if (state.cellular) return state.vpn ? WKJITGuideStepTurnOnAirplane : WKJITGuideStepConnectVPNThenAirplane;
    return state.vpn ? WKJITGuideStepEnabling : WKJITGuideStepConnectVPN;
}

NSString *WKJITGuideStepName(WKJITGuideStep step) {
    switch (step) {
        case WKJITGuideStepNone: return @"none";
        case WKJITGuideStepConnectVPNThenAirplane: return @"connect-vpn-then-airplane";
        case WKJITGuideStepTurnOnAirplane: return @"airplane-on";
        case WKJITGuideStepConnectVPN: return @"connect-vpn";
        case WKJITGuideStepEnabling: return @"enabling";
        case WKJITGuideStepTurnOffAirplane: return @"airplane-off";
    }
    return @"unknown";
}

BOOL WKJITGuideStepWantsAttempt(WKJITGuideStep step) { return step == WKJITGuideStepEnabling; }

BOOL WKJITAddressIsLocalDevVPN(uint32_t address) { return (address & 0xFFFFFF00u) == 0x0A070000u; }
