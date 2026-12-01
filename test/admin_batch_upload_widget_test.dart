import 'package:mirza_school/screens/admin/admin_batch_upload_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final language in [
    (locale: const Locale('ar'), title: 'رفع مجموعة ملفات'),
    (locale: const Locale('en'), title: 'Batch upload'),
  ]) {
    testWidgets(
      'batch uploader follows the selected app language (${language.locale.languageCode})',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(
          MaterialApp(
            locale: language.locale,
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: SingleChildScrollView(
                child: AdminBatchUploadWidget(
                  categories: const ['Books'],
                  subfoldersForCategory: (_) => const [],
                  onConfigureArchiveKeys: () {},
                  onPublished: () {},
                ),
              ),
            ),
          ),
        );

        expect(find.text(language.title), findsOneWidget);
      },
    );
  }
}
