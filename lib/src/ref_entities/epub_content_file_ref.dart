import 'dart:async';
import 'dart:convert' as convert;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:equatable/equatable.dart';

import '../entities/epub_content_type.dart';
import '../epub_exception.dart';
import '../utils/content_bytes.dart';
import '../utils/zip_path_resolver.dart';
import 'epub_text_content_file_ref.dart';

/// One manifest file, read from the archive on demand.
abstract class EpubContentFileRef extends Equatable {
  const EpubContentFileRef({
    required Archive epubArchive,
    required String contentDirectoryPath,
    required this.fileName,
    required this.contentType,
    required this.contentMimeType,
  })  : _epubArchive = epubArchive,
        _contentDirectoryPath = contentDirectoryPath;

  final Archive _epubArchive;

  /// The package document's directory, which [fileName] is relative to.
  final String _contentDirectoryPath;

  /// The manifest href with its percent-escapes decoded, relative to the
  /// package document's directory.
  final String fileName;
  final EpubContentType contentType;
  final String contentMimeType;

  /// The archive and the package document's directory are left out: the
  /// archive has no equality of its own, so with it the same file opened
  /// twice would give two refs that are never equal.
  @override
  List<Object?> get props => <Object?>[fileName, contentType, contentMimeType];

  ArchiveFile getContentFileEntry() {
    final String contentFilePath =
        const ZipPathResolver().combine(_contentDirectoryPath, fileName);
    final ArchiveFile? contentFileEntry =
        _epubArchive.findFile(contentFilePath);
    if (contentFileEntry == null) {
      throw EpubMissingArchiveEntryException(
          'EPUB parsing error: file $contentFilePath not found in archive.');
    }
    return contentFileEntry;
  }

  /// This file's bytes, as [openContentStream] gives them.
  Uint8List getContentStream() {
    return openContentStream(getContentFileEntry());
  }

  /// [contentFileEntry]'s bytes, as `ArchiveFile.content` gives them.
  ///
  /// An entry of a book this package opened is inflated again by each read,
  /// and its bytes are the caller's alone: nothing in the book keeps them. An
  /// entry a caller built returns the bytes it holds, shared with every other
  /// read of it: a `Uint8List`, or what is left of the stream of one made
  /// with `ArchiveFile.stream`; a plain `List<int>` is copied into a
  /// `Uint8List` each time. One made with no content throws
  /// [EpubMissingArchiveEntryException].
  Uint8List openContentStream(ArchiveFile contentFileEntry) {
    final ContentBytes? held = ContentBytes.wrap(contentFileEntry.content);
    if (held == null) {
      throw EpubMissingArchiveEntryException(
          'Incorrect EPUB file: content file "$fileName" specified in '
          'manifest is not found.');
    }
    final List<int> bytes = held.read();
    return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  }

  /// This file's bytes, as [openContentStream] gives them.
  Future<Uint8List> readContentAsBytes() async {
    return getContentStream();
  }

  Future<String> readContentAsText() async {
    return convert.utf8.decode(getContentStream());
  }

  /// The same archive entry as a text file ref, whatever this ref is.
  ///
  /// A content document the manifest types as binary, an SVG page, is an
  /// image of the book yet a document too; this is what lets it be read as
  /// the text it is.
  EpubTextContentFileRef toTextFile() => EpubTextContentFileRef(
        epubArchive: _epubArchive,
        contentDirectoryPath: _contentDirectoryPath,
        fileName: fileName,
        contentType: contentType,
        contentMimeType: contentMimeType,
      );
}
