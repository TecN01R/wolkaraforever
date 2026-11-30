#pragma once
// WolkaraForever fork: what the launcher tells the player about Built-in JIT and the network.
//
// Built-in JIT reaches the phone's own pairing service through LocalDevVPN. On Wi-Fi that works;
// on mobile data alone it times out (the service is not listening), and community reports say
// it works in Airplane Mode. JIT is only needed for the few seconds it takes to prepare: after
// that the session keeps it with no network at all. So away from Wi-Fi the player is walked
// through: connect LocalDevVPN, Airplane Mode on, JIT prepares, Airplane Mode off, play.
//
// Foundation only, so the decisions are tested on the Mac (tests/test_jit_network_guide.m).
#import <Foundation/Foundation.h>
#include <stdint.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WKJITGuideStep) {
    WKJITGuideStepNone,                    // nothing to say: on Wi-Fi, or JIT ready and online
    WKJITGuideStepConnectVPNThenAirplane,  // mobile data, LocalDevVPN off, no JIT yet
    WKJITGuideStepTurnOnAirplane,          // mobile data, LocalDevVPN on, no JIT yet
    WKJITGuideStepConnectVPN,              // offline (Airplane Mode), LocalDevVPN off, no JIT yet
    WKJITGuideStepEnabling,                // offline, LocalDevVPN on, JIT being prepared
    WKJITGuideStepTurnOffAirplane,         // JIT ready, still offline
};

typedef struct {
    BOOL jitReady;   // this session's executable memory is prepared
    BOOL wifi;       // a usable Wi-Fi path (joined to a network, not just the radio on)
    BOOL cellular;   // a usable mobile-data path
    BOOL vpn;        // LocalDevVPN's interface is up
} WKJITNetworkState;

WKJITGuideStep WKJITGuideStepFor(WKJITNetworkState state);
// A short name for the log.
NSString *WKJITGuideStepName(WKJITGuideStep step);
// Whether the launcher should keep trying to prepare JIT in this step.
BOOL WKJITGuideStepWantsAttempt(WKJITGuideStep step);
// Whether an interface name is a VPN tunnel's ("utun" and a number). LocalDevVPN counts as up when
// the route to 10.7.0.1, where the helper reaches the phone itself, leaves through one; its own
// address on that tunnel is configurable (10.7.1.1 by default), so it is not what is checked.
BOOL WKJITInterfaceIsTunnel(const char *_Nullable name);

NS_ASSUME_NONNULL_END
