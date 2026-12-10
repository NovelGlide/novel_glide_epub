// `ChapterReader` — turns the navigation map into the chapter-ref tree.
//
// Every case runs through `EpubReader.openBook` and `getChapters()`, which is
// what a real caller uses, on a synthetic book built for the one rule it
// pins: how a navigation link is resolved against the content map (decoded,
// in one lookup, with the anchor split off first), which navigation entries
// yield no chapter, how a `_split_` family is gathered, the guard for a
// link to a file the manifest never declared, how a link to a content
// document that is not XHTML (an SVG page) stands for itself, and how a link
// to an item that is no content document, a manga page's image, is answered
// by the first content document on the item's fallback chain.
//
// The content map is keyed by DECODED file name, and the link is decoded the
// same way, so a manifest and a navigation that spell one file differently —
// one escaping `%E7%AC%AC…`, the other writing `第…` raw — still meet.
import 'dart:typed_data';

import 'package:novel_glide_epub/novel_glide_epub.dart';
import 'package:novel_glide_epub/src/ref_entities/epub_text_content_file_ref.dart';
import 'package:test/test.dart';

import 'support/epub_fixture.dart';

/// `第一章.xhtml` percent-encoded, as a URL-minded producer writes it.
const String _escapedChapter = '%E7%AC%AC%E4%B8%80%E7%AB%A0.xhtml';

/// The same name written raw, as most CJK books write it; also the archive
/// entry's name and the decoded key.
const String _rawChapter = '第一章.xhtml';

String _buildOpf({required String manifestItems, required String spineItems}) =>
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<package xmlns="http://www.idpf.org/2007/opf" version="2.0" '
    'unique-identifier="uid">'
    '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
    '<dc:title>NGE-SEED Chapter Reader Book</dc:title>'
    '</metadata>'
    '<manifest>$manifestItems</manifest>'
    '<spine toc="ncx">$spineItems</spine>'
    '</package>';

String _buildNcx(String navPoints) => '<?xml version="1.0" encoding="UTF-8"?>'
    '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">'
    '<head><meta name="dtb:uid" content="urn:uuid:NGE-SEED-CHR"/></head>'
    '<docTitle><text>NGE-SEED Chapter Reader Book</text></docTitle>'
    '<navMap>$navPoints</navMap>'
    '</ncx>';

const String _ncxItem = '<item id="ncx" href="toc.ncx" '
    'media-type="application/x-dtbncx+xml"/>';

/// An EPUB2 book whose one chapter, archived as `OEBPS/第一章.xhtml`, the
/// manifest spells [manifestHref] and the NCX links as [ncxSrc].
Uint8List _buildEpub2Book({
  required String manifestHref,
  required String ncxSrc,
}) =>
    buildEpubArchive(
      opfPath: 'OEBPS/content.opf',
      textEntries: <String, String>{
        'OEBPS/content.opf': _buildOpf(
          manifestItems: '$_ncxItem'
              '<item id="ch1" href="$manifestHref" '
              'media-type="application/xhtml+xml"/>',
          spineItems: '<itemref idref="ch1"/>',
        ),
        'OEBPS/toc.ncx': _buildNcx(
          '<navPoint id="np-1" playOrder="1">'
          '<navLabel><text>NGE-SEED 第一章</text></navLabel>'
          '<content src="$ncxSrc"/>'
          '</navPoint>',
        ),
        'OEBPS/$_rawChapter': seedXhtml('NGE-SEED-CJK-CH1'),
      },
    );

/// An EPUB3 book whose chapter, archived as `OEBPS/第一章.xhtml`, the
/// manifest spells [manifestHref]; [navItems] is the nav document's `<ol>`.
Uint8List _buildEpub3Book({
  required String manifestHref,
  required String navItems,
}) =>
    buildEpubArchive(
      opfPath: 'OEBPS/content.opf',
      textEntries: <String, String>{
        'OEBPS/content.opf': '<?xml version="1.0" encoding="UTF-8"?>'
            '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
            'unique-identifier="uid">'
            '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
            '<dc:identifier id="uid">urn:uuid:NGE-SEED-CHR3</dc:identifier>'
            '<dc:title>NGE-SEED Chapter Reader Nav Book</dc:title>'
            '</metadata>'
            '<manifest>'
            '<item id="nav" properties="nav" href="nav.xhtml" '
            'media-type="application/xhtml+xml"/>'
            '<item id="ch1" href="$manifestHref" '
            'media-type="application/xhtml+xml"/>'
            '</manifest>'
            '<spine><itemref idref="ch1"/></spine>'
            '</package>',
        'OEBPS/nav.xhtml': '<?xml version="1.0" encoding="UTF-8"?>'
            '<html xmlns="http://www.w3.org/1999/xhtml" '
            'xmlns:epub="http://www.idpf.org/2007/ops">'
            '<head><title>NGE-SEED Nav</title></head>'
            '<body><nav epub:type="toc"><ol>$navItems</ol></nav></body>'
            '</html>',
        'OEBPS/$_rawChapter': seedXhtml('NGE-SEED-CJK3-CH1'),
      },
    );

