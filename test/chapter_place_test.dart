// Where a chapter sits in its book: the manifest item and spine position a
// navigation link names, and the place of the link's anchor inside the file.
//
// Every case opens a synthetic book through `EpubReader.openBook`, as a caller
// does: EPUB 2, but for TC-CP-9.
import 'package:novel_glide_epub/novel_glide_epub.dart';
import 'package:test/test.dart';

import 'support/epub_fixture.dart';

const String _xhtmlType = 'application/xhtml+xml';

String _buildItem(String id, String href, {String type = _xhtmlType}) =>
    '<item id="$id" href="$href" media-type="$type"/>';

/// A book of the files `a.xhtml`, `b.xhtml` and `第一.xhtml`, the last two
/// links nested under the first when [ncxLinks] has them.
Future<EpubBookRef> _openBook({
  required String manifestItems,
  required List<String> spineIds,
  List<String> ncxLinks = const <String>['a.xhtml'],
  String chapterA = '',
}) {
  String buildPoint(String link, [String children = '']) =>
      '<navPoint id="np-$link" playOrder="1">'
      '<navLabel><text>NGE-SEED $link</text></navLabel>'
      '<content src="$link"/>$children</navPoint>';
  return const EpubReader().openBook(
    buildEpubArchive(
      opfPath: 'OEBPS/content.opf',
      textEntries: <String, String>{
        'OEBPS/content.opf': '<?xml version="1.0" encoding="UTF-8"?>'
            '<package xmlns="http://www.idpf.org/2007/opf" version="2.0" '
            'unique-identifier="uid">'
            '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
            '<dc:title>NGE-SEED Chapter Place Book</dc:title>'
            '</metadata>'
            '<manifest>'
            '${_buildItem('ncx', 'toc.ncx', type: 'application/x-dtbncx+xml')}'
            '$manifestItems</manifest>'
            '<spine toc="ncx">'
            '${spineIds.map((String id) => '<itemref idref="$id"/>').join()}'
            '</spine></package>',
        'OEBPS/toc.ncx': '<?xml version="1.0" encoding="UTF-8"?>'
            '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" '
            'version="2005-1">'
            '<head><meta name="dtb:uid" content="urn:uuid:NGE-SEED-PLACE"/>'
            '</head><docTitle><text>NGE-SEED</text></docTitle><navMap>'
            '${buildPoint(ncxLinks.first, ncxLinks.skip(1).map(buildPoint).join())}'
            '</navMap></ncx>',
        'OEBPS/a.xhtml': '<?xml version="1.0"?><!DOCTYPE html>'
            '<html xmlns="http://www.w3.org/1999/xhtml"><head><title/></head>'
            '<body>$chapterA</body></html>',
        'OEBPS/b.xhtml': seedXhtml('NGE-SEED-B'),
        'OEBPS/第一.xhtml': seedXhtml('NGE-SEED-CJK'),
      },
    ),
    maxEntryBytes: null,
  );
}

