/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Klash Network Extension: runs the mihomo core on the system-created utun
// interface and answers the app's klashCall requests, which the app relays
// through NETunnelProviderSession (src/core/VpnController_ios.mm).

#import <NetworkExtension/NetworkExtension.h>

#include <net/if.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <string.h>
#include <unistd.h>

#include "klash_core.h"

// From <sys/sys_domain.h> and <net/if_utun.h>, which the iOS SDK does
// not ship (the same values WireGuard's iOS client uses)
#ifndef SYSPROTO_CONTROL
#define SYSPROTO_CONTROL 2
#endif
#ifndef UTUN_OPT_IFNAME
#define UTUN_OPT_IFNAME 2
#endif

// The interface's private ranges; the DNS address is answered by the
// core's dns-hijack, it does not need to exist (same as on Android)
static NSString *const kAddress4 = @"172.19.0.1";
static NSString *const kDns4 = @"172.19.0.2";
static NSString *const kAddress6 = @"fdfe:dcba:9876::1";
// Stay clear of the extension memory cap (~50 MiB)
static const int kMemoryLimitMB = 40;

@interface PacketTunnelProvider : NEPacketTunnelProvider
@end

@implementation PacketTunnelProvider

// One JSON request to the in-process core
static NSDictionary *KlashCall(NSDictionary *request)
{
    NSData *json = [NSJSONSerialization dataWithJSONObject:request options:0 error:nil];
    NSString *text = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    char *response = klashCall((char *)text.UTF8String);
    NSData *data = [NSData dataWithBytes:response length:strlen(response)];
    klashFree(response);
    NSDictionary *result = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [result isKindOfClass:[NSDictionary class]] ? result : @{@"ok" : @NO, @"error" : @"bad core response"};
}

// NEPacketTunnelFlow exposes no descriptor; the utun socket is the one
// file descriptor in this process that answers UTUN_OPT_IFNAME
static int FindTunnelDescriptor(void)
{
    char name[IFNAMSIZ];
    for (int fd = 0; fd < 1024; ++fd) {
        socklen_t length = sizeof(name);
        if (getsockopt(fd, SYSPROTO_CONTROL, UTUN_OPT_IFNAME, name, &length) == 0
            && strncmp(name, "utun", 4) == 0) {
            return fd;
        }
    }
    return -1;
}

- (void)startTunnelWithOptions:(NSDictionary<NSString *, NSObject *> *)options
             completionHandler:(void (^)(NSError *))completionHandler
{
    NSString *config = (NSString *)options[@"config"];
    NSString *home = (NSString *)options[@"home"];
    if (config.length == 0 || home.length == 0) {
        // Started from Settings without the app: no profile to load
        completionHandler([self errorWithText:@"Open Klash to connect"]);
        return;
    }

    NEPacketTunnelNetworkSettings *settings =
        [[NEPacketTunnelNetworkSettings alloc] initWithTunnelRemoteAddress:@"127.0.0.1"];
    settings.MTU = @9000;

    NEIPv4Settings *v4 = [[NEIPv4Settings alloc] initWithAddresses:@[ kAddress4 ]
                                                       subnetMasks:@[ @"255.255.255.252" ]];
    v4.includedRoutes = @[ [NEIPv4Route defaultRoute] ];
    settings.IPv4Settings = v4;

    // The IPv6 default route rides the tunnel like the IPv4 one: left
    // out, the OS sends v6 around the tunnel and traffic leaks past the
    // core. Whether AAAA records resolve at all is the core's own ipv6
    // setting, not the tunnel's business.
    NEIPv6Settings *v6 = [[NEIPv6Settings alloc] initWithAddresses:@[ kAddress6 ]
                                              networkPrefixLengths:@[ @126 ]];
    v6.includedRoutes = @[ [NEIPv6Route defaultRoute] ];
    settings.IPv6Settings = v6;

    NEDNSSettings *dns = [[NEDNSSettings alloc] initWithServers:@[ kDns4 ]];
    // Empty match domain: every query goes to the tunnel's resolver
    dns.matchDomains = @[ @"" ];
    settings.DNSSettings = dns;

    __weak PacketTunnelProvider *weakSelf = self;
    [self setTunnelNetworkSettings:settings
                 completionHandler:^(NSError *error) {
                     PacketTunnelProvider *strongSelf = weakSelf;
                     if (error || !strongSelf) {
                         completionHandler(error);
                         return;
                     }
                     completionHandler([strongSelf startCoreWithConfig:config home:home]);
                 }];
}

- (NSError *)startCoreWithConfig:(NSString *)config home:(NSString *)home
{
    const int fd = FindTunnelDescriptor();
    if (fd < 0) {
        return [self errorWithText:@"Cannot find the tunnel interface"];
    }

    NSDictionary *init = KlashCall(@{
        @"method" : @"core.init",
        @"params" : @{@"home" : home, @"memoryLimitMB" : @(kMemoryLimitMB)},
    });
    if (![init[@"ok"] boolValue]) {
        return [self errorWithText:init[@"error"]];
    }

    // The app stops its own local core first; a busy port still falls back
    NSDictionary *start = KlashCall(@{
        @"method" : @"core.start",
        @"params" : @{@"config" : config, @"checkPort" : @YES, @"tunFd" : @(fd)},
    });
    if (![start[@"ok"] boolValue]) {
        return [self errorWithText:start[@"error"]];
    }
    return nil;
}

- (void)stopTunnelWithReason:(NEProviderStopReason)reason completionHandler:(void (^)(void))completionHandler
{
    KlashCall(@{@"method" : @"core.stop"});
    completionHandler();
}

// The app's relayed klashCall: the message is the JSON request, the reply
// the JSON response, byte for byte what the in-app transport exchanges
- (void)handleAppMessage:(NSData *)messageData completionHandler:(void (^)(NSData *))completionHandler
{
    if (!completionHandler) {
        return;
    }
    NSMutableData *request = [messageData mutableCopy];
    [request appendBytes:"\0" length:1];
    char *response = klashCall((char *)request.bytes);
    NSData *reply = [NSData dataWithBytes:response length:strlen(response)];
    klashFree(response);
    completionHandler(reply);
}

- (NSError *)errorWithText:(NSString *)text
{
    return [NSError errorWithDomain:@"org.maui.klash.tunnel"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey : text ?: @"unknown error"}];
}

@end
