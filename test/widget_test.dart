import 'package:flutter_test/flutter_test.dart';
import 'package:mirza_school/localization/app_strings.dart';

void main() {
  test('app branding uses the school name in English and Arabic', () {
    expect(
      AppStrings('en').text('account_title'),
      'Mirza School account',
    );
    expect(
      AppStrings('ar').text('account_title'),
      'حساب المدرسة الميرزائية',
    );
  });
}