void main() {
  group('EpubChapterRef manifest and spine position', () {
    test(
        'TC-CP-1: a link and its nested ones name their own manifest item and '
        'spine position, an escaped name included', () async {
      final EpubBookRef book = await _openBook(
        manifestItems: _buildItem('ch-a', 'a.xhtml') +
            _buildItem('ch-b', 'b.xhtml') +
            _buildItem('ch-c', '%E7%AC%AC%E4%B8%80.xhtml'),
        spineIds: <String>['ch-b', 'ch-a', 'ch-c'],
        ncxLinks: <String>['a.xhtml', 'b.xhtml#part', '第一.xhtml'],
      );
      final EpubChapterRef parent = (await book.getChapters()).single;

      expect(
        <String, int?>{
          for (final EpubChapterRef chapter in <EpubChapterRef>[
            parent,
            ...parent.subChapters
          ])
            chapter.manifestId: chapter.spineIndex,
        },
        <String, int?>{'ch-a': 1, 'ch-b': 0, 'ch-c': 2},
      );
      expect(book.spineFileNames, <String>['b.xhtml', 'a.xhtml', '第一.xhtml']);
    });

    test('TC-CP-2: a file the spine leaves out has no spine position',
        () async {
      final EpubBookRef book = await _openBook(
        manifestItems:
            _buildItem('ch-a', 'a.xhtml') + _buildItem('ch-b', 'b.xhtml'),
        spineIds: <String>['ch-b'],
      );

      expect((await book.getChapters()).single.spineIndex, isNull);
    });

    test(
        'TC-CP-3 [Error guessing]: a spine entry that names no item does not '
        'count', () async {
      final EpubBookRef book = await _openBook(
        manifestItems: _buildItem('ch-a', 'a.xhtml'),
        spineIds: <String>['gone', 'ch-a'],
      );

      expect((await book.getChapters()).single.spineIndex, 0);
      expect(book.spineFileNames, <String>['a.xhtml']);
    });

    test(
        'TC-CP-4 [Error guessing]: a manifest or spine that lists an entry '
        'twice still gives each chapter one position', () async {
      final EpubBookRef book = await _openBook(
        // One file under two ids, and one id for two files.
        manifestItems: _buildItem('ch-a', 'a.xhtml') +
            _buildItem('ch-a2', 'a.xhtml') +
            _buildItem('dup', 'b.xhtml') +
            _buildItem('dup', 'a.xhtml#x'),
        spineIds: <String>['ch-a2', 'ch-a', 'dup', 'ch-a2'],
      );
      final EpubChapterRef chapter = (await book.getChapters()).single;

      expect(chapter.manifestId, 'ch-a2');
      expect(chapter.spineIndex, 3);
      expect(book.spineFileNames,
          <String>['a.xhtml', 'a.xhtml', 'b.xhtml', 'a.xhtml']);
    });
  });

  test(
      "TC-CP-9 [Error guessing]: an EPUB 3 book's links do not follow the "
      'directory of the NCX file it keeps for old readers', () async {
    final EpubBookRef book = await const EpubReader().openBook(
      buildEpubArchive(
        opfPath: 'OEBPS/content.opf',
        textEntries: <String, String>{
          'OEBPS/content.opf': '<?xml version="1.0" encoding="UTF-8"?>'
              '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
              'unique-identifier="uid">'
              '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
              '<dc:title>NGE-SEED Chapter Place Book</dc:title>'
              '</metadata>'
              '<manifest>'
              '<item id="nav" href="nav.xhtml" media-type="$_xhtmlType" '
              'properties="nav"/>'
              '${_buildItem('ncx', 'old/toc.ncx', type: 'application/x-dtbncx+xml')}'
              '${_buildItem('ch-a', 'a.xhtml')}</manifest>'
              '<spine toc="ncx"><itemref idref="ch-a"/></spine></package>',
          'OEBPS/nav.xhtml': '<?xml version="1.0"?>'
              '<html xmlns="http://www.w3.org/1999/xhtml" '
              'xmlns:epub="http://www.idpf.org/2007/ops"><head><title/></head>'
              '<body><nav epub:type="toc"><ol>'
              '<li><a href="a.xhtml">NGE-SEED A</a></li>'
              '</ol></nav></body></html>',
          'OEBPS/a.xhtml': seedXhtml('NGE-SEED-A'),
        },
      ),
      maxEntryBytes: null,
    );

    expect((await book.getChapters()).single.contentFileName, 'a.xhtml');
  });

  group('EpubBookRef.readAnchorSteps', () {
    Future<Map<String, List<int>>> readSteps(String body, Set<String> anchors,
            {String fileName = 'a.xhtml'}) async =>
        (await _openBook(
          manifestItems: _buildItem('ch-a', 'a.xhtml'),
          spineIds: <String>['ch-a'],
          chapterA: body,
        ))
            .readAnchorSteps(fileName, anchors);

    test('TC-CP-5: a step counts elements only, two for each', () async {
      expect(
        await readSteps(
          'text<!-- note --><p>One&nbsp;</p> more <div><p/><p id="a"/></div>',
          <String>{'a'},
        ),
        <String, List<int>>{
          'a': <int>[4, 4, 4],
        },
      );
    });

    test(
        'TC-CP-6: an escaped anchor finds the id it names, and one with a bare '
        '% or an escape in the id itself finds the id as written', () async {
      expect(
        await readSteps('<p id="第一"/><p id="100%"/><p id="a%20b"/>', <String>{
          '%E7%AC%AC%E4%B8%80',
          '100%',
          'a%20b',
        }),
        <String, List<int>>{
          '%E7%AC%AC%E4%B8%80': <int>[4, 2],
          '100%': <int>[4, 4],
          'a%20b': <int>[4, 6],
        },
      );
    });

    test(
        'TC-CP-7: an old-style named anchor counts when no id matches, and the '
        'first of two equal ids wins', () async {
      expect(
        await readSteps('<a name="n"/><p id="x"/><a name="x"/><p id="x"/>',
            <String>{'n', 'x'}),
        <String, List<int>>{
          'n': <int>[4, 2],
          'x': <int>[4, 4],
        },
      );
    });

    test(
        'TC-CP-8 [Error guessing]: an anchor nothing carries is left out, and '
        'a file that is missing or not well-formed gives none', () async {
      expect(await readSteps('<p/>', <String>{'gone'}), isEmpty);
      expect(await readSteps('<p id="a"><b></p>', <String>{'a'}), isEmpty);
      expect(await readSteps('<p id="a"><', <String>{'a'}), isEmpty);
      expect(
        await readSteps('<p id="a"/>', <String>{'a'}, fileName: 'gone.xhtml'),
        isEmpty,
      );
    });
  });
}
