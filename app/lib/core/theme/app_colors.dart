import 'package:flutter/material.dart';

abstract final class AppColors {
  // Approved Maneeo brand primitives. UI code should consume the semantic
  // roles below so colour continues to describe hierarchy and state.
  static const warmIvory = Color(0xFFF7F3E9);
  static const white = Color(0xFFFFFFFF);
  static const maneeoGreen = Color(0xFF246B45);
  static const paleGreen = Color(0xFFDCEBDF);
  static const turmeric = Color(0xFFD8892B);
  static const charcoal = Color(0xFF242722);

  static const canvas = warmIvory;
  static const surface = white;
  static const surfaceLow = Color(0xFFFCF9F2);
  static const raised = Color(0xFFF0EADF);
  static const surfaceHigh = Color(0xFFE8E1D5);
  static const surfaceHighest = Color(0xFFDED6C9);
  static const ink = charcoal;
  static const mutedInk = Color(0xFF51574F);
  static const faintInk = Color(0xFF686E66);
  static const outline = Color(0xFF8D9188);
  static const outlineSoft = Color(0xFFD8D2C6);
  static const action = maneeoGreen;
  static const actionContainer = paleGreen;
  static const ordersContainer = paleGreen;
  static const copper = turmeric;
  static const copperContainer = Color(0xFFF8E5C7);
  static const success = maneeoGreen;
  static const successContainer = paleGreen;
  static const warning = Color(0xFF8A520D);
  static const warningContainer = Color(0xFFF7E4C1);
  static const error = Color(0xFFBA1A1A);
  static const errorContainer = Color(0xFFFFDAD6);
}
