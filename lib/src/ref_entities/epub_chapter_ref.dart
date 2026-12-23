import 'dart:async';

import 'package:equatable/equatable.dart';

import 'epub_text_content_file_ref.dart';

class EpubChapterRef extends Equatable {
  const EpubChapterRef({
    required this.epubTextContentFileRef,
    required this.title,
    required this.contentFileName,
    required this.manifestId,
    this.spineIndex,
    this.anchor,
    this.subChapters = const <EpubChapterRef>[],
    this.otherTextContentFileRefs = const <EpubTextContentFileRef>[],
    this.otherContentFileNames = const <String>[],
  });

  /// The document that stands for the chapter: the linked file itself when
  /// it is a content document, else the first one on its chain of fallbacks.
  final EpubTextContentFileRef epubTextContentFileRef;

  /// The rest of a chapter the producer split into several files, in
  /// the same order as [otherContentFileNames].
  final List<EpubTextContentFileRef> otherTextContentFileRefs;

  final String title;

  /// The decoded file name the navigation links to, normally a key of
  /// `EpubContentRef.html`.
  ///
  /// A link may name another kind of content document, an SVG page (a key of
  /// `EpubContentRef.images`) or EPUB 2's DTBook or OEB 1 document, or an
  /// item that is no content document, a page image in a manga say, whose
  /// fallback [epubTextContentFileRef] is. Either way this is the name the
  /// link gave, so it still matches the item the book put in its spine.
  final String contentFileName;

  /// The id of the manifest item [contentFileName] is.
  final String manifestId;

  /// Where that item sits in `EpubPackage.spineItems`, counted from 0: an EPUB
  /// CFI names the chapter's file `/6/{(spineIndex + 1) * 2}`. Null when the
  /// spine leaves it out.
  final int? spineIndex;

  /// The fragment after `#` in the navigation's link; null when it has none.
  final String? anchor;
  final List<EpubChapterRef> subChapters;

  /// The file names of [otherTextContentFileRefs].
  final List<String> otherContentFileNames;

  @override
  List<Object?> get props => <Object?>[
        epubTextContentFileRef,
        otherTextContentFileRefs,
        title,
        contentFileName,
        manifestId,
        spineIndex,
        anchor,
        subChapters,
        otherContentFileNames
      ];

  /// The chapter's own file followed by its split parts, read concurrently
  /// and joined in that order.
  Future<String> readHtmlContent() async {
    final List<String> contents = await Future.wait(<Future<String>>[
      epubTextContentFileRef.readContentAsText(),
      for (EpubTextContentFileRef otherContentFileRef
          in otherTextContentFileRefs)
        otherContentFileRef.readContentAsText(),
    ]);
    return contents.join();
  }

  @override
  String toString() {
    return 'Title: $title, Subchapter count: ${subChapters.length}';
  }
}
