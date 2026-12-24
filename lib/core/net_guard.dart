import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Network guard (SSRF / cleartext): classifies hosts as public or local
/// (loopback, private LAN, link-local, CGNAT, multicast, unspecified,
/// unique-local IPv6) and decides when plain `http` is acceptable.

/// Resolves a host name to its addresses (injectable for tests).
typedef HostLookup = Future<List<InternetAddress>> Function(String host);

Future<List<InternetAddress>> _systemLookup(String host) => InternetAddress.lookup(host);

/// True for an address that is not on the public internet.
bool isLocalAddress(InternetAddress a) {
  var b = a.rawAddress;
  if (a.type == InternetAddressType.IPv6) {
    // IPv4-mapped (::ffff:a.b.c.d) and IPv4-compatible: judge the IPv4 part.
    final mapped = b.length == 16 && b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
    if (mapped) {
      b = b.sublist(12);
    } else {
      if (b.every((x) => x == 0)) return true; // ::
      if (b.sublist(0, 15).every((x) => x == 0) && b[15] == 1) return true; // ::1
      if ((b[0] & 0xfe) == 0xfc) return true; // fc00::/7 unique local
      if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true; // fe80::/10 link-local
      if (b[0] == 0xff) return true; // multicast
      return false;
    }
  }
  if (b.length != 4) return true;
  final o0 = b[0], o1 = b[1];
  return o0 == 0 || // 0.0.0.0/8
      o0 == 10 || // 10/8
      o0 == 127 || // loopback
      (o0 == 100 && o1 >= 64 && o1 < 128) || // 100.64/10 CGNAT
      (o0 == 169 && o1 == 254) || // link-local
      (o0 == 172 && o1 >= 16 && o1 < 32) || // 172.16/12
      (o0 == 192 && o1 == 168) || // 192.168/16
      (o0 == 192 && o1 == 0 && b[2] == 0) || // 192.0.0/24
      (o0 == 198 && (o1 == 18 || o1 == 19)) || // benchmarking
      o0 >= 224; // multicast + reserved + broadcast
}

/// True when [host] is obviously local without a DNS lookup: `localhost`,
/// `*.local`, or a literal local IP.
bool isLocalHostLiteral(String host) {
  final h = host.toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
  if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) return true;
  final ip = InternetAddress.tryParse(h);
  return ip != null && isLocalAddress(ip);
}

/// True if [host] is, or resolves to, a local address. A name that does not
/// resolve counts as public (the request will fail on its own).
Future<bool> isLocalHost(String host, {HostLookup? lookup}) async {
  if (isLocalHostLiteral(host)) return true;
  final h = host.replaceAll(RegExp(r'^\[|\]$'), '');
  if (InternetAddress.tryParse(h) != null) return false;
  try {
    final addrs = await (lookup ?? _systemLookup)(h).timeout(const Duration(seconds: 8));
    return addrs.any(isLocalAddress);
  } catch (_) {
    return false;
  }
}

/// Plain `http` is accepted only for local hosts (loopback, LAN, `.local`);
/// everything else must be `https`. Returns null when [u] is fine, else why not.
String? insecureEndpointReason(Uri u) {
  if (u.scheme == 'https') return null;
  if (u.scheme == 'http') {
    return isLocalHostLiteral(u.host) ? null : 'plain http is only allowed for local addresses; use https for ${u.host}';
  }
  return 'unsupported URL scheme "${u.scheme}"';
}

/// Body size cap for pages read by tools.
const kMaxFetchBytes = 5 * 1024 * 1024;

/// Reads at most [max] bytes of [stream]; stops (and cancels it) beyond that.
/// Returns the bytes and whether the body was cut.
Future<(List<int>, bool)> readCapped(Stream<List<int>> stream, {int max = kMaxFetchBytes}) async {
  final out = BytesBuilder(copy: false);
  var cut = false;
  await for (final chunk in stream) {
    final room = max - out.length;
    if (chunk.length > room) {
      if (room > 0) out.add(chunk.sublist(0, room));
      cut = true;
      break;
    }
    out.add(chunk);
  }
  return (out.takeBytes(), cut);
}
