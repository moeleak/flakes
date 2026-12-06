# The IX of AS4242420091 (YUKIFIA-AS), at its US hub: https://dn42.yukifia.moe/.
# Its Auto Peer took as3's key and gave the tunnel's addresses, the VXLAN and
# ours on the peering LAN, which its hubs in Singapore and France are on
# too. Its route servers take only a member's own networks, a path of one AS
# with valid ROAs. Only the US one has a session with us: France's (::253)
# and Singapore's (::254) reset ours. The hub's name has only an IPv6
# address, 10 ms away.
{
  asn = 4242420091;
  endpoint = "ipv6.us-ix.dn42.yukifia.moe:91";
  publicKey = "422K+p49Uloz1myEfyyh+OiJKYQ2ck84ffIT4zd9vEw=";
  address = "10.91.255.171/24";
  hub = "10.91.255.1";
  vni = 10092;
  vxlanPort = 4790;
  mtu = 1280;
  lanAddress = "fdf2:68c0:f06c:abcd:3::3507/64";
  routeServers = {
    us = "fdf2:68c0:f06c:abcd::252";
  };
}
