import 'package:despeses/data/database.dart';
import 'package:despeses/presentation/widgets/category_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Category category(String id, {String? parent, String type = 'expense', int position = 0, String? color}) =>
      Category(
        id: id,
        type: type,
        parentId: parent,
        name: id,
        color: color,
        isDefault: false,
        position: position,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  test('top categories are numbered within their type, in their order', () {
    final colors = categoryColorsOf([
      category('home', position: 1),
      category('food', position: 0),
      category('salary', type: 'income', position: 0),
    ]);
    expect(colors['food']!.index, 0);
    expect(colors['home']!.index, 1);
    expect(colors['salary']!.index, 0);
  });

  test('a subcategory takes what it lacks from its ancestors', () {
    final colors = categoryColorsOf([
      category('food', color: '#43AA8B'),
      category('home', position: 1),
      category('market', parent: 'food'),
      category('fruit', parent: 'market'),
      category('rent', parent: 'home'),
    ]);
    expect(colors['market'], colors['food']);
    expect(colors['fruit']!.color, const Color(0xFF43AA8B));
    expect(colors['rent']!.index, 1);
  });
}