/// A manifest `<item>`.
String _buildManifestItem(String id, String href, String mediaType,
        {String? fallback}) =>
    '<item id="$id" href="$href" media-type="$mediaType"'
    '${fallback == null ? '' : ' fallback="$fallback"'}/>';

/// What a book that links its pages as images is made of: the XHTML a reader
/// shows for page 1 (the fallback the images name), and the images.
final String _pageXhtmlItem =
    _buildManifestItem('x01', 'xhtml/01.xhtml', _xhtmlType);
const String _xhtmlType = 'application/xhtml+xml';

/// `第一頁` percent-encoded, the way a URL-minded producer writes it.
const String _escapedPage = '%E7%AC%AC%E4%B8%80%E9%A0%81';
const String _rawPage = '第一頁';

/// Bytes standing in for a page image: the book only links it, never decodes it.
const List<int> _pageImageBytes = <int>[0xFF, 0xD8, 0xFF, 0xD9];

/// The files every page-image book archives under `OPS/`, declared or not.
Map<String, String> get _pageDocuments => <String, String>{
      'OPS/xhtml/01.xhtml': seedXhtml('NGE-SEED-PAGE-1'),
      'OPS/xhtml/$_rawPage.xhtml': seedXhtml('NGE-SEED-PAGE-CJK'),
      'OPS/images/01.svg': '<?xml version="1.0" encoding="UTF-8"?>'
          '<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1">'
          '<title>NGE-SEED-PAGE-SVG</title></svg>',
      'OPS/xhtml/01.dtbook':
          '<dtbook><book>NGE-SEED-PAGE-DTBOOK</book></dtbook>',
      'OPS/xhtml/01.oeb': '<html><body>NGE-SEED-PAGE-OEB1</body></html>',
      'OPS/xhtml/x_split_000.xhtml': seedXhtml('NGE-SEED-PAGE-SPLIT-000'),
      'OPS/xhtml/x_split_001.xhtml': seedXhtml('NGE-SEED-PAGE-SPLIT-001'),
    };

const Map<String, List<int>> _pageImages = <String, List<int>>{
  'OPS/images/01.jpg': _pageImageBytes,
  'OPS/images/02.jpg': _pageImageBytes,
  'OPS/images/01.png': _pageImageBytes,
  'OPS/images/$_rawPage.jpg': _pageImageBytes,
};

/// The NCX entry for page [index] + 1, linking [src].
String _buildPageNavPoint(int index, String src) =>
    '<navPoint id="np-$index" playOrder="${index + 1}">'
    '<navLabel><text>NGE-SEED Page ${index + 1}</text></navLabel>'
    '<content src="$src"/>'
    '</navPoint>';

/// An EPUB 2 book shaped like a manga: the spine and the NCX, which sits in
/// `OPS/xhtml`, name each page's image, and the manifest gives every image
/// an XHTML fallback. [pageItems] are the manifest items after the NCX's;
/// the NCX has one entry for each of [ncxSrcs], as it writes the link.
Uint8List _buildImagePagesEpub2Book({
  required String pageItems,
  List<String> ncxSrcs = const <String>['../images/01.jpg'],
}) =>
    buildEpubArchive(
      opfPath: 'OPS/package.opf',
      textEntries: <String, String>{
        'OPS/package.opf': _buildOpf(
          manifestItems: _buildManifestItem(
                  'ncx', 'xhtml/toc.ncx', 'application/x-dtbncx+xml') +
              pageItems,
          spineItems: '<itemref idref="p01"/>',
        ),
        'OPS/xhtml/toc.ncx': _buildNcx(<String>[
          for (int i = 0; i < ncxSrcs.length; i++)
            _buildPageNavPoint(i, ncxSrcs[i]),
        ].join()),
        ..._pageDocuments,
      },
      binaryEntries: _pageImages,
    );

