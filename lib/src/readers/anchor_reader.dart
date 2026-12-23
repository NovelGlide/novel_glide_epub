import 'package:xml/xml.dart' as xml;

import '../utils/zip_path_resolver.dart';

/// Finds where the elements a navigation links to sit inside a content
/// document.
class AnchorReader {
  const AnchorReader();

  static const ZipPathResolver _pathResolver = ZipPathResolver();

  /// The place of each of [anchors] in [markup], as the steps an EPUB CFI
  /// takes from the root element down to it: a parent's nth child element is
  /// step `2 * n`.
  ///
  /// An anchor names an element's `id`, or the `name` of an old-style `<a>`,
  /// and may percent-escape it. One that no element carries is left out, and
  /// so is every anchor of a file that is not well-formed XML.
  Map<String, List<int>> findSteps(String markup, Set<String> anchors) {
    final xml.XmlElement root;
    try {
      root = xml.XmlDocument.parse(markup).rootElement;
    } on xml.XmlParserException {
      return const <String, List<int>>{};
    } on xml.XmlTagException {
      return const <String, List<int>>{};
    }

    final Map<String, xml.XmlElement> elementsById =
        _listFirstElementsByAttribute(root, 'id');
    final Map<String, xml.XmlElement> elementsByName =
        _listFirstElementsByAttribute(root, 'name');
    final Map<String, List<int>> stepsByAnchor = <String, List<int>>{};
    for (final String anchor in anchors) {
      final String decodedAnchor = _pathResolver.decodeHref(anchor);
      final xml.XmlElement? element = elementsById[anchor] ??
          elementsById[decodedAnchor] ??
          elementsByName[decodedAnchor];
      if (element != null) {
        stepsByAnchor[anchor] = _listStepsTo(element);
      }
    }
    return stepsByAnchor;
  }

  /// The elements under [root] by their [attribute]; the first in the document
  /// wins, as a link to it does.
  Map<String, xml.XmlElement> _listFirstElementsByAttribute(
      xml.XmlElement root, String attribute) {
    final Map<String, xml.XmlElement> elementsByValue =
        <String, xml.XmlElement>{};
    for (final xml.XmlElement element in root.descendantElements) {
      final String? value = element.getAttribute(attribute);
      if (value != null) {
        elementsByValue.putIfAbsent(value, () => element);
      }
    }
    return elementsByValue;
  }

  List<int> _listStepsTo(xml.XmlElement element) => <int>[
        for (final xml.XmlElement pathElement in element.ancestorElements
            .toList()
            .reversed
            .followedBy(<xml.XmlElement>[element]))
          if (pathElement.parentElement case final xml.XmlElement parent)
            (parent.childElements.toList().indexOf(pathElement) + 1) * 2,
      ];
}
