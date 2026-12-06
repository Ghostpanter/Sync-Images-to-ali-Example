import 'dart:async';
import 'dart:io';

/// User-facing copy when the transport itself is flaky.
const kNetworkUnstableMessage = '当前网络连接不稳定';

class NetworkUnstableException implements Exception {
  const NetworkUnstableException();

  String get message => kNetworkUnstableMessage;

  @override
  String toString() => kNetworkUnstableMessage;
}

/// HTTP statuses that usually mean a flaky gateway or dropped connection,
/// not a deterministic API/business error.
bool isUnstableHttpStatus(int? code) {
  return code == 408 ||
      code == 425 ||
      code == 429 ||
      code == 500 ||
      code == 502 ||
      code == 503 ||
      code == 504 ||
      code == 522 ||
      code == 524;
}

bool isUnstableNetwork(Object error) {
  if (error is NetworkUnstableException) return true;
  if (error is TimeoutException) return true;
  if (error is SocketException) return true;
  if (error is HandshakeException) return true;
  if (error is TlsException) return true;
  if (error is CertificateException) return true;
  if (error is HttpException) return true;
  if (error is OSError) return true;

  final s = error.toString().toLowerCase();
  const needles = [
    'socketexception',
    'timeoutexception',
    'failed host lookup',
    'no address associated',
    'connection refused',
    'connection reset',
    'connection closed',
    'connection abort',
    'connection terminated',
    'broken pipe',
    'network is unreachable',
    'network unreachable',
    'software caused connection abort',
    'connection timed out',
    'timed out',
    'timeout',
    'clientexception',
    'handshake',
    'connection prematurely closed',
    'failed to fetch',
    'xmlhttprequest',
  ];
  for (final n in needles) {
    if (s.contains(n)) return true;
  }
  return false;
}

/// Map any thrown object to a Chinese message for the UI.
/// Transport failures always become [kNetworkUnstableMessage].
String userFacingError(Object error) {
  if (isUnstableNetwork(error)) return kNetworkUnstableMessage;
  if (error is NetworkUnstableException) return kNetworkUnstableMessage;
  try {
    final dynamic d = error;
    final msg = d.message;
    if (msg is String && msg.trim().isNotEmpty) return msg;
  } catch (_) {}
  return error.toString();
}

Future<T> withNetworkGuard<T>(
  Future<T> Function() action, {
  Duration timeout = const Duration(seconds: 25),
}) async {
  try {
    return await action().timeout(timeout);
  } on NetworkUnstableException {
    rethrow;
  } catch (e) {
    if (isUnstableNetwork(e)) {
      throw const NetworkUnstableException();
    }
    rethrow;
  }
}
