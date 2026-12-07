import 'dart:async';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';

String actionErrorMessage(Object error) {
  if (error is StateError) return error.message;
  if (error is FormatException) return error.message;
  if (error is GoogleSignInException) {
    return switch (error.code) {
      GoogleSignInExceptionCode.clientConfigurationError => 'Google connection is not configured in this app build. Configure the Google OAuth client ID and Android signing certificate, then rebuild. Local tracking and SMS still work.',
      GoogleSignInExceptionCode.providerConfigurationError => 'Google sign-in is unavailable. Check Google Play services and your Google account on this device.',
      GoogleSignInExceptionCode.canceled => 'Google sign-in was cancelled. If no account chooser appeared, check the app’s Google OAuth configuration.',
      _ => 'Google sign-in could not finish. Check your connection and try connecting Google again.',
    };
  }
  if (error is SocketException || error is TimeoutException) {
    return 'Could not reach the service. Check your internet connection and retry. Local records are kept.';
  }
  return 'Unable to complete this action. Check permissions, connectivity, and setup.';
}
