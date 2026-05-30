class BookGroup {
  final String id;
  final String name;
  final int sortOrder;

  const BookGroup({
    required this.id,
    required this.name,
    this.sortOrder = 0,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'sort_order': sortOrder,
      };

  factory BookGroup.fromMap(Map<String, dynamic> map) => BookGroup(
        id: map['id'] as String,
        name: map['name'] as String,
        sortOrder: map['sort_order'] as int? ?? 0,
      );
}
