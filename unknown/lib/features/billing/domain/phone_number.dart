import 'package:unknown/core/errors/app_exception.dart';

String normalizeIndianMobile(String input) {
  final cleaned = input.replaceAll(RegExp(r'[\s\-]'), '');
  if (cleaned.isEmpty) {
    throw const ValidationException('Phone number cannot be empty');
  }

  String nationalNumber;
  if (cleaned.startsWith('+91')) {
    nationalNumber = cleaned.substring(3);
  } else if (!cleaned.startsWith('+')) {
    nationalNumber = cleaned;
  } else {
    throw ValidationException(
      'Only Indian mobile numbers (+91) are supported: $input',
    );
  }

  final tenDigitRegex = RegExp(r'^[6-9]\d{9}$');
  if (!tenDigitRegex.hasMatch(nationalNumber)) {
    throw ValidationException('Invalid Indian mobile number: $input');
  }

  return '+91$nationalNumber';
}
