import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:Trimso/login_page.dart';
import 'package:Trimso/platform_charge_service.dart';
import 'package:Trimso/reset_password_page.dart';
import 'package:Trimso/signin_page.dart';
import 'package:Trimso/terms_and_conditions_page.dart';

void main() {
  group('PlatformChargeService unit tests', () {
    test('normalizes and formats city names consistently', () {
      expect(PlatformChargeService.normalizeCityName('  Pune City '), 'pune');
      expect(PlatformChargeService.normalizeCityName('Mumbai, Maharashtra'), 'mumbai');
      expect(PlatformChargeService.formatCityDisplayName('navi mumbai'), 'Navi Mumbai');
    });

    test('extracts city from structured address strings', () {
      expect(
        PlatformChargeService.extractCityFromAddress('Baner Road, Pune, Maharashtra'),
        'Pune',
      );
      expect(
        PlatformChargeService.extractCityFromAddress('MG Road, Bengaluru, Karnataka, India'),
        'Bengaluru',
      );
      expect(PlatformChargeService.extractCityFromAddress('   '), isNull);
    });

    test('calculates booking breakdown cleanly without discounting platform fee', () {
      final breakdown = PlatformChargeService.calculateBookingBreakdown(
        serviceAmount: 400,
        appliedDiscount: 100,
        platformBookingCharge: 15,
        platformChargeCity: 'Pune',
        platformChargeConfigId: 3,
      );

      expect(breakdown.serviceAmount, 400.0);
      expect(breakdown.couponDiscount, 100.0);
      expect(breakdown.amountPayableToSalon, 300.0);
      expect(breakdown.platformBookingCharge, 15.0);
      expect(breakdown.totalBookingAmount, 315.0);
      expect(breakdown.platformChargeCity, 'Pune');
    });
  });

  testWidgets('ResetPasswordPage renders expected inputs and CTA', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ResetPasswordPage()));
    await tester.pumpAndSettle();

    expect(find.text('Create New Password'), findsOneWidget);
    expect(find.text('Update Password'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('TermsAndConditionsPage displays key sections and Before You Pay', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: TermsAndConditionsPage(showAcceptButton: true)),
    );
    await tester.pumpAndSettle();

    expect(find.text('TRIMSO – TERMS & CONDITIONS'), findsOneWidget);
    expect(find.text('Before You Pay – Please Read'), findsOneWidget);
    expect(find.text('I Agree & Continue'), findsOneWidget);
  });

  testWidgets('LoginPage blocks login until Terms & Conditions checkbox is checked', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.pumpAndSettle();

    final emailSignInButton = find.text('Sign in with email');
    await tester.ensureVisible(emailSignInButton);
    await tester.tap(emailSignInButton);
    await tester.pumpAndSettle();

    // Still on LoginPage with reminder snackbar shown
    expect(find.byType(SignInPage), findsNothing);
    expect(find.textContaining('Please accept the Trimso Terms & Conditions'), findsOneWidget);

    // Check the Terms checkbox and tap Sign in with email again
    final checkbox = find.byType(Checkbox);
    await tester.ensureVisible(checkbox);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    await tester.ensureVisible(emailSignInButton);
    await tester.tap(emailSignInButton);
    await tester.pumpAndSettle();

    expect(find.byType(SignInPage), findsOneWidget);
  });
}
