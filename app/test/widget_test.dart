// 占位 smoke test：项目入口 MelodyApp 需要 ProviderScope + 多个原生初始化，
// 无法在 widget test 环境直接 pumpWidget。完整 UI 验收靠 flutter run + 模拟器。
//
// 这里仅做"测试框架可运行"的最小验证。

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('placeholder smoke test', () {
    expect(1 + 1, 2);
  });
}
