import 'package:flutter/material.dart';

class AppColors {
  // Primary purple theme
  static const Color primary = Color(0xFF5B4B9E);
  static const Color primaryLight = Color(0xFF8B7AC7);
  static const Color primaryDark = Color(0xFF3D3270);

  // Accent colors
  static const Color accent = Color(0xFF7C4DFF);

  // Neutral colors
  static const Color darkGrey = Color(0xFF444444);
  static const Color lightGrey = Color(0xFF9E9E9E);
  static const Color background = Color(0xFFF5F7FA);
  static const Color cardBackground = Colors.white;

  // Status colors
  static const Color success = Color(0xFF2ECC71);
  static const Color error = Color(0xFFE74C3C);
  static const Color warning = Color(0xFFF39C12);
  static const Color info = Color(0xFF3498DB);

  // Check-in status colors
  static const Color checkedIn = Color(0xFF2ECC71);
  static const Color notCheckedIn = Color(0xFFE74C3C);

  // Gradient for header
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5B4B9E), Color(0xFF7C4DFF)],
  );
}

class AppTextStyles {
  static const TextStyle appBar = TextStyle(
    color: Colors.white,
    fontSize: 20,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle heading = TextStyle(
    color: AppColors.darkGrey,
    fontSize: 18,
    fontWeight: FontWeight.bold,
  );

  static const TextStyle subheading = TextStyle(
    color: AppColors.lightGrey,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle bodyText = TextStyle(
    color: AppColors.darkGrey,
    fontSize: 14,
  );

  static const TextStyle caption = TextStyle(
    color: AppColors.lightGrey,
    fontSize: 12,
  );
}
