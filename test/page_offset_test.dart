import 'package:novel_glide_epub/src/ci_smoke/page_offset.dart';
import 'package:test/test.dart';

void main() {
  test('advances a page by the specified offset', () {
    expect(const PageOffset().advance(3, 2), 5);
  });
}
