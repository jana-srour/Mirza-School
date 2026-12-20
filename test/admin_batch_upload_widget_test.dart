import 'package:mirza_school/screens/admin/admin_batch_upload_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final language in [
    (
      locale: const Locale('ar'),
      title: 'رفع مجموعة ملفات',
      noCategory: 'بلا تصنيف',
    ),
    (
      locale: const Locale('en'),
      title: 'Batch upload',
      noCategory: 'No category',
    ),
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
        expect(find.text(language.noCategory), findsOneWidget);
      },
    );
  }

  testWidgets('batch upload state survives switching to the library tab', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Studio'),
                  Tab(text: 'Library'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                SingleChildScrollView(
                  child: AdminBatchUploadWidget(
                    categories: const ['Books'],
                    subfoldersForCategory: (_) => const [],
                    onConfigureArchiveKeys: () {},
                    onPublished: () {},
                  ),
                ),
                const Center(child: Text('Library inventory')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Books').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Studio'));
    await tester.pumpAndSettle();

    expect(find.text('Books'), findsOneWidget);
  });
}
