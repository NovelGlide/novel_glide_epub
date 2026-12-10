import 'package:collection/collection.dart' show IterableExtension;
import 'package:path/path.dart' as path;

import '../entities/epub_content_type.dart';
import '../epub_exception.dart';
import '../ref_entities/epub_book_ref.dart';
import '../ref_entities/epub_chapter_ref.dart';
import '../ref_entities/epub_content_file_ref.dart';
import '../ref_entities/epub_text_content_file_ref.dart';
import '../schema/navigation/epub_navigation_point.dart';
import '../schema/opf/epub_manifest_item.dart';
import '../schema/opf/epub_package.dart';
import '../schema/opf/epub_version.dart';
import '../utils/unmodifiable_iterable.dart';
import '../utils/zip_path_resolver.dart';

class ChapterReader {
  const ChapterReader();

  List<EpubChapterRef> getChapters(EpubBookRef bookRef) {
    final EpubPackage package = bookRef.schema.package;
    String ncxDirectory = '';
    if (package.version == EpubVersion.epub2) {
      final String? tocId = package.spine.tableOfContents?.toLowerCase();
      final EpubManifestItem? ncx = package.manifest.items.firstWhereOrNull(
          (EpubManifestItem item) => item.id.toLowerCase() == tocId);
      if (ncx != null) {
        const ZipPathResolver resolver = ZipPathResolver();
        ncxDirectory = resolver.getDirectoryPath(resolver.decodeHref(ncx.href));
      }
    }
    return getChaptersImpl(
        bookRef, bookRef.schema.navigation.navMap.points, ncxDirectory);
  }

  List<EpubChapterRef> getChaptersImpl(
      EpubBookRef bookRef, List<EpubNavigationPoint> navigationPoints,
      [String ncxDirectory = '']) {
    final List<EpubChapterRef> result = <EpubChapterRef>[];
    for (EpubNavigationPoint navigationPoint in navigationPoints) {
      // A navigation point with no content source points nowhere, so it is
      // skipped rather than refused.
      final String? source = navigationPoint.content.source;
      if (source == null) {
        continue;
      }
      result
          .add(_readChapterRef(bookRef, navigationPoint, source, ncxDirectory));
    }
    return result;
  }

  EpubChapterRef _readChapterRef(
      EpubBookRef bookRef,
      EpubNavigationPoint navigationPoint,
      String contentSource,
      String ncxDirectory) {
    final int anchorCharIndex = contentSource.indexOf('#');
    // The content maps are keyed by decoded name, so the link is decoded too:
    // a navigation may escape a name the manifest writes raw, or the other
    // way round.
    final String fileName = const ZipPathResolver().decodeHref(
        anchorCharIndex == -1
            ? contentSource
            : contentSource.substring(0, anchorCharIndex));
    final String contentFileName = ncxDirectory.isEmpty
        ? fileName
        : path.posix.normalize(path.posix.join(ncxDirectory, fileName));
    final String? anchor = anchorCharIndex == -1
        ? null
        : contentSource.substring(anchorCharIndex + 1);

    final EpubTextContentFileRef contentFileRef =
        _resolveContentDocument(bookRef, contentFileName);

    final Map<String, EpubTextContentFileRef> splitSiblings =
        _findSplitSiblings(bookRef, contentFileRef.fileName);
    return EpubChapterRef(
      epubTextContentFileRef: contentFileRef,
      title: navigationPoint.navigationLabels.first.text,
      contentFileName: contentFileName,
      anchor: anchor,
      subChapters: getChaptersImpl(
              bookRef, navigationPoint.childNavigationPoints, ncxDirectory)
          .toUnmodifiableList(),
      otherTextContentFileRefs: splitSiblings.values.toUnmodifiableList(),
      otherContentFileNames: splitSiblings.keys.toUnmodifiableList(),
    );
  }

  /// The content document that stands for a link to [contentFileName].
  ///
  /// That is the file itself when the manifest declares it a content
  /// document: XHTML, an SVG page, or one of EPUB 2's DTBook and OEB 1
  /// documents. A manga or other fixed-layout book may instead link each
  /// page's image, which the spec lets a spine do when the manifest gives the
  /// image a `fallback`; the document that stands for the link is then the
  /// first content document on that item's chain of fallbacks. The chapter
  /// keeps the name the link gave, so it still names the item the book put in
  /// its spine.
  EpubTextContentFileRef _resolveContentDocument(
      EpubBookRef bookRef, String contentFileName) {
    final EpubTextContentFileRef? xhtml = bookRef.content.html[contentFileName];
    if (xhtml != null) {
      return xhtml;
    }
    final EpubManifestItem? item = bookRef.schema.package.manifest.items
        .firstWhereOrNull((EpubManifestItem candidate) =>
            const ZipPathResolver().decodeHref(candidate.href) ==
            contentFileName);
    if (item == null) {
      throw EpubUnresolvedReferenceException(
          'Incorrect EPUB manifest: item with href = "$contentFileName" is missing.');
    }
    final EpubTextContentFileRef? document =
        _findContentDocumentOnFallbackChain(bookRef, item, <String>{});
    if (document == null) {
      throw EpubUnresolvedReferenceException(
          'Incorrect EPUB manifest: item with href = "$contentFileName" has no content document to show.');
    }
    return document;
  }

  /// [item] as a text file when it is a content document, else the first one
  /// on its chain of fallbacks; null when the chain ends without one.
  /// [visited] holds the ids already on the chain, so a ring of fallbacks
  /// ends too.
  EpubTextContentFileRef? _findContentDocumentOnFallbackChain(
      EpubBookRef bookRef, EpubManifestItem item, Set<String> visited) {
    final EpubContentFileRef? file =
        bookRef.content.allFiles[const ZipPathResolver().decodeHref(item.href)];
    if (file != null && _isContentDocument(file.contentType)) {
      return file.toTextFile();
    }
    final String? fallbackId = item.fallback;
    if (fallbackId == null || !visited.add(item.id)) {
      return null;
    }
    final EpubManifestItem? fallback = bookRef.schema.package.manifest.items
        .firstWhereOrNull((EpubManifestItem other) => other.id == fallbackId);
    return fallback == null
        ? null
        : _findContentDocumentOnFallbackChain(bookRef, fallback, visited);
  }

  /// Whether a file of [type] is a content document, which a navigation may
  /// link and a reader may open as a page.
  bool _isContentDocument(EpubContentType type) {
    switch (type) {
      case EpubContentType.xhtml11:
      case EpubContentType.imageSvg:
      case EpubContentType.dtbook:
      case EpubContentType.oeb1Document:
        return true;
      default:
        return false;
    }
  }

  /// Some producers cut one source document into `_split_`-suffixed siblings.
  /// The navigation names only the first, so the chapter carries the rest of
  /// the family with it, in manifest order.
  Map<String, EpubTextContentFileRef> _findSplitSiblings(
      EpubBookRef bookRef, String contentFileName) {
    if (!contentFileName.contains('_split_')) {
      return const <String, EpubTextContentFileRef>{};
    }
    final String fileNamePart = contentFileName.split('_split_')[0];
    return <String, EpubTextContentFileRef>{
      for (final MapEntry<String, EpubTextContentFileRef> entry
          in bookRef.content.html.entries)
        if (entry.key.contains(fileNamePart) && entry.key != contentFileName)
          entry.key: entry.value,
    };
  }
}
