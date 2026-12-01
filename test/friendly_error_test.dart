import 'package:chojay/core/utils/friendly_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('database guard messages are shown as written', () {
    const e = PostgrestException(message: 'You can\'t book yourself', code: '42501');
    expect(friendlyError(e), 'You can\'t book yourself');
  });

  test('raw row-level security errors are not shown', () {
    const e = PostgrestException(
      message: 'new row violates row-level security policy for table "x"',
      code: '42501',
    );
    expect(friendlyError(e), 'You don\'t have permission to do that.');
  });

  test('programming errors become a plain sentence', () {
    expect(friendlyError(TypeError()), 'Something went wrong. Please try again.');
  });

  test('connection problems say so', () {
    expect(friendlyError(Exception('SocketException: Failed host lookup')),
        'Check your internet connection and try again.');
  });
}
