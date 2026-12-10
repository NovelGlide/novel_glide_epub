import 'package:equatable/equatable.dart';

class EpubChapter extends Equatable {
  const EpubChapter({
    required this.title,
    required this.contentFileName,
    required this.htmlContent,
    this.anchor,
    this.subChapters = const <EpubChapter>[],
    this.otherContentFileNames = const <String>[],
  });

  final String title;

  /// The decoded file name the navigation links to, normally a key of
  /// `EpubContent.html`.
  ///
  /// A link may name another kind of content document, an SVG page (a key of
  /// `EpubContent.images`) or EPUB 2's DTBook or OEB 1 document, or an item
  /// that is no content document, a page image in a manga say, whose
  /// fallback [htmlContent] is. Either way this is the name the link gave, so
  /// it still matches the item the book put in its spine.
  final String contentFileName;

  /// The fragment after `#` in the navigation's link; null when it has none.
  final String? anchor;
  final String htmlContent;
  final List<EpubChapter> subChapters;
  final List<String> otherContentFileNames;

  @override
  List<Object?> get props => <Object?>[
        title,
        contentFileName,
        anchor,
        htmlContent,
        subChapters,
        otherContentFileNames
      ];

  @override
  String toString() {
    return 'Title: $title, Subchapter count: ${subChapters.length}';
  }
}
