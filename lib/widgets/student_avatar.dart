import 'package:flutter/material.dart';

import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/turkish_format.dart';

/// Öğrencinin baş harflerini, ona özel renkte bir daire içinde gösterir.
class StudentAvatar extends StatelessWidget {
  const StudentAvatar({super.key, required this.student, this.radius = 20});

  final Student student;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final color = colorForStudentId(student.id);
    return CircleAvatar(
      radius: radius,
      backgroundColor: color.withValues(alpha: 0.18),
      child: Text(
        initialsOf(student.name),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: radius * 0.75,
        ),
      ),
    );
  }
}
