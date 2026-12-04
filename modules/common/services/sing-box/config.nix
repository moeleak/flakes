{
  config,
  lib,
  pkgs,
  isLabServer,
  isLabClient,
}:

let
  internetOutbound = if isLabClient then "egress" else "proxy";
  labAddress = proxy.lab.address;
  labPort = proxy.lab.port;
  labDirectPort = proxy.lab.directPort;
  splitPort = 1081;

  # The campus learning portal. The campus DNS answers with its internal
  # address; its public one is unreachable from inside the campus.
  portalDomain = "learn.hibiuh.edu.cn";
  # The network's own DNS server. macOS's system DNS is sing-box itself
  # (networking.dns), so ask DHCP there.
  portalDns = if pkgs.stdenv.hostPlatform.isDarwin then "dns-dhcp" else "dns-local";

  secret = name: {
    _secret = config.sops.secrets.${name}.path;
  };

  proxy = import ../../../../lib/proxy.nix;
  dn42 = import ../../../../lib/dn42.nix;
  # Whether this machine is itself a node on DN42 (NixOS only).
  isDn42Node = (config.my.services.dn42 or null) != null;
  # Its own addresses there, for what sing-box sends there.
  dn42Bind =
    let
      node = dn42.nodes.${config.my.services.dn42.name};
    in
    {
      inet4_bind_address = node.ipv4;
      inet6_bind_address = node.ipv6;
    };

  # The VMs this machine runs (lib/vms.nix), whose traffic comes through here.
  # Each takes the rules below, but with its own `egress` as the proxy.
  vms = lib.filter (vm: vm.host == config.networking.hostName) (
    lib.attrValues (import ../../../../lib/vms.nix).vms
  );
  vmRules = lib.concatMap (
    vm:
    let
      source.source_ip_cidr = [ "${vm.address}/32" ];
    in
    map (rule: source // rule) [
      {
        ip_is_private = true;
        outbound = "direct";
      }
      {
        domain_suffix = [
          "leak.moe"
          "ts.cherr.cc"
          "office365.com"
        ];
        outbound = "direct";
      }
      {
        rule_set = [
          "geosite-cn"
          "geoip-cn"
        ];
        outbound = "direct";
      }
      { outbound = vm.egress; }
    ]
  ) vms;

  # VLESS with XTLS Vision, over sing-box's own TLS: uTLS's imitations of
  # browsers are themselves easy to tell apart.
  mkVless = node: {
    type = "vless";
    tag = node;
    server = proxy.nodes.${node}.host;
    server_port = proxy.vless.port;
    # Bootstrap the node without resolving it through the proxy itself.
    domain_resolver = "doh-cn";
    uuid = secret "sing-box-vless-uuid";
    inherit (proxy.vless) flow;
    packet_encoding = "xudp";
    tls = {
      enabled = true;
      server_name = proxy.nodes.${node}.host;
    };
  };

