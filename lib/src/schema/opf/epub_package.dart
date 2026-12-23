import 'package:equatable/equatable.dart';

import '../../utils/unmodifiable_iterable.dart';
import 'epub_guide.dart';
import 'epub_manifest.dart';
import 'epub_manifest_item.dart';
import 'epub_metadata.dart';
import 'epub_spine.dart';
import 'epub_spine_item_ref.dart';
import 'epub_version.dart';

class EpubPackage extends Equatable {
  const EpubPackage({
    required this.version,
    required this.metadata,
    required this.manifest,
    required this.spine,
    this.guide,
  });

  final EpubVersion version;
  final EpubMetadata metadata;
  final EpubManifest manifest;
  final EpubSpine spine;

  /// Null when the package has no `<guide>`: OPF 2 makes the element
  /// optional, and EPUB 3 deprecates it.
  final EpubGuide? guide;

  /// The manifest items the spine lists, in reading order. An entry whose
  /// `idref` names no manifest item is left out.
  List<EpubManifestItem> get spineItems {
    final Map<String, EpubManifestItem> itemsById =
        <String, EpubManifestItem>{};
    for (final EpubManifestItem item in manifest.items) {
      itemsById.putIfAbsent(item.id, () => item);
    }
    return <EpubManifestItem>[
      for (final EpubSpineItemRef itemRef in spine.items)
        if (itemsById[itemRef.idRef] case final EpubManifestItem item) item,
    ].toUnmodifiableList();
  }

  @override
  List<Object?> get props =>
      <Object?>[version, metadata, manifest, spine, guide];
}
