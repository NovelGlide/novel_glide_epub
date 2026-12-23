import 'package:collection/collection.dart' show IterableExtension;

import '../ref_entities/epub_book_ref.dart';
import '../schema/opf/epub_manifest_item.dart';
import '../schema/opf/epub_package.dart';
import '../schema/opf/epub_version.dart';
import '../utils/zip_path_resolver.dart';

/// What a navigation's links are resolved against: the book, the directory
/// the links are relative to, and its manifest and spine, looked up once for
/// all the chapters.
class ChapterSource {
  const ChapterSource._({
    required this.bookRef,
    required this.ncxDirectory,
    required this.itemsByFileName,
    required this.spineIndexesById,
  });

  factory ChapterSource.fromBook(EpubBookRef bookRef) {
    final EpubPackage package = bookRef.schema.package;
    final Map<String, List<EpubManifestItem>> itemsByFileName =
        <String, List<EpubManifestItem>>{};
    for (final EpubManifestItem item in package.manifest.items) {
      itemsByFileName
          .putIfAbsent(
              _pathResolver.decodeHref(item.href), () => <EpubManifestItem>[])
          .add(item);
    }
    return ChapterSource._(
      bookRef: bookRef,
      ncxDirectory: _findNcxDirectory(package),
      itemsByFileName: itemsByFileName,
      spineIndexesById: <String, int>{
        for (final (int index, EpubManifestItem item)
            in package.spineItems.indexed)
          item.id: index,
      },
    );
  }

  static const ZipPathResolver _pathResolver = ZipPathResolver();

  final EpubBookRef bookRef;

  /// The directory an EPUB 2 book's NCX file is in; empty for the package
  /// document's own directory, and for an EPUB 3 book.
  final String ncxDirectory;

  /// The manifest's items by decoded file name. A name has one item, unless
  /// the manifest lists the file twice, which the spec forbids.
  final Map<String, List<EpubManifestItem>> itemsByFileName;

  /// Where each manifest id sits in [EpubPackage.spineItems]; the last wins
  /// when the spine names it twice.
  final Map<String, int> spineIndexesById;

  static String _findNcxDirectory(EpubPackage package) {
    if (package.version != EpubVersion.epub2) {
      return '';
    }
    final String? tocId = package.spine.tableOfContents?.toLowerCase();
    final EpubManifestItem? ncx = package.manifest.items.firstWhereOrNull(
        (EpubManifestItem item) => item.id.toLowerCase() == tocId);
    return ncx == null
        ? ''
        : _pathResolver.getDirectoryPath(_pathResolver.decodeHref(ncx.href));
  }
}
