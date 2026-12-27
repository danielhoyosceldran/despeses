import 'dart:io';

import 'package:despeses/domain/links/link_metadata.dart';
import 'package:despeses/domain/links/link_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final page = Uri.parse('https://shop.example/item/1');

  test('reads the schema.org product, and prefers the Open Graph text and photo', () {
    final found = LinkMetadata.parse('''
<html><head>
<title>Shop | Lamp</title>
<meta property="og:title" content="Lamp - Shop">
<meta property="og:description" content="A  nice
 lamp">
<meta property="og:image" content="/img/lamp.jpg">
<script type="application/ld+json">not json</script>
<script type="application/ld+json">
{"@graph":[{"@type":"BreadcrumbList"},{"@type":["Product"],"name":"Desk lamp &amp; bulb",
"image":["https://cdn.example/a.jpg"],"offers":[{"price":"49.90","priceCurrency":"eur"}]}]}
</script></head></html>''', page);
    expect(found.title, 'Desk lamp & bulb');
    expect(found.description, 'A nice lamp');
    expect(found.priceCents, 4990);
    expect(found.currency, 'EUR');
    expect('${found.imageUrl}', 'https://shop.example/img/lamp.jpg');
  });

  test('falls back to price tags, microdata and the page title', () {
    final tags = LinkMetadata.parse(
        '<title> Chair </title><meta property="product:price:amount" content="1.299,00">'
        '<meta property="product:price:currency" content="EUR">',
        page);
    expect((tags.title, tags.priceCents, tags.currency), ('Chair', 129900, 'EUR'));

    final micro = LinkMetadata.parse(
        '<span itemprop="priceCurrency" content="USD"></span><span itemprop="price">\$20</span>', page);
    expect((micro.priceCents, micro.currency), (2000, 'USD'));

    expect(LinkMetadata.parse('<p>Hello</p>', page).isEmpty, isTrue);
  });

  test('never takes an image that is not on the web', () {
    final found = LinkMetadata.parse('<meta property="og:image" content="file:///etc/x.png">', page);
    expect(found.imageUrl, isNull);
  });

  test('reads prices written in either way', () {
    for (final (text, cents) in <(Object, int?)>[
      ('1.299,00 €', 129900),
      ('1,299.00', 129900),
      ('1.299 €', 129900),
      ('1.234.567', null),
      ('19,9', 1990),
      ('19.99', 1999),
      ("1'299.50", 129950),
      ('0.999', 100),
      (249.9, 24990),
      (20, 2000),
      ('Free', null),
      ('0', null),
    ]) {
      expect(LinkMetadata.parsePrice(text), cents, reason: '$text');
    }
  });

  test('finds the link in what is pasted', () {
    expect('${LinkReader.urlIn('Look at this: https://a.example/x?y=1 nice')}', 'https://a.example/x?y=1');
    expect('${LinkReader.urlIn(' shop.example/a ')}', 'https://shop.example/a');
    for (final text in ['', 'a lamp', 'lamp', 'me@example.com', 'file:///etc/passwd', 'javascript://x.y']) {
      expect(LinkReader.urlIn(text), isNull, reason: text);
    }
  });

  group('over the network', () {
    late HttpServer server;
    late Uri base;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://127.0.0.1:${server.port}/');
      server.listen((request) async {
        final response = request.response;
        switch (request.uri.path) {
          case '/moved':
            await response.redirect(base.resolve('/shop/lamp'));
            return;
          case '/shop/lamp':
            response.headers.contentType = ContentType('text', 'html', charset: 'iso-8859-1');
            response.add([...'<title>L'.codeUnits, 0xE1, ...'mpara</title><meta property="og:image" content="a.png">'.codeUnits]);
          case '/a.png':
            response.headers.contentType = ContentType('image', 'png');
            response.add([1, 2, 3]);
          case '/slow':
            return;
          default:
            response.statusCode = 403;
        }
        await response.close();
      });
    });

    tearDown(() => server.close(force: true));

    test('follows redirects, and reads the page in its own charset', () async {
      final found = await LinkReader().read(base.resolve('/moved'));
      expect(found.title, 'Lámpara');
      expect(found.imageUrl, base.resolve('/shop/a.png'));
    });

    test('a link to an image is its own photo', () async {
      expect((await LinkReader().read(base.resolve('/a.png'))).imageUrl, base.resolve('/a.png'));
      expect(await LinkReader().readImage(base.resolve('/a.png')), [1, 2, 3]);
    });

    test('a refusal or a page that never answers fails', () async {
      await expectLater(LinkReader().read(base.resolve('/no')), throwsA(isA<HttpException>()));
      await expectLater(LinkReader(timeout: const Duration(milliseconds: 200)).read(base.resolve('/slow')),
          throwsA(anything));
    });
  });
}
