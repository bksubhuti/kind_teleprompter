import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

class DocumentParserService {

  /// Parses a local [File] according to its extension.
  static String parseFile(File file) {
    try {
      final ext = p.extension(file.path).toLowerCase();
      if (ext == '.docx') {
        final bytes = file.readAsBytesSync();
        return parseDocxBytes(bytes);
      } else {
        return file.readAsStringSync();
      }
    } catch (e) {
      debugPrint('Error parsing file ${file.path}: $e');
      return '';
    }
  }

  /// Parses raw byte data based on file extension.
  static String parseBytes(List<int> bytes, {required String extension}) {
    try {
      if (extension == '.docx') {
        return parseDocxBytes(bytes);
      } else {
        return String.fromCharCodes(bytes);
      }
    } catch (e) {
      debugPrint('Error parsing bytes: $e');
      return '';
    }
  }

  /// Extracts text from a .docx byte buffer by unzipping word/document.xml
  /// and concatenating paragraph text nodes (<w:p> and <w:t>).
  static String parseDocxBytes(List<int> bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final docFile = archive.findFile('word/document.xml');
      if (docFile == null) return '';

      final xmlContent = docFile.content;
      String xmlString = '';
      if (xmlContent is List<int>) {
        xmlString = String.fromCharCodes(xmlContent);
      } else if (xmlContent is String) {
        xmlString = xmlContent;
      }

      final paragraphRegex = RegExp(r'<w:p\b[^>]*>(.*?)</w:p>', dotAll: true);
      final textNodeRegex = RegExp(r'<w:t\b[^>]*>(.*?)</w:t>', dotAll: true);

      final List<String> paragraphs = [];

      for (final pMatch in paragraphRegex.allMatches(xmlString)) {
        final pXml = pMatch.group(1) ?? '';
        final List<String> textPieces = [];

        for (final tMatch in textNodeRegex.allMatches(pXml)) {
          final rawText = tMatch.group(1) ?? '';
          textPieces.add(_decodeXmlEntities(rawText));
        }

        final fullParagraph = textPieces.join('').trim();
        if (fullParagraph.isNotEmpty) {
          paragraphs.add(fullParagraph);
        }
      }

      return paragraphs.join('\n\n');
    } catch (e) {
      debugPrint('Error parsing docx bytes: $e');
      return '';
    }
  }

  static String _decodeXmlEntities(String text) {
    return text
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }
}