in
{
  log = {
    level = "info";
  };

  experimental = {
    clash_api = {
      external_controller = "localhost:9090";
      external_ui = "ui";
      external_ui_download_url = "https://github.com/MetaCubeX/Yacd-meta/archive/gh-pages.zip";
      # Downloads run before the local split inbound starts.
      external_ui_download_detour = "proxy";
    };
    cache_file = {
      enabled = true;
      store_fakeip = true;
    };
  };

  dns = {
    servers = [
      {
        type = "local";
        tag = "dns-local";
      }
      {
        type = "tailscale";
        tag = "dns-tailscale";
        endpoint = "tailscale-endpoint";
        accept_search_domain = true;
      }
      {
        type = "fakeip";
        tag = "fakeip";
        inet4_range = "198.18.0.0/15";
        inet6_range = "fc00::/18";
      }
      {
        type = "tcp";
        server = "8.8.8.8";
        server_port = 53;
        tag = "dns-google";
      }
      {
        type = "https";
        tag = "doh-cn";
        server = "1.12.12.12";
        server_port = 443;
        path = "/dns-query";
        headers = {
          Host = "doh.pub";
        };
        tls = {
          enabled = true;
          server_name = "doh.pub";
        };
      }
      {
        type = "https";
        tag = "doh-proxy";
        server = "1.1.1.1";
        server_port = 443;
        path = "/dns-query";
        headers = {
          Host = "cloudflare-dns.com";
        };
        tls = {
          enabled = true;
          server_name = "cloudflare-dns.com";
        };
        detour = internetOutbound;
      }
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
      {
        type = "dhcp";
        tag = "dns-dhcp";
      }
    ]
    ++ lib.optionals isDn42Node [
      (
        {
          # DN42's anycast recursive resolver, by BIRD's routes as
          # dn42-direct, for the names that come in to a node (route.rules).
          # The local server asks resolved on the default interface's link,
          # past its DN42 delegate.
          type = "udp";
          tag = "dns-dn42";
          server = "172.20.0.53";
        }
        // dn42Bind
      )
    ];

    rules = [
      {
        preferred_by = "dns-tailscale";
        action = "route";
        server = "dns-tailscale";
      }
    ]
    ++ lib.optionals isLabServer [
      {
        inbound = [ "lab-in" ];
        rule_set = [ "geosite-cn" ];
        server = "doh-cn";
      }
      {
        # Remote clients must never receive this server's private FakeIP mapping.
        inbound = [ "lab-in" ];
        server = "doh-proxy";
      }
    ]
    ++ [
      {
        # .local is multicast DNS's: no unicast server has those names, and
        # one asked for them should answer NXDOMAIN (RFC 6762, 22.1). macOS
        # also asks unicast DNS for a name with two labels or more before
        # .local, such as OrbStack's nixos.orb.local, and took the FakeIP
        # from here, which came before OrbStack's answer over mDNS and led
        # nowhere.
        domain_suffix = [ "local" ];
        action = "predefined";
        rcode = "NXDOMAIN";
      }
      {
        # No IPv6 for the portal: the campus network has none. An empty answer,
        # as a per-rule strategy cannot sit beside query_type rules in 1.14.
        domain_suffix = [ portalDomain ];
        query_type = [ "AAAA" ];
        action = "predefined";
      }
      {
        # The portal's real address, so that it is reached directly.
        domain_suffix = [ portalDomain ];
        server = portalDns;
      }
      {
        query_type = [
          "A"
          "AAAA"
        ];
        server = "fakeip";
      }
      {
        rule_set = [ "gfwlist" ];
        server = "doh-proxy";
      }
      {
        rule_set = [ "geosite-cn" ];
        server = if isLabClient then "doh-proxy" else "doh-cn";
      }
    ];

    final = "doh-proxy";
    # IPv6 is reached through the proxy (FakeIPs); the direct outbound and the
    # portal stay on IPv4.
    strategy = "prefer_ipv4";
  };

  endpoints = [
    (
      {
        type = "tailscale";
        tag = "tailscale-endpoint";
        auth_key = "";
        hostname = config.networking.hostName;
        domain_resolver = {
          # Keep Tailscale available when the Lab relay is unavailable.
          server = if isLabClient then "doh-cn" else "doh-proxy";
        };
      }
      // lib.optionalAttrs isDn42Node {
        # The port the node keeps off DN42 (lib/dn42.nix).
        listen_port = dn42.tailscalePort;
      }
    )
  ];
  inbounds = [
    (
      {
        type = "tun";
        tag = "tun-in";
        address = [
          "172.19.0.1/30"
          "fdfe:dcba:9876::1/126"
        ];
        mtu = 9000;
        auto_route = true;
        strict_route = true;
        stack = "system";
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        auto_redirect = true;
      }
      // lib.optionalAttrs isDn42Node {
        # BIRD's routes and its sessions (modules/nixos/services/dn42).
        route_exclude_address = dn42.ranges ++ [ "fe80::/10" ];
      }
    )
    {
      type = "direct";
      tag = "dns-in";
      listen = "127.0.0.1";
      listen_port = 53;
      network = "udp";
    }
  ]
  ++ lib.optionals isLabClient [
    {
      # Re-enter the local routing rules when egress selects split.
      type = "socks";
      tag = "split-in";
      listen = "127.0.0.1";
      listen_port = splitPort;
    }
  ]
  ++ lib.optionals isLabServer [
    {
      type = "shadowsocks";
      tag = "lab-in";
      listen = labAddress;
      listen_port = labPort;
      method = "2022-blake3-aes-128-gcm";
      password = secret "sing-box-lab-password";
      multiplex.enabled = true;
    }
    {
      type = "shadowsocks";
      tag = "lab-direct-in";
      listen = labAddress;
      listen_port = labDirectPort;
      method = "2022-blake3-aes-128-gcm";
      password = secret "sing-box-lab-password";
      multiplex.enabled = true;
    }
  ];

  outbounds = [
    {
      type = "selector";
      tag = "proxy";
      outbounds = [
        "an4"
        "as3"
        "direct"
      ];
      default = "an4";
    }
    {
      # The nodes on DN42 that are also proxy nodes, and, for Lab's clients,
      # Lab, to choose on campus: on DN42 itself and a hop away, it reaches
      # the peers in mainland China without going through Los Angeles. Off
      # campus it can't be reached, so it isn't the default.
      type = "selector";
      tag = "dn42";
      outbounds =
        lib.attrNames (lib.intersectAttrs proxy.nodes dn42.nodes) ++ lib.optional isLabClient "lab";
    }
    {
      type = "direct";
      tag = "direct";
      domain_resolver = {
        server = "doh-cn";
        strategy = "ipv4_only";
      };
    }
    {
      type = "block";
      tag = "block";
    }

    (mkVless "an4")
    (mkVless "as3")
  ]
  ++ lib.optionals isDn42Node [
    (
      {
        # DN42 by BIRD's routes, from the node's own addresses. Binding them
        # keeps sing-box from binding the default interface
        # (auto_detect_interface), which would take DN42 out of it.
        type = "direct";
        tag = "dn42-direct";
      }
      // dn42Bind
    )
  ]
  ++ lib.optionals isLabClient [
    {
      type = "selector";
      tag = "egress";
      outbounds = [
        "lab"
        "split"
        "proxy"
        "direct"
      ];
      default = "lab";
      interrupt_exist_connections = true;
    }
    {
      type = "socks";
      tag = "split";
      server = "127.0.0.1";
      server_port = splitPort;
      # Keep the local hop off the physical interface selected for Internet traffic.
      inet4_bind_address = "127.0.0.1";
    }
    {
      type = "shadowsocks";
      tag = "lab";
      server = labAddress;
      server_port = labPort;
      method = "2022-blake3-aes-128-gcm";
      password = secret "sing-box-lab-password";
      # auto_detect_interface dials this IP on the physical network, outside TUN.
      connect_timeout = "5s";
      multiplex = {
        enabled = true;
        protocol = "smux";
        max_connections = 4;
        min_streams = 4;
      };
    }
  ];

  route = {
    default_domain_resolver = {
      # Bootstrap proxy nodes and downloads without depending on the split inbound.
      server = if isLabClient then "doh-cn" else "doh-proxy";
    };

    rule_set = [
      {
        type = "remote";
        tag = "geosite-cn";
        format = "binary";
        url = "https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-cn.srs";
        # Rule sets are loaded before the local split inbound starts.
        http_client.detour = "proxy";
      }
      {
        type = "remote";
        tag = "geoip-cn";
        format = "binary";
        url = "https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set/geoip-cn.srs";
        http_client.detour = "proxy";
      }
      {
        type = "remote";
        tag = "gfwlist";
        format = "binary";
        url = "https://raw.githubusercontent.com/KaringX/karing-ruleset/sing/ACL4SSR/ProxyGFWlist.srs";
        http_client.detour = "proxy";
      }
    ];

    rules =
      lib.optionals isLabServer [
        {
          # Route even DNS directly before sniffing, DNS hijacking, or proxy rules.
          inbound = [ "lab-direct-in" ];
          action = "route";
          outbound = "direct";
        }
      ]
      ++ [
        {
          action = "sniff";
        }
        {
          protocol = "dns";
          action = "hijack-dns";
        }
        {
          network = "icmp";
          domain_regex = [ ".+" ];
          action = "resolve";
        }
        {
          preferred_by = [ "tailscale-endpoint" ];
          action = "route";
          outbound = "tailscale-endpoint";
        }
        {
          network = "icmp";
          action = "route";
          outbound = "direct";
        }
        {
          # Connections can still name the portal by domain (FakeIPs handed out
          # before, or what Lab relays): resolve it as the DNS rule does.
          domain_suffix = [ portalDomain ];
          action = "resolve";
          server = portalDns;
          strategy = "ipv4_only";
        }
        {
          # Reach the portal directly, before egress routing.
          domain_suffix = [ portalDomain ];
          outbound = "direct";
        }
      ]
      # DN42 through its nodes, before egress routing and the private
      # addresses (its ranges are private), by name or by address. A node
      # takes what comes in to it (Lab's clients) there itself, by BIRD's
      # routes, with the names from DN42's resolver.
      ++ lib.optionals isDn42Node [
        {
          domain_suffix = [ "dn42" ];
          action = "resolve";
          server = "dns-dn42";
        }
      ]
      ++ [
        {
          domain_suffix = [ "dn42" ];
          ip_cidr = dn42.routed;
          outbound = if isDn42Node then "dn42-direct" else "dn42";
        }
      ]
      # The VMs, before the rules of this machine's own traffic.
      ++ vmRules
      ++ lib.optionals isLabClient [
        {
          ip_is_private = true;
          outbound = "direct";
        }
        {
          domain_suffix = [
            "leak.moe"
            "ts.cherr.cc"
          ];
          outbound = "direct";
        }
        {
          process_name = [ "cs2.exe" ];
          outbound = "direct";
        }
        {
          # split-in continues through the local rules instead of entering egress again.
          type = "logical";
          mode = "and";
          rules = [
            {
              network = [
                "tcp"
                "udp"
              ];
            }
            {
              inbound = [ "split-in" ];
              invert = true;
            }
          ];
          outbound = "egress";
        }
      ]
      ++ [
        {
          domain_suffix = [
            "nixos.org"
            "updates.cdn-apple.com"
          ];
          outbound = "proxy";
        }
        {
          domain_suffix = [
            "leak.moe"
            "ts.cherr.cc"
            "office365.com"
          ];
          outbound = "direct";
        }
        {
          rule_set = [ "gfwlist" ];
          outbound = "proxy";
        }
        {
          ip_is_private = true;
          outbound = "direct";
        }
        {
          ip_cidr = [
            "103.97.201.87"
            "131.143.240.18"
          ];
          outbound = "direct";
        }
        {
          rule_set = [ "geosite-cn" ];
          outbound = "direct";
        }
        {
          rule_set = [ "geoip-cn" ];
          outbound = "direct";
        }
      ]
      ++ lib.optionals isLabClient [
        {
          inbound = [ "split-in" ];
          outbound = "proxy";
        }
      ];

    final = internetOutbound;
    auto_detect_interface = true;
  };
}
