import 'package:flutter_test/flutter_test.dart';
import 'package:sync_images_ali/models/sync_progress.dart';

void main() {
  test('parses skopeo / sync-one.sh log lines', () {
    const logs = '''
shard 0/3 images=2 parallel=3
==== nginx:latest -> registry.cn-hangzhou.aliyuncs.com/kkun/nginx:latest (linux/amd64) ====
SKIP same digest sha256:abc
==== alpine -> registry.cn-hangzhou.aliyuncs.com/kkun/alpine:latest (linux/amd64) ====
OK sha256:def -> registry.cn-hangzhou.aliyuncs.com/kkun/alpine:latest
==== broken -> registry.cn-hangzhou.aliyuncs.com/kkun/broken:latest (linux/amd64) ====
ERROR: cannot inspect source broken
==== running -> registry.cn-hangzhou.aliyuncs.com/kkun/running:1.0 (linux/amd64) ====
''';
    final r = SyncLogParser.parse(logs);
    expect(r.skipped, 1);
    expect(r.ok, 1);
    expect(r.failed, 1);
    expect(r.completed, 3);
    expect(r.current?.source, 'running');
    expect(r.current?.dest, contains('running:1.0'));
    expect(r.current?.tag, '1.0');
    expect(r.shardImageHint, 2);
  });

  test('percent uses completed / total', () {
    const p = SyncProgress(
      active: true,
      step: SyncStep.running,
      completed: 3,
      total: 10,
    );
    expect(p.percent, closeTo(0.3, 0.001));
    expect(p.percentLabel, '30%');
    expect(p.stepLabel, '正在同步');
    expect(
      p.copyWith(networkUnstable: true).stepLabel,
      '当前网络连接不稳定',
    );
  });
}
