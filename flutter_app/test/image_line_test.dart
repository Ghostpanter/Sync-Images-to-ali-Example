import 'package:flutter_test/flutter_test.dart';
import 'package:sync_images_ali/models/app_config.dart';

void main() {
  test('parse image lines', () {
    expect(ImageLine.parse('# comment'), isNull);
    expect(ImageLine.parse(''), isNull);
    final a = ImageLine.parse('nginx:latest')!;
    expect(a.source, 'nginx:latest');
    expect(a.destName, isNull);
    expect(a.acrRepoName, 'nginx');
    expect(a.acrTag, 'latest');
    final b = ImageLine.parse('linuxserver/chromium chromium:1')!;
    expect(b.source, 'linuxserver/chromium');
    expect(b.destName, 'chromium:1');
    expect(b.acrRepoName, 'chromium');
    expect(b.acrTag, '1');
  });
}
