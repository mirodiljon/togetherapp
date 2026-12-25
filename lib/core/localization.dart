import 'package:flutter/widgets.dart';

String tr(BuildContext context, {required String uz, required String en}) {
  return trForLanguage(
    Localizations.localeOf(context).languageCode,
    uz: uz,
    en: en,
  );
}

String trForLanguage(
  String languageCode, {
  required String uz,
  required String en,
}) => languageCode == 'en' ? en : uz;
