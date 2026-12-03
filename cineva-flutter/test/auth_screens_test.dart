import 'package:cineva_flutter/screens/auth/login_screen.dart';
import 'package:cineva_flutter/screens/auth/register_screen.dart';
import 'package:cineva_flutter/screens/auth/reset_password_screen.dart';
import 'package:cineva_flutter/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _authApp(Widget home) {
  return MaterialApp(theme: buildAppTheme(), home: home);
}

void main() {
  testWidgets('login form renders and validates empty fields', (tester) async {
    await tester.pumpWidget(_authApp(const LoginScreen()));

    expect(find.text('Selamat datang kembali'), findsOneWidget);
    final signInBtn = find.text('Masuk');
    expect(signInBtn, findsOneWidget);

    await tester.ensureVisible(signInBtn);
    await tester.tap(signInBtn);
    await tester.pump();

    expect(find.text('Email wajib diisi.'), findsOneWidget);
    expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);
  });

  testWidgets('login screen opens the register screen', (tester) async {
    await tester.pumpWidget(_authApp(const LoginScreen()));

    final createAccount = find.text('Buat akun');
    await tester.ensureVisible(createAccount);
    await tester.tap(createAccount);
    await tester.pumpAndSettle();

    expect(find.text('Buat akun kamu'), findsOneWidget);
    expect(find.text('Buat akun'), findsOneWidget);
  });

  testWidgets('register form renders its fields', (tester) async {
    await tester.pumpWidget(_authApp(const RegisterScreen()));

    expect(find.text('Buat akun kamu'), findsOneWidget);
    expect(find.text('Nama lengkap'), findsOneWidget);
    expect(find.text('Konfirmasi kata sandi'), findsOneWidget);
  });

  testWidgets('login screen exposes forgot password dialog', (tester) async {
    await tester.pumpWidget(_authApp(const LoginScreen()));

    final forgotBtn = find.text('Lupa kata sandi?');
    expect(forgotBtn, findsOneWidget);
    await tester.tap(forgotBtn);
    await tester.pumpAndSettle();

    expect(find.text('Atur ulang kata sandi'), findsOneWidget);
    expect(find.text('Kirim tautan'), findsOneWidget);
  });

  testWidgets('reset password screen validates matching passwords', (
    tester,
  ) async {
    await tester.pumpWidget(_authApp(const ResetPasswordScreen()));

    expect(find.text('Atur kata sandi baru'), findsOneWidget);
    await tester.tap(find.text('Perbarui kata sandi'));
    await tester.pump();

    expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);
    expect(find.text('Konfirmasi kata sandi kamu.'), findsOneWidget);
  });
}
