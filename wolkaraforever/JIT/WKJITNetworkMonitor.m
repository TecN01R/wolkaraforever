#import "WKJITNetworkMonitor.h"
#import "WKJITNetworkGuide.h"
#import <Network/Network.h>
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

// The interface the route to LocalDevVPN's peer (10.7.0.1, where the helper reaches the phone
// itself) leaves through, and the phone's address on it. A UDP socket's connect() only chooses
// the route and the source address: nothing is sent.
static NSString *RouteToLocalDevVPNPeer(BOOL *tunnel) {
    *tunnel = NO;
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return @"no socket";
    struct sockaddr_in peer = { .sin_len = sizeof peer, .sin_family = AF_INET, .sin_port = htons(49152) };
    inet_pton(AF_INET, "10.7.0.1", &peer.sin_addr);
    struct sockaddr_in local = { 0 };
    socklen_t length = sizeof local;
    BOOL routed = connect(fd, (struct sockaddr *)&peer, sizeof peer) == 0 &&
                  getsockname(fd, (struct sockaddr *)&local, &length) == 0;
    close(fd);
    if (!routed) return @"no route";
    char text[INET_ADDRSTRLEN] = "";
    inet_ntop(AF_INET, &local.sin_addr, text, sizeof text);
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0) return [NSString stringWithFormat:@"? %s", text];
    NSString *found = nil;
    for (struct ifaddrs *entry = list; entry && !found; entry = entry->ifa_next) {
        if (!entry->ifa_addr || entry->ifa_addr->sa_family != AF_INET) continue;
        if (((struct sockaddr_in *)(void *)entry->ifa_addr)->sin_addr.s_addr != local.sin_addr.s_addr) continue;
        *tunnel = WKJITInterfaceIsTunnel(entry->ifa_name) && (entry->ifa_flags & IFF_UP);
        found = [NSString stringWithFormat:@"%s %s", entry->ifa_name, text];
    }
    freeifaddrs(list);
    return found ?: [NSString stringWithFormat:@"? %s", text];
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
    BOOL vpn = NO;
    NSString *route = RouteToLocalDevVPNPeer(&vpn);
    BOOL changed = vpn != _vpn;
    _vpn = vpn;
    _vpnDescription = vpn ? route : [NSString stringWithFormat:@"none (%@)", route];
    return changed;
}

- (void)refreshVPN {
    if ([self readVPN] && _change) _change();
}

@end
