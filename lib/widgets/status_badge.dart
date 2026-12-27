import 'package:flutter/material.dart';

/// Compact rounded pill badge used for verdicts, risk levels, and expiry tags.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    this.icon,
  });

  final String label;
  final Color foregroundColor;
  final Color backgroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Formats a [DateTime] as `DD.MM.YYYY` for Turkish UI labels.
String formatTurkishDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day.$month.${date.year}';
}

/// Formats a [DateTime] as `DD.MM.YYYY HH:mm` for scan history items.
String formatTurkishDateTime(DateTime date) {
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '${formatTurkishDate(date)} $hour:$minute';
}

/// Maps English or Turkish skin type keys to clean Turkish display labels.
String formatSkinTypeLabel(String skinType) {
  switch (skinType.trim().toLowerCase()) {
    case 'normal':
      return 'Normal';
    case 'dry':
    case 'kuru':
      return 'Kuru';
    case 'oily':
    case 'yağlı':
    case 'yagli':
      return 'Yağlı';
    case 'combination':
    case 'karma':
      return 'Karma';
    case 'sensitive':
    case 'hassas':
      return 'Hassas';
    case 'acne':
    case 'acne-prone':
    case 'akneli':
      return 'Akneli';
    default:
      return skinType;
  }
}
