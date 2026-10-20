import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_or.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
    Locale('or'),
  ];

  /// Snackbar after approving a store access request fails because the network or server was unavailable. The outcome is unknown, so the user is told to refresh before retrying.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t approve {name}. Check your connection and refresh to see if it went through.'**
  String networkActionFailedApprove(String name);

  /// Snackbar after rejecting a store access request fails because the network or server was unavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reject {name}. Check your connection and refresh to see if it went through.'**
  String networkActionFailedReject(String name);

  /// Snackbar after changing a staff member's roles fails because the network or server was unavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update roles for {name}. Check your connection and refresh to see if it went through.'**
  String networkActionFailedUpdateRoles(String name);

  /// Snackbar after suspending a staff member fails because the network or server was unavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t suspend {name}. Check your connection and refresh to see if it went through.'**
  String networkActionFailedSuspend(String name);

  /// Snackbar after reactivating a suspended staff member fails because the network or server was unavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reactivate {name}. Check your connection and refresh to see if it went through.'**
  String networkActionFailedReactivate(String name);

  /// Error state on the Inactive products screen when the list cannot be loaded.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load inactive products. Check your connection and try again.'**
  String get inactiveProductsLoadFailed;

  /// Button that repeats the failed operation shown above it.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// Empty state on the Inactive products screen. 'Inactive' means hidden from Inventory and Billing while its history is kept.
  ///
  /// In en, this message translates to:
  /// **'No inactive products. Products you make inactive appear here so you can restore them.'**
  String get inactiveProductsEmpty;

  /// User-facing message for the backend error code 'network_unavailable'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the server. Check your internet connection and try again.'**
  String get errNetworkUnavailable;

  /// User-facing message for the backend error code 'server_unavailable'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'The server isn\'t available right now. Try again in a few minutes.'**
  String get errServerUnavailable;

  /// User-facing message for the backend error code 'internal_server_error'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong on our side. Try again in a few minutes.'**
  String get errUnexpectedServer;

  /// User-facing message for the backend error code 'authentication_required'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Your session has ended. Sign in again to continue.'**
  String get errAuthRequired;

  /// User-facing message for the backend error code 'forbidden'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have access to this store.'**
  String get errStoreAccessDenied;

  /// User-facing message for the backend error code 'permission_denied'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to do this. Ask the store owner.'**
  String get errPermissionDenied;

  /// User-facing message for the backend error code 'invalid_join_code'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'No store matches this join code. Check the code with the store owner.'**
  String get errInvalidJoinCode;

  /// User-facing message for the backend error code 'already_store_member'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'You are already a member of this store.'**
  String get errAlreadyStoreMember;

  /// User-facing message for the backend error code 'access_request_pending'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Your request to join this store is already waiting for the owner.'**
  String get errAccessRequestPending;

  /// User-facing message for the backend error code 'access_request_decided'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This request has already been approved or rejected. Refresh to see the latest.'**
  String get errAccessRequestDecided;

  /// User-facing message for the backend error code 'owner_membership_immutable'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'The store owner can\'t be changed or suspended.'**
  String get errOwnerMembershipImmutable;

  /// User-facing message for the backend error code 'display_name_required'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Enter your name to finish setting up your profile.'**
  String get errDisplayNameRequired;

  /// User-facing message for the backend error code 'role_required'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one role.'**
  String get errRoleRequired;

  /// User-facing message for the backend error code 'invalid_role'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'That role isn\'t valid. Choose a role from the list.'**
  String get errInvalidRole;

  /// User-facing message for the backend error code 'phone_number_conflict'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This phone number belongs to another account.'**
  String get errPhoneNumberConflict;

  /// User-facing message for the backend error code 'version_conflict'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This was changed by someone else. Refresh to see the latest, then try again.'**
  String get errVersionConflict;

  /// User-facing message for the backend error code 'idempotency_conflict'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This action is already being processed or was completed. Refresh to check.'**
  String get errIdempotencyConflict;

  /// User-facing message for the backend error code 'empty_bill'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Add at least one item before checkout.'**
  String get errEmptyBill;

  /// User-facing message for the backend error code 'cash_received_too_low'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'The cash received is less than the total due.'**
  String get errCashTooLow;

  /// User-facing message for the backend error code 'upi_not_configured'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Set up the store\'s UPI details before taking UPI payments.'**
  String get errUpiNotConfigured;

  /// User-facing message for the backend error code 'bill_not_draft'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This bill is already finished and can\'t be changed.'**
  String get errBillNotDraft;

  /// User-facing message for the backend error code 'customer_phone_conflict'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Another customer already has this phone number.'**
  String get errCustomerPhoneConflict;

  /// User-facing message for the backend error code 'invalid_credit_due_date'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Choose a payment date that is today or later.'**
  String get errInvalidCreditDueDate;

  /// User-facing message for the backend error code 'customer_not_found'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This customer couldn\'t be found.'**
  String get errCustomerNotFound;

  /// User-facing message for the backend error code 'invalid_fixed_quantity'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This item is sold in whole packs only. Enter a whole number.'**
  String get errInvalidFixedQuantity;

  /// User-facing message for the backend error code 'product_inactive'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This product is inactive. Restore it to sell it.'**
  String get errProductInactive;

  /// User-facing message for the backend error code 'selling_option_inactive'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This way of selling is inactive. Choose another or restore it.'**
  String get errSellingOptionInactive;

  /// User-facing message for the backend error code 'duplicate_barcode'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This barcode is already used by another product.'**
  String get errDuplicateBarcode;

  /// User-facing message for the backend error code 'base_unit_locked'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'The counting unit can\'t be changed once the product has stock history.'**
  String get errBaseUnitLocked;

  /// User-facing message for the backend error code 'product_not_deletable'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'This product has history and can\'t be deleted. Make it inactive instead.'**
  String get errProductNotDeletable;

  /// User-facing message for the backend error code 'draft_not_synchronized'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to sync this bill before taking payment.'**
  String get errDraftNotSynchronized;

  /// User-facing message for the backend error code 'draft_owned_by_another_device'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Another device is working on this bill. Take it over on this device before payment.'**
  String get errDraftOtherDevice;

  /// User-facing message for the backend error code 'draft_owned_by_another_user'. Say what happened and what to do next; do not show codes.
  ///
  /// In en, this message translates to:
  /// **'Another person is working on this bill.'**
  String get errDraftOtherUser;

  /// Fallback for errors with no specific message.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get errUnknown;

  /// Title of the language picker and the label of the Language row on the Profile page.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageTitle;

  /// Picker option that follows the phone's language setting instead of a fixed app language.
  ///
  /// In en, this message translates to:
  /// **'Phone language'**
  String get languageDeviceDefault;

  /// Shown under a language that is listed but not yet available. The language name itself is never translated.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get languageComingSoon;

  /// Tooltip and screen-reader label of the language button on sign-in screens.
  ///
  /// In en, this message translates to:
  /// **'Change language'**
  String get languageChangeTooltip;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi', 'or'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
    case 'or':
      return AppLocalizationsOr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