/// The EPUB 3 twin of [_buildImagePagesEpub2Book]: the same pages, linked
/// from the nav document `OPS/xhtml/toc.xhtml` as [navHref].
Uint8List _buildImagePagesEpub3Book({
  required String pageItems,
  String navHref = '../images/01.jpg',
}) =>
    buildEpubArchive(
      opfPath: 'OPS/package.opf',
      textEntries: <String, String>{
        'OPS/package.opf': '<?xml version="1.0" encoding="UTF-8"?>'
            '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
            'unique-identifier="uid">'
            '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
            '<dc:identifier id="uid">urn:uuid:NGE-SEED-CHR3-IMG</dc:identifier>'
            '<dc:title>NGE-SEED Image Pages</dc:title>'
            '</metadata>'
            '<manifest>'
            '<item id="nav" properties="nav" href="xhtml/toc.xhtml" '
            'media-type="$_xhtmlType"/>'
            '$pageItems'
            '</manifest>'
            '<spine><itemref idref="p01"/></spine>'
            '</package>',
        'OPS/xhtml/toc.xhtml': '<?xml version="1.0" encoding="UTF-8"?>'
            '<html xmlns="http://www.w3.org/1999/xhtml" '
            'xmlns:epub="http://www.idpf.org/2007/ops">'
            '<head><title>NGE-SEED Nav</title></head>'
            '<body><nav epub:type="toc"><ol>'
            '<li><a href="$navHref">NGE-SEED Page 1</a></li>'
            '</ol></nav></body></html>',
        ..._pageDocuments,
      },
      binaryEntries: _pageImages,
    );

Matcher _throwsMessageContaining(String fragment) => throwsA(
      isA<Exception>().having(
        (Exception e) => e.toString(),
        'message',
        contains(fragment),
      ),
    );

