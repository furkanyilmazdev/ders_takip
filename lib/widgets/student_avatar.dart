import 'package:flutter/material.dart';

import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/turkish_format.dart';

/// Öğrencinin baş harflerini, ona özel fosforlu renkte bir kutuda gösterir.
class StudentAvatar extends StatelessWidget {
  const StudentAvatar({super.key, required this.student, this.radius = 20});

  final Student student;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colorForStudentId(student.id),
        borderRadius: BorderRadius.circular(radius * 0.7),
      ),
      child: Text(
        initialsOf(student.name),
        style: TextStyle(
          fontFamily: AppTheme.displayFont,
          color: AppTheme.ink,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.8,
        ),
      ),
    );
  }
}
