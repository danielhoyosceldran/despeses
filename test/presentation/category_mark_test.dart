import 'package:despeses/data/database.dart';
import 'package:despeses/presentation/widgets/category_mark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Category category(String id, {String? parent, String type = 'expense', int position = 0, String? icon, String? color}) =>
      Category(
        id: id,
        type: type,
        parentId: parent,
        name: id,
        icon: icon,
        color: color,
        isDefault: false,
        position: position,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  test('top categories are numbered within their type, in their order', () {
    final marks = categoryMarksOf([
      category('home', position: 1),
      category('food', position: 0),
      category('salary', type: 'income', position: 0),
    ]);
    expect(marks['food']!.index, 0);
    expect(marks['home']!.index, 1);
    expect(marks['salary']!.index, 0);
  });

  test('a subcategory takes what it lacks from its ancestors', () {
    final marks = categoryMarksOf([
      category('food', icon: '🛒', color: '#43AA8B'),
      category('home', position: 1),
      category('market', parent: 'food'),
      category('fruit', parent: 'market', icon: '🍎'),
      category('rent', parent: 'home'),
    ]);
    expect(marks['market'], marks['food']);
    expect(marks['fruit']!.emoji, '🍎');
    expect(marks['fruit']!.color, const Color(0xFF43AA8B));
    expect(marks['rent']!.index, 1);
    expect(marks['rent']!.emoji, isNull);
  });
}
