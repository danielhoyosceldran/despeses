import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'link_metadata.dart';

/// Reads the web page of a link, and images. The only place in the app that
/// goes online, and only when the user gives it a link.
///
/// It says what it is and takes a no for an answer: shops that don't serve
/// previews just leave the fields to the user.
class LinkReader {
  LinkReader({this.timeout = const Duration(seconds: 12)});

  /// For the whole of a read, redirects included.
  final Duration timeout;

  static const _maxPage = 4 * 1024 * 1024;
  static const _maxImage = 15 * 1024 * 1024;

  /// The first web address in [text]: apps share links with words around them.
  /// One typed without a scheme counts when it is all there is.
  static Uri? urlIn(String text) {
    final trimmed = text.trim();
    final written = RegExp(r'https?://\S+', caseSensitive: false).firstMatch(trimmed)?[0];
    final candidate = written ?? (trimmed.contains(RegExp(r'[\s@]|://')) ? null : 'https://$trimmed');
    if (candidate == null) return null;
    final url = Uri.tryParse(candidate);
    if (url == null || !url.host.contains('.') || url.host.startsWith('.') || url.host.endsWith('.')) return null;
    return url;
  }

  /// Throws an [IOException] or a [TimeoutException] when the page can't be
  /// read.
  Future<LinkMetadata> read(Uri url) async {
    final page = await _get(url, accept: 'text/html,application/xhtml+xml,image/*;q=0.8', limit: _maxPage);
    if (page.type?.primaryType == 'image') return LinkMetadata(imageUrl: page.url);
    return LinkMetadata.parse(_decode(page.bytes, page.type?.charset), page.url);
  }

  Future<Uint8List> readImage(Uri url) async =>
      (await _get(url, accept: 'image/*', limit: _maxImage, whole: true)).bytes;

  /// Up to [limit] bytes of [url]. A longer answer is cut there or, when it is
  /// no use unless [whole], refused.
  Future<({Uint8List bytes, ContentType? type, Uri url})> _get(
    Uri url, {
    required String accept,
    required int limit,
    bool whole = false,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..userAgent = 'Mozilla/5.0 (compatible; LinkPreview/1.0)';
    try {
      return await () async {
        final request = await client.getUrl(url);
        request.headers.set(HttpHeaders.acceptHeader, accept);
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) throw HttpException('${response.statusCode}', uri: url);
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response) {
          bytes.add(chunk);
          if (bytes.length < limit) continue;
          if (whole) throw HttpException('Too large', uri: url);
          break;
        }
        final landed = response.redirects.fold(url, (from, step) => from.resolveUri(step.location));
        return (bytes: bytes.takeBytes(), type: response.headers.contentType, url: landed);
      }()
          .timeout(timeout);
    } finally {
      client.close(force: true);
    }
  }

  static String _decode(Uint8List bytes, String? charset) {
    final declared = charset ??
        RegExp('charset=["\']?([\\w-]+)', caseSensitive: false)
            .firstMatch(latin1.decode(Uint8List.sublistView(bytes, 0, bytes.length < 2048 ? bytes.length : 2048)))?[1];
    final isLatin = const {'iso-8859-1', 'iso-8859-15', 'latin1', 'windows-1252'}.contains(declared?.toLowerCase());
    return isLatin ? latin1.decode(bytes) : utf8.decode(bytes, allowMalformed: true);
  }
}
