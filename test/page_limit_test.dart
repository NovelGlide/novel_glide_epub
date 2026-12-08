import 'package:novel_glide_epub/src/ci_smoke/page_limit.dart';
import 'package:test/test.dart';

void main() {
  test('includes the last page and excludes the following page', () {
    const PageLimit limit = PageLimit();
    expect(limit.includes(4, 4), isTrue);
    expect(limit.includes(5, 4), isFalse);
  });
}
