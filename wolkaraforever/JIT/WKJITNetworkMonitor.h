#pragma once
// WolkaraForever fork: watches what Built-in JIT depends on away from Wi-Fi - a usable Wi-Fi
// path, a usable mobile-data path (one Network.framework monitor per interface type, so a VPN
// does not hide them) and LocalDevVPN (the route to 10.7.0.1 leaves through a VPN tunnel). The
// change block runs on the main queue whenever one of them changes.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WKJITNetworkMonitor : NSObject
@property(nonatomic, readonly) BOOL wifi;
@property(nonatomic, readonly) BOOL cellular;
@property(nonatomic, readonly) BOOL vpn;
// Both interface types have reported at least once.
@property(nonatomic, readonly) BOOL known;
// For the log: the tunnel and the phone's address on it ("utun4 10.7.1.1"), or what the route
// to 10.7.0.1 uses instead ("none (pdp_ip0)", "none (no route)").
@property(nonatomic, readonly, copy) NSString *vpnDescription;
- (instancetype)initWithChange:(void (^)(void))change NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (void)start;
// Looks at the interfaces again (LocalDevVPN connecting changes no Wi-Fi or mobile-data path);
// runs the change block when the answer differs.
- (void)refreshVPN;
@end

NS_ASSUME_NONNULL_END
