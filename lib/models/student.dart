import 'package:uuid/uuid.dart';

class Student {
  final String id;
  final String name;
  final String? meetLink;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  Student({
    String? id,
    required this.name,
    this.meetLink,
    DateTime? updatedAt,
    this.deletedAt,
  }) : id = id ?? const Uuid().v4(),
       updatedAt = updatedAt ?? DateTime.now().toUtc();

  /// Kaydı yerinde değiştirmek yerine aynı id ve yeni updatedAt ile
  /// yeni bir sürüm üretir. clearDeletedAt: silinmiş kaydı geri getirir.
  Student copyWith({
    String? name,
    String? meetLink,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Student(
      id: id,
      name: name ?? this.name,
      meetLink: meetLink ?? this.meetLink,
      updatedAt: DateTime.now().toUtc(),
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }
}
