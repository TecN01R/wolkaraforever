#import "WKJITNetworkMonitor.h"
#import "WKJITNetworkGuide.h"
#import <Network/Network.h>
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>

// The first interface carrying a LocalDevVPN address, as "name address", or nil.
static NSString *LocalDevVPNInterface(void) {
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0) return nil;
    NSString *found = nil;
    for (struct ifaddrs *entry = list; entry && !found; entry = entry->ifa_next) {
        if (!entry->ifa_addr || entry->ifa_addr->sa_family != AF_INET || !(entry->ifa_flags & IFF_UP)) continue;
        struct in_addr address = ((struct sockaddr_in *)(void *)entry->ifa_addr)->sin_addr;
        if (!WKJITAddressIsLocalDevVPN(ntohl(address.s_addr))) continue;
        char text[INET_ADDRSTRLEN] = "";
        inet_ntop(AF_INET, &address, text, sizeof text);
        found = [NSString stringWithFormat:@"%s %s", entry->ifa_name, text];
    }
    freeifaddrs(list);
    return found;
}

@implementation WKJITNetworkMonitor {
    nw_path_monitor_t _wifiMonitor, _cellularMonitor;
    void (^_change)(void);
    BOOL _wifiKnown, _cellularKnown;
}

- (instancetype)initWithChange:(void (^)(void))change {
    if ((self = [super init])) { _change = [change copy]; _vpnDescription = @"none"; }
    return self;
}

- (void)dealloc {
    if (_wifiMonitor) nw_path_monitor_cancel(_wifiMonitor);
    if (_cellularMonitor) nw_path_monitor_cancel(_cellularMonitor);
}

- (BOOL)known { return _wifiKnown && _cellularKnown; }

- (void)start {
    if (_wifiMonitor) return;
    __weak WKJITNetworkMonitor *weakSelf = self;
    _wifiMonitor = nw_path_monitor_create_with_type(nw_interface_type_wifi);
    _cellularMonitor = nw_path_monitor_create_with_type(nw_interface_type_cellular);
    nw_path_monitor_set_queue(_wifiMonitor, dispatch_get_main_queue());
    nw_path_monitor_set_queue(_cellularMonitor, dispatch_get_main_queue());
    nw_path_monitor_set_update_handler(_wifiMonitor, ^(nw_path_t path) { [weakSelf path:path isWifi:YES]; });
    nw_path_monitor_set_update_handler(_cellularMonitor, ^(nw_path_t path) { [weakSelf path:path isWifi:NO]; });
    [self readVPN];
    nw_path_monitor_start(_wifiMonitor);
    nw_path_monitor_start(_cellularMonitor);
}

- (void)path:(nw_path_t)path isWifi:(BOOL)isWifi {
    BOOL usable = nw_path_get_status(path) == nw_path_status_satisfied;
    BOOL changed;
    if (isWifi) { changed = !_wifiKnown || usable != _wifi; _wifiKnown = YES; _wifi = usable; }
    else { changed = !_cellularKnown || usable != _cellular; _cellularKnown = YES; _cellular = usable; }
    changed = [self readVPN] || changed;
    if (changed && _change) _change();
}

// Returns whether the VPN state changed.
- (BOOL)readVPN {
    NSString *interface = LocalDevVPNInterface();
    BOOL vpn = interface != nil;
    BOOL changed = vpn != _vpn;
    _vpn = vpn;
    _vpnDescription = interface ?: @"none";
    return changed;
}

- (void)refreshVPN {
    if ([self readVPN] && _change) _change();
}

@end
