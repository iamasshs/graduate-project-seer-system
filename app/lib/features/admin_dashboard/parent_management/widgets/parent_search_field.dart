import 'package:flutter/material.dart';

class ParentSearchField extends StatelessWidget {
  const ParentSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const borderColor = Color(0xFFE1E8EF);
    const iconColor = Color(0xFF376F9D);
    const textColor = Color(0xFF17283B);

    return TextField(
      controller: controller,
      onChanged: onChanged,
      textDirection: TextDirection.rtl,
      style: const TextStyle(color: textColor, fontSize: 16),
      decoration: InputDecoration(
        hintText: 'ابحث عن ولي أمر بالاسم...',
        hintStyle: const TextStyle(color: Color(0xFF9AA9B8), fontSize: 14),
        prefixIcon: const Icon(Icons.search, color: iconColor),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: iconColor, width: 1.5),
        ),
      ),
    );
  }
}
