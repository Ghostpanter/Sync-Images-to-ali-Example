import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sync_images_ali/services/network_errors.dart';

void main() {
  test('unstable transport maps to the Chinese message', () {
    expect(userFacingError(const SocketException('Failed host lookup')),
        kNetworkUnstableMessage);
    expect(userFacingError(TimeoutException('timed out')), kNetworkUnstableMessage);
    expect(userFacingError(const HandshakeException('handshake')),
        kNetworkUnstableMessage);
    expect(userFacingError(const NetworkUnstableException()),
        kNetworkUnstableMessage);
    expect(isUnstableHttpStatus(502), isTrue);
    expect(isUnstableHttpStatus(503), isTrue);
    expect(isUnstableHttpStatus(504), isTrue);
    expect(isUnstableHttpStatus(404), isFalse);
  });

  test('business errors are not rewritten', () {
    expect(userFacingError(FormatException('bad json')), contains('bad json'));
  });
}