void main() {
  group('ChapterReader.getChapters', () {
    // TC-CHR-1 [Equivalence partitioning]: an EPUB3 nav entry that is a
    // `<span>` heading rather than a link has no content source — legal in a
    // nav document — so it yields no chapter, while the linked entry beside
    // it does.
    test(
        'TC-CHR-1 [Equivalence partitioning]: a nav entry with no link '
        'yields no chapter', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildEpub3Book(
          manifestHref: _rawChapter,
          navItems: '<li><span>NGE-SEED Heading</span></li>'
              '<li><a href="$_rawChapter">NGE-SEED 第一章</a></li>',
        ),
        maxEntryBytes: null,
      );

      final List<EpubChapterRef> chapters = await bookRef.getChapters();

      expect(
        chapters.map((EpubChapterRef chapter) => chapter.title),
        <String>['NGE-SEED 第一章'],
      );
    });

    // TC-CHR-2 [Error guessing]: a navPoint's content source names a file the
    // manifest never declared as (x)html, so it never entered
    // `bookRef.content.html`. Every reader up to this point is agnostic to
    // that mismatch — only `ChapterReader` cross-checks navigation against
    // content.
    test(
        'TC-CHR-2 [Error guessing]: a navPoint pointing at a file missing '
        'from content.html is rejected', () async {
      final Uint8List bytes = buildEpubArchive(
        opfPath: 'OEBPS/content.opf',
        textEntries: <String, String>{
          'OEBPS/content.opf': _buildOpf(
            manifestItems: '$_ncxItem'
                '<item id="ch1" href="chapter1.xhtml" '
                'media-type="application/xhtml+xml"/>',
            spineItems: '<itemref idref="ch1"/>',
          ),
          'OEBPS/toc.ncx': _buildNcx(
            '<navPoint id="np-1" playOrder="1">'
            '<navLabel><text>NGE-SEED Ghost Chapter</text></navLabel>'
            '<content src="ghost.xhtml"/>'
            '</navPoint>',
          ),
          'OEBPS/chapter1.xhtml': seedXhtml('NGE-SEED-CH1'),
        },
      );
      final EpubBookRef bookRef =
          await const EpubReader().openBook(bytes, maxEntryBytes: null);

      expect(
        bookRef.getChapters,
        _throwsMessageContaining('item with href = "ghost.xhtml" is missing'),
      );
    });

    // TC-CHR-3 [Equivalence partitioning]: the COMMON case — a chapter whose
    // file name does not carry the `_split_` marker — must skip the
    // split-siblings merge entirely, even when another html file's name
    // happens to contain this chapter's file name as a substring. Without
    // the guard, the sibling search (keyed on a `_split_`-free "part") would
    // match that unrelated file and wrongly pull it in.
    test(
        'TC-CHR-3 [Equivalence partitioning]: a non-split chapter never '
        'merges another file, even a name superset', () async {
      final Uint8List bytes = buildEpubArchive(
        opfPath: 'OEBPS/content.opf',
        textEntries: <String, String>{
          'OEBPS/content.opf': _buildOpf(
            manifestItems: '$_ncxItem'
                '<item id="ch1" href="chapter1.xhtml" '
                'media-type="application/xhtml+xml"/>'
                '<item id="archived" href="archived_chapter1.xhtml" '
                'media-type="application/xhtml+xml"/>',
            spineItems: '<itemref idref="ch1"/>',
          ),
          'OEBPS/toc.ncx': _buildNcx(
            '<navPoint id="np-1" playOrder="1">'
            '<navLabel><text>NGE-SEED Chapter One</text></navLabel>'
            '<content src="chapter1.xhtml"/>'
            '</navPoint>',
          ),
          'OEBPS/chapter1.xhtml': seedXhtml('NGE-SEED-CH1'),
          'OEBPS/archived_chapter1.xhtml': seedXhtml('NGE-SEED-ARCHIVED'),
        },
      );
      final EpubBookRef bookRef =
          await const EpubReader().openBook(bytes, maxEntryBytes: null);
      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(chapter.otherContentFileNames, isEmpty);
      expect(chapter.otherTextContentFileRefs, isEmpty);
      expect(await chapter.readHtmlContent(), isNot(contains('ARCHIVED')));
    });

    // TC-CHR-4 [Regression]: the manifest and the NCX may each escape the
    // chapter's non-ASCII name or write it raw. All four combinations find
    // the chapter, keyed and named by the decoded name — including a manifest
    // that escapes what the NCX writes raw, the combination a lookup by
    // either side's own spelling misses.
    for (final List<String> row in <List<String>>[
      <String>[_escapedChapter, _rawChapter],
      <String>[_rawChapter, _escapedChapter],
      <String>[_escapedChapter, _escapedChapter],
      <String>[_rawChapter, _rawChapter],
    ]) {
      test(
          'TC-CHR-4 [Regression]: manifest "${row[0]}" and NCX "${row[1]}" '
          'find the chapter', () async {
        final EpubBookRef bookRef = await const EpubReader().openBook(
          _buildEpub2Book(manifestHref: row[0], ncxSrc: row[1]),
          maxEntryBytes: null,
        );

        final EpubChapterRef chapter = (await bookRef.getChapters()).single;

        expect(bookRef.content.html.keys, <String>[_rawChapter]);
        expect(chapter.title, 'NGE-SEED 第一章');
        expect(chapter.contentFileName, _rawChapter);
        expect(chapter.epubTextContentFileRef.fileName, _rawChapter);
        expect(chapter.anchor, isNull);
        expect(await chapter.readHtmlContent(), contains('NGE-SEED-CJK-CH1'));
      });
    }

    // TC-CHR-5 [Regression]: the EPUB3 twin of TC-CHR-4 — a nav document
    // link meets the manifest's spelling however each side writes it.
    for (final List<String> row in <List<String>>[
      <String>[_escapedChapter, _rawChapter],
      <String>[_rawChapter, _escapedChapter],
    ]) {
      test(
          'TC-CHR-5 [Regression]: manifest "${row[0]}" and nav "${row[1]}" '
          'find the chapter', () async {
        final EpubBookRef bookRef = await const EpubReader().openBook(
          _buildEpub3Book(
            manifestHref: row[0],
            navItems: '<li><a href="${row[1]}">NGE-SEED 第一章</a></li>',
          ),
          maxEntryBytes: null,
        );

        final EpubChapterRef chapter = (await bookRef.getChapters()).single;

        expect(chapter.title, 'NGE-SEED 第一章');
        expect(chapter.contentFileName, _rawChapter);
        expect(await chapter.readHtmlContent(), contains('NGE-SEED-CJK3-CH1'));
      });
    }

    // TC-CHR-6 [Equivalence partitioning]: the anchor is split off BEFORE the
    // name is decoded, so an escaped name followed by `#frag` resolves to the
    // decoded file with anchor `frag`; a bare `#` leaves an empty anchor,
    // not a null one. Subchapters resolve by the same rule, and a navPoint
    // with two labels takes the first as its title.
    test(
        'TC-CHR-6 [Equivalence partitioning]: an anchor on an escaped name '
        'resolves the decoded file and keeps the fragment', () async {
      final Uint8List bytes = buildEpubArchive(
        opfPath: 'OEBPS/content.opf',
        textEntries: <String, String>{
          'OEBPS/content.opf': _buildOpf(
            manifestItems: '$_ncxItem'
                '<item id="ch1" href="$_escapedChapter" '
                'media-type="application/xhtml+xml"/>'
                '<item id="ch2" href="chapter2.xhtml" '
                'media-type="application/xhtml+xml"/>',
            spineItems: '<itemref idref="ch1"/><itemref idref="ch2"/>',
          ),
          'OEBPS/toc.ncx': _buildNcx(
            '<navPoint id="np-1" playOrder="1">'
            '<navLabel><text>NGE-SEED Label One</text></navLabel>'
            '<navLabel><text>NGE-SEED Label Two</text></navLabel>'
            '<content src="$_escapedChapter#frag"/>'
            '<navPoint id="np-1-1" playOrder="2">'
            '<navLabel><text>NGE-SEED Section</text></navLabel>'
            '<content src="chapter2.xhtml#"/>'
            '</navPoint>'
            '</navPoint>',
          ),
          'OEBPS/$_rawChapter': seedXhtml('NGE-SEED-CJK-CH1'),
          'OEBPS/chapter2.xhtml': seedXhtml('NGE-SEED-CH2'),
        },
      );
      final EpubBookRef bookRef =
          await const EpubReader().openBook(bytes, maxEntryBytes: null);

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(chapter.title, 'NGE-SEED Label One');
      expect(chapter.contentFileName, _rawChapter);
      expect(chapter.anchor, 'frag');
      expect(await chapter.readHtmlContent(), contains('NGE-SEED-CJK-CH1'));
      final EpubChapterRef section = chapter.subChapters.single;
      expect(section.title, 'NGE-SEED Section');
      expect(section.contentFileName, 'chapter2.xhtml');
      expect(section.anchor, '');
      expect(section.subChapters, isEmpty);
    });

    // TC-CHR-7 [Scenario/use-case]: a producer that cuts one document into
    // `_split_` files names only the first in the navigation. The chapter
    // collects every other file of the family — by decoded name, in manifest
    // order, not name order — skips an unrelated file, and reads them all as
    // one text in that order.
    test(
        'TC-CHR-7 [Scenario]: a split chapter collects its siblings in '
        'manifest order', () async {
      const List<String> manifestOrder = <String>[
        'part_split_000.xhtml',
        'part_split_002.xhtml',
        'other.xhtml',
        'part_split_%E4%B8%80.xhtml',
        'part_split_001.xhtml',
      ];
      final String htmlItems = <String>[
        for (int i = 0; i < manifestOrder.length; i++)
          '<item id="item$i" href="${manifestOrder[i]}" media-type="application/xhtml+xml"/>',
      ].join();
      final Uint8List bytes = buildEpubArchive(
        opfPath: 'OEBPS/content.opf',
        textEntries: <String, String>{
          'OEBPS/content.opf': _buildOpf(
            manifestItems: '$_ncxItem$htmlItems',
            spineItems: '<itemref idref="item0"/>',
          ),
          'OEBPS/toc.ncx': _buildNcx(
            '<navPoint id="np-1" playOrder="1">'
            '<navLabel><text>NGE-SEED Split Chapter</text></navLabel>'
            '<content src="part_split_000.xhtml"/>'
            '</navPoint>',
          ),
          'OEBPS/part_split_000.xhtml': seedXhtml('NGE-SEED-SPLIT-000'),
          'OEBPS/part_split_002.xhtml': seedXhtml('NGE-SEED-SPLIT-002'),
          'OEBPS/other.xhtml': seedXhtml('NGE-SEED-OTHER'),
          'OEBPS/part_split_一.xhtml': seedXhtml('NGE-SEED-SPLIT-ONE'),
          'OEBPS/part_split_001.xhtml': seedXhtml('NGE-SEED-SPLIT-001'),
        },
      );
      final EpubBookRef bookRef =
          await const EpubReader().openBook(bytes, maxEntryBytes: null);

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      const List<String> siblings = <String>[
        'part_split_002.xhtml',
        'part_split_一.xhtml',
        'part_split_001.xhtml',
      ];
      expect(chapter.contentFileName, 'part_split_000.xhtml');
      expect(chapter.otherContentFileNames, siblings);
      expect(
        chapter.otherTextContentFileRefs
            .map((EpubTextContentFileRef fileRef) => fileRef.fileName),
        siblings,
      );
      final String html = await chapter.readHtmlContent();
      expect(html, isNot(contains('NGE-SEED-OTHER')));
      final List<int> positions = <String>[
        'NGE-SEED-SPLIT-000',
        'NGE-SEED-SPLIT-002',
        'NGE-SEED-SPLIT-ONE',
        'NGE-SEED-SPLIT-001',
      ].map(html.indexOf).toList();
      expect(positions, everyElement(greaterThanOrEqualTo(0)));
      expect(positions, orderedEquals(<int>[...positions]..sort()));
    });

    // TC-CHR-8 [Error guessing]: a link to an undeclared file is reported by
    // its DECODED name — the name that was looked up, and the one a reader
    // of the error recognises.
    test(
        'TC-CHR-8 [Error guessing]: a missing escaped link is reported by its '
        'decoded name', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildEpub2Book(
          manifestHref: _rawChapter,
          ncxSrc: 'ghost%20page.xhtml#frag',
        ),
        maxEntryBytes: null,
      );

      expect(
        bookRef.getChapters,
        throwsA(isA<EpubUnresolvedReferenceException>().having(
          (EpubUnresolvedReferenceException e) => e.message,
          'message',
          'Incorrect EPUB manifest: item with href = "ghost page.xhtml" is '
              'missing.',
        )),
      );
    });

    // TC-CHR-9 [Regression]: a manga's spine and navigation name each page's
    // image, not an XHTML file; the manifest gives the image an XHTML
    // fallback, which is the document that stands for it. The chapter keeps
    // the name the link gave, the image the book put in its spine, and its
    // text is the fallback's; the link's fragment is kept. Before, the link
    // to the image refused the whole book as "missing", though the manifest
    // declared it.
    test(
        'TC-CHR-9 [Regression]: an EPUB 2 NCX link to a page image resolves '
        'to the image\'s XHTML fallback', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildImagePagesEpub2Book(
          pageItems: _buildManifestItem('p01', 'images/01.jpg', 'image/jpeg',
                  fallback: 'x01') +
              _pageXhtmlItem,
          ncxSrcs: <String>['../images/01.jpg#top'],
        ),
        maxEntryBytes: null,
      );

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(bookRef.content.html.keys, <String>['xhtml/01.xhtml']);
      expect(bookRef.content.images.keys, <String>['images/01.jpg']);
      expect(chapter.title, 'NGE-SEED Page 1');
      expect(chapter.contentFileName, 'images/01.jpg');
      expect(chapter.epubTextContentFileRef.fileName, 'xhtml/01.xhtml');
      expect(chapter.anchor, 'top');
      expect(chapter.otherContentFileNames, isEmpty);
      expect(await chapter.readHtmlContent(), contains('NGE-SEED-PAGE-1'));
    });

    // TC-CHR-10 [Regression]: the EPUB 3 twin of TC-CHR-9, the link coming
    // from the nav document.
    test(
        'TC-CHR-10 [Regression]: an EPUB 3 nav link to a page image resolves '
        'to the image\'s XHTML fallback', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildImagePagesEpub3Book(
          pageItems: _buildManifestItem('p01', 'images/01.jpg', 'image/jpeg',
                  fallback: 'x01') +
              _pageXhtmlItem,
        ),
        maxEntryBytes: null,
      );

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(chapter.title, 'NGE-SEED Page 1');
      expect(chapter.contentFileName, 'images/01.jpg');
      expect(await chapter.readHtmlContent(), contains('NGE-SEED-PAGE-1'));
    });

    // TC-CHR-11 [Scenario/use-case]: a fallback may itself have a fallback;
    // the chapter is the first XHTML on the chain, however long it is.
    test(
        'TC-CHR-11 [Scenario]: the chapter is the first XHTML document on '
        'the image\'s fallback chain', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildImagePagesEpub2Book(
          pageItems: _buildManifestItem('p01', 'images/01.jpg', 'image/jpeg',
                  fallback: 'p01png') +
              _buildManifestItem('p01png', 'images/01.png', 'image/png',
                  fallback: 'x01') +
              _pageXhtmlItem,
        ),
        maxEntryBytes: null,
      );

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(chapter.contentFileName, 'images/01.jpg');
      expect(chapter.epubTextContentFileRef.fileName, 'xhtml/01.xhtml');
      expect(await chapter.readHtmlContent(), contains('NGE-SEED-PAGE-1'));
    });

    // TC-CHR-12 [Regression]: the manifest and the link may each escape the
    // image's or the fallback's non-ASCII name or write it raw; the chapter
    // is found by the decoded name either way, as TC-CHR-4 has it for an
    // XHTML link.
    for (final List<String> row in <List<String>>[
      <String>[_escapedPage, _rawPage],
      <String>[_rawPage, _escapedPage],
    ]) {
      test(
          'TC-CHR-12 [Regression]: manifest "${row[0]}" and link "${row[1]}" '
          'find the image\'s fallback', () async {
        final EpubBookRef bookRef = await const EpubReader().openBook(
          _buildImagePagesEpub2Book(
            pageItems: _buildManifestItem(
                    'p01', 'images/${row[0]}.jpg', 'image/jpeg',
                    fallback: 'x01') +
                _buildManifestItem('x01', 'xhtml/${row[0]}.xhtml', _xhtmlType),
            ncxSrcs: <String>['../images/${row[1]}.jpg'],
          ),
          maxEntryBytes: null,
        );

        final EpubChapterRef chapter = (await bookRef.getChapters()).single;

        expect(chapter.contentFileName, 'images/$_rawPage.jpg');
        expect(
            chapter.epubTextContentFileRef.fileName, 'xhtml/$_rawPage.xhtml');
        expect(await chapter.readHtmlContent(), contains('NGE-SEED-PAGE-CJK'));
      });
    }

    // TC-CHR-14 [Scenario/use-case]: the shape of IDPF's `haruko-jpeg`, a
    // manga whose every page image names the SAME fallback document, a text
    // transcript, and whose navigation links two of the images. The two
    // chapters read that one document, yet stay two chapters, each named by
    // the image it links: the name is how a caller finds the chapter's place
    // in the spine, so it must not collapse into the shared fallback's.
    test(
        'TC-CHR-14 [Scenario]: images sharing one fallback stay distinct '
        'chapters, each named by its image', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildImagePagesEpub2Book(
          pageItems: _buildManifestItem('p01', 'images/01.jpg', 'image/jpeg',
                  fallback: 'x01') +
              _buildManifestItem('p02', 'images/02.jpg', 'image/jpeg',
                  fallback: 'x01') +
              _pageXhtmlItem,
          ncxSrcs: <String>['../images/01.jpg', '../images/02.jpg'],
        ),
        maxEntryBytes: null,
      );

      final List<EpubChapterRef> chapters = await bookRef.getChapters();

      expect(
        chapters.map((EpubChapterRef chapter) => chapter.contentFileName),
        <String>['images/01.jpg', 'images/02.jpg'],
      );
      expect(
        chapters.map((EpubChapterRef chapter) =>
            chapter.epubTextContentFileRef.fileName),
        everyElement('xhtml/01.xhtml'),
      );
      expect(
          await chapters.last.readHtmlContent(), contains('NGE-SEED-PAGE-1'));
    });

    // TC-CHR-15 [Scenario/use-case]: a fallback that is the first part of a
    // `_split_` family brings its siblings, as a link to it directly would
    // (TC-CHR-7); the chapter is still named by the image.
    test(
        'TC-CHR-15 [Scenario]: a fallback that opens a split family brings '
        'its siblings', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildImagePagesEpub2Book(
          pageItems: _buildManifestItem('p01', 'images/01.jpg', 'image/jpeg',
                  fallback: 'x01') +
              _buildManifestItem('x01', 'xhtml/x_split_000.xhtml', _xhtmlType) +
              _buildManifestItem('x02', 'xhtml/x_split_001.xhtml', _xhtmlType),
        ),
        maxEntryBytes: null,
      );

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(chapter.contentFileName, 'images/01.jpg');
      expect(
          chapter.otherContentFileNames, <String>['xhtml/x_split_001.xhtml']);
      final String html = await chapter.readHtmlContent();
      expect(html, contains('NGE-SEED-PAGE-SPLIT-000'));
      expect(html, contains('NGE-SEED-PAGE-SPLIT-001'));
    });

    // TC-CHR-16 [Regression]: an SVG Content Document may sit in the spine
    // with no fallback, and the navigation may link it. It is a content
    // document itself, so the chapter is that file, named by the link, and
    // its text is the SVG's markup. IDPF's `svg-in-spine` and
    // `sous-le-vent_svg-in-spine` are such books. The SVG stays an image of
    // the book, not an `html` entry.
    for (final bool epub3 in <bool>[false, true]) {
      test(
          'TC-CHR-16 [Regression]: an EPUB ${epub3 ? 3 : 2} link to an SVG '
          'page is a chapter of that page', () async {
        final String items =
            _buildManifestItem('p01', 'images/01.svg', 'image/svg+xml');
        final EpubBookRef bookRef = await const EpubReader().openBook(
          epub3
              ? _buildImagePagesEpub3Book(
                  pageItems: items, navHref: '../images/01.svg')
              : _buildImagePagesEpub2Book(
                  pageItems: items, ncxSrcs: <String>['../images/01.svg#top']),
          maxEntryBytes: null,
        );

        final EpubChapterRef chapter = (await bookRef.getChapters()).single;

        expect(bookRef.content.html.keys, isNot(contains('images/01.svg')));
        expect(bookRef.content.images.keys, <String>['images/01.svg']);
        expect(chapter.contentFileName, 'images/01.svg');
        expect(chapter.epubTextContentFileRef.fileName, 'images/01.svg');
        expect(chapter.anchor, epub3 ? isNull : 'top');
        expect(await chapter.readHtmlContent(), contains('NGE-SEED-PAGE-SVG'));
      });
    }

    // TC-CHR-17 [Scenario/use-case]: a fallback chain may end on an SVG
    // Content Document as well as on XHTML.
    test(
        'TC-CHR-17 [Scenario]: an image whose fallback chain ends on an SVG '
        'page reads that page', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildImagePagesEpub2Book(
          pageItems: _buildManifestItem('p01', 'images/01.jpg', 'image/jpeg',
                  fallback: 'p01svg') +
              _buildManifestItem('p01svg', 'images/01.svg', 'image/svg+xml'),
        ),
        maxEntryBytes: null,
      );

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(chapter.contentFileName, 'images/01.jpg');
      expect(chapter.epubTextContentFileRef.fileName, 'images/01.svg');
      expect(await chapter.readHtmlContent(), contains('NGE-SEED-PAGE-SVG'));
    });

    // TC-CHR-18 [Equivalence partitioning]: EPUB 2 also has DTBook and OEB 1
    // documents as content documents; a link to either is a chapter of that
    // file. Neither is an `html` entry.
    for (final List<String> row in <List<String>>[
      <String>['application/x-dtbook+xml', 'xhtml/01.dtbook', 'DTBOOK'],
      <String>['text/x-oeb1-document', 'xhtml/01.oeb', 'OEB1'],
    ]) {
      test(
          'TC-CHR-18 [Equivalence partitioning]: a link to a ${row[0]} '
          'document is a chapter of that file', () async {
        final EpubBookRef bookRef = await const EpubReader().openBook(
          _buildImagePagesEpub2Book(
            pageItems: _buildManifestItem('p01', row[1], row[0]),
            ncxSrcs: <String>[row[1].replaceFirst('xhtml/', '')],
          ),
          maxEntryBytes: null,
        );

        final EpubChapterRef chapter = (await bookRef.getChapters()).single;

        expect(bookRef.content.html, isEmpty);
        expect(chapter.contentFileName, row[1]);
        expect(await chapter.readHtmlContent(),
            contains('NGE-SEED-PAGE-${row[2]}'));
      });
    }

    // TC-CHR-19 [Regression]: the shape of EPUBCheck's
    // `opf-package-id-spaces-valid`, a conforming EPUB 2 book. The manifest
    // writes `id="ncx "` and `id=" ch1"`, and the spine names `ncx` and `ch1`;
    // XML ids ignore the white space around them, so the NCX is found and the
    // chapter read. Before, the book was refused for having no TOC item.
    test(
        'TC-CHR-19 [Regression]: a manifest id with white space around it '
        'still meets the spine\'s toc and idref', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        buildEpubArchive(
          opfPath: 'OEBPS/content.opf',
          textEntries: <String, String>{
            'OEBPS/content.opf': _buildOpf(
              manifestItems: '<item id="ncx " href="toc.ncx" '
                  'media-type="application/x-dtbncx+xml"/>'
                  '<item id=" ch1" href="$_rawChapter" '
                  'media-type="$_xhtmlType"/>',
              spineItems: '<itemref idref="ch1"/>',
            ),
            'OEBPS/toc.ncx': _buildNcx(_buildPageNavPoint(0, _rawChapter)),
            'OEBPS/$_rawChapter': seedXhtml('NGE-SEED-ID-SPACES-CH1'),
          },
        ),
        maxEntryBytes: null,
      );

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(chapter.title, 'NGE-SEED Page 1');
      expect(chapter.contentFileName, _rawChapter);
      expect(await chapter.readHtmlContent(), contains('ID-SPACES-CH1'));
    });

    // TC-CHR-20 [Regression]: the same rule for a `fallback`. The image names
    // its XHTML as `x01 `, the manifest writes the item `id=" x01"`, and the
    // chain still ends on the XHTML.
    test(
        'TC-CHR-20 [Regression]: a fallback with white space around it still '
        'names the item', () async {
      final EpubBookRef bookRef = await const EpubReader().openBook(
        _buildImagePagesEpub2Book(
          pageItems: _buildManifestItem('p01', 'images/01.jpg', 'image/jpeg',
                  fallback: 'x01 ') +
              _buildManifestItem(' x01', 'xhtml/01.xhtml', _xhtmlType),
        ),
        maxEntryBytes: null,
      );

      final EpubChapterRef chapter = (await bookRef.getChapters()).single;

      expect(chapter.contentFileName, 'images/01.jpg');
      expect(chapter.epubTextContentFileRef.fileName, 'xhtml/01.xhtml');
      expect(await chapter.readHtmlContent(), contains('NGE-SEED-PAGE-1'));
    });

    // TC-CHR-13 [Error guessing]: a link to a declared item that has no XHTML
    // to show — no fallback, one naming no item, one that ends on another
    // image, or a ring of fallbacks — is refused, as a link to an undeclared
    // file is (TC-CHR-2), but not as "missing": the manifest does declare it.
    final Map<String, String> unusableFallbacks = <String, String>{
      'no fallback': _buildManifestItem('p01', 'images/01.jpg', 'image/jpeg'),
      'a fallback naming no item': _buildManifestItem(
          'p01', 'images/01.jpg', 'image/jpeg',
          fallback: 'nobody'),
      'a chain ending on another image': _buildManifestItem(
              'p01', 'images/01.jpg', 'image/jpeg',
              fallback: 'p01png') +
          _buildManifestItem('p01png', 'images/01.png', 'image/png'),
      'a ring of fallbacks': _buildManifestItem(
              'p01', 'images/01.jpg', 'image/jpeg', fallback: 'p01png') +
          _buildManifestItem('p01png', 'images/01.png', 'image/png',
              fallback: 'p01'),
    };
    unusableFallbacks.forEach((String shape, String pageItems) {
      test(
          'TC-CHR-13 [Error guessing]: a link to an image with $shape is '
          'refused as having no content document', () async {
        final EpubBookRef bookRef = await const EpubReader().openBook(
          _buildImagePagesEpub2Book(pageItems: pageItems + _pageXhtmlItem),
          maxEntryBytes: null,
        );

        expect(
          bookRef.getChapters,
          throwsA(isA<EpubUnresolvedReferenceException>().having(
            (EpubUnresolvedReferenceException e) => e.message,
            'message',
            'Incorrect EPUB manifest: item with href = "images/01.jpg" has '
                'no content document to show.',
          )),
        );
      });
    });
  });
}
