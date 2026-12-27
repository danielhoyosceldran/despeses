import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// What a page says of itself, for previews and shops: Open Graph tags,
/// schema.org products (JSON-LD or microdata) and, failing those, its title.
class LinkMetadata {
  const LinkMetadata({this.title, this.description, this.priceCents, this.currency, this.imageUrl});

  final String? title;
  final String? description;
  final int? priceCents;

  /// ISO code of [priceCents], when the page gives it.
  final String? currency;
  final Uri? imageUrl;

  bool get isEmpty => title == null && description == null && priceCents == null && imageUrl == null;

  /// Reads [source], the page at [url].
  factory LinkMetadata.parse(String source, Uri url) {
    final document = html.parse(source);
    final meta = <String, String>{};
    for (final tag in document.querySelectorAll('meta')) {
      final name = tag.attributes['property'] ?? tag.attributes['name'] ?? tag.attributes['itemprop'];
      final content = _clean(tag.attributes['content']);
      if (name != null && content != null) meta.putIfAbsent(name.toLowerCase(), () => content);
    }
    final product = _productIn(document);
    final offer = _offerOf(product);

    int? price;
    String? currency;
    for (final (amount, code) in [
      (offer.price, offer.currency),
      (meta['product:price:amount'], meta['product:price:currency']),
      (meta['og:price:amount'], meta['og:price:currency']),
      (_itemprop(document, 'price'), _itemprop(document, 'pricecurrency')),
    ]) {
      price = parsePrice(amount);
      if (price == null) continue;
      currency = code?.toUpperCase();
      break;
    }

    return LinkMetadata(
      title: _clean(_text(product?['name'])) ??
          meta['og:title'] ??
          meta['twitter:title'] ??
          _clean(document.querySelector('title')?.text),
      description: meta['og:description'] ??
          _clean(_text(product?['description'])) ??
          meta['twitter:description'] ??
          meta['description'],
      priceCents: price,
      currency: currency,
      imageUrl: _imageUrl(meta['og:image:secure_url'] ?? meta['og:image'], url) ??
          _imageUrl(_firstImage(product?['image']), url) ??
          _imageUrl(meta['twitter:image'], url),
    );
  }

  /// "1.299,00 €", "1,299.00" or 249.9 in cents; null when it isn't a price.
  static int? parsePrice(Object? value) {
    if (value is num) return _cents(value.toDouble());
    if (value is! String) return null;
    final match = RegExp(r"\d[\d.,'\s\u00a0\u202f]*").firstMatch(value);
    if (match == null) return null;
    var digits = match[0]!.replaceAll(RegExp(r"['\s\u00a0\u202f]"), '').replaceAll(RegExp(r'[.,]+$'), '');
    final last = digits.lastIndexOf(RegExp('[.,]'));
    if (last != -1) {
      final separator = digits[last];
      final hasBoth = digits.contains('.') && digits.contains(',');
      final repeated = separator.allMatches(digits).length > 1;
      // Three digits after a lone separator are thousands: no price has
      // thousandths. "0.999" is the exception.
      final thousands = repeated || (!hasBoth && digits.length - last - 1 == 3 && !digits.startsWith('0'));
      final whole = digits.substring(0, thousands ? digits.length : last).replaceAll(RegExp('[.,]'), '');
      digits = thousands ? whole : '$whole.${digits.substring(last + 1)}';
    }
    final amount = double.tryParse(digits);
    return amount == null ? null : _cents(amount);
  }

  static int? _cents(double amount) {
    if (!amount.isFinite || amount <= 0 || amount >= 1000000) return null;
    final cents = (amount * 100).round();
    return cents == 0 ? null : cents;
  }

  static String? _clean(String? text) {
    final clean = text?.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean == null || clean.isEmpty ? null : clean;
  }

  /// JSON-LD text, which shops often leave with HTML entities or tags in it.
  static String? _text(Object? value) => value is String ? html.parseFragment(value).text : null;

  static String? _itemprop(Document document, String name) {
    for (final element in document.querySelectorAll('[itemprop]')) {
      if (element.attributes['itemprop']!.toLowerCase() != name) continue;
      final value = _clean(element.attributes['content'] ?? element.text);
      if (value != null) return value;
    }
    return null;
  }

  static Uri? _imageUrl(String? value, Uri page) {
    if (value == null) return null;
    final parsed = Uri.tryParse(value.trim());
    if (parsed == null) return null;
    final url = page.resolveUri(parsed);
    return url.isScheme('http') || url.isScheme('https') ? url : null;
  }

  static String? _firstImage(Object? value) => switch (value) {
        final String url => url,
        [final first, ...] => _firstImage(first),
        {'url': final Object url} => _firstImage(url),
        {'contentUrl': final Object url} => _firstImage(url),
        _ => null,
      };

  static Map<String, dynamic>? _productIn(Document document) {
    for (final script in document.querySelectorAll('script[type="application/ld+json"]')) {
      final Object? data;
      try {
        data = jsonDecode(script.text.trim());
      } on FormatException {
        continue;
      }
      final product = _findProduct(data, 0);
      if (product != null) return product;
    }
    return null;
  }

  static Map<String, dynamic>? _findProduct(Object? node, int depth) {
    if (depth > 4) return null;
    if (node is List) {
      for (final item in node) {
        final found = _findProduct(item, depth + 1);
        if (found != null) return found;
      }
    } else if (node is Map<String, dynamic>) {
      final type = node['@type'];
      final types = type is List ? type : [type];
      if (types.contains('Product') || types.contains('ProductGroup')) return node;
      return _findProduct(node['@graph'] ?? node['mainEntity'], depth + 1);
    }
    return null;
  }

  static ({Object? price, String? currency}) _offerOf(Map<String, dynamic>? product) {
    const nothing = (price: null, currency: null);
    if (product == null) return nothing;
    Object? first(Object? value) => value is List ? value.firstOrNull : value;
    final variant = first(product['hasVariant']);
    final offer = first(product['offers'] ?? (variant is Map ? variant['offers'] : null));
    if (offer is! Map) return nothing;
    final specification = first(offer['priceSpecification']);
    final detail = specification is Map ? specification : const {};
    final code = offer['priceCurrency'] ?? detail['priceCurrency'];
    return (
      price: offer['price'] ?? offer['lowPrice'] ?? detail['price'],
      currency: code is String ? code : null,
    );
  }
}
