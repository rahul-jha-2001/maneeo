// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String networkActionFailedApprove(String name) {
    return 'Couldn\'t approve $name. Check your connection and refresh to see if it went through.';
  }

  @override
  String networkActionFailedReject(String name) {
    return 'Couldn\'t reject $name. Check your connection and refresh to see if it went through.';
  }

  @override
  String networkActionFailedUpdateRoles(String name) {
    return 'Couldn\'t update roles for $name. Check your connection and refresh to see if it went through.';
  }

  @override
  String networkActionFailedSuspend(String name) {
    return 'Couldn\'t suspend $name. Check your connection and refresh to see if it went through.';
  }

  @override
  String networkActionFailedReactivate(String name) {
    return 'Couldn\'t reactivate $name. Check your connection and refresh to see if it went through.';
  }

  @override
  String get inactiveProductsLoadFailed =>
      'Couldn\'t load inactive products. Check your connection and try again.';

  @override
  String get tryAgain => 'Try again';

  @override
  String get inactiveProductsEmpty =>
      'No inactive products. Products you make inactive appear here so you can restore them.';

  @override
  String get errNetworkUnavailable =>
      'Can\'t reach the server. Check your internet connection and try again.';

  @override
  String get errServerUnavailable =>
      'The server isn\'t available right now. Try again in a few minutes.';

  @override
  String get errUnexpectedServer =>
      'Something went wrong on our side. Try again in a few minutes.';

  @override
  String get errAuthRequired =>
      'Your session has ended. Sign in again to continue.';

  @override
  String get errStoreAccessDenied => 'You don\'t have access to this store.';

  @override
  String get errPermissionDenied =>
      'You don\'t have permission to do this. Ask the store owner.';

  @override
  String get errInvalidJoinCode =>
      'No store matches this join code. Check the code with the store owner.';

  @override
  String get errAlreadyStoreMember => 'You are already a member of this store.';

  @override
  String get errAccessRequestPending =>
      'Your request to join this store is already waiting for the owner.';

  @override
  String get errAccessRequestDecided =>
      'This request has already been approved or rejected. Refresh to see the latest.';

  @override
  String get errOwnerMembershipImmutable =>
      'The store owner can\'t be changed or suspended.';

  @override
  String get errDisplayNameRequired =>
      'Enter your name to finish setting up your profile.';

  @override
  String get errRoleRequired => 'Choose at least one role.';

  @override
  String get errInvalidRole =>
      'That role isn\'t valid. Choose a role from the list.';

  @override
  String get errPhoneNumberConflict =>
      'This phone number belongs to another account.';

  @override
  String get errVersionConflict =>
      'This was changed by someone else. Refresh to see the latest, then try again.';

  @override
  String get errIdempotencyConflict =>
      'This action is already being processed or was completed. Refresh to check.';

  @override
  String get errEmptyBill => 'Add at least one item before checkout.';

  @override
  String get errCashTooLow => 'The cash received is less than the total due.';

  @override
  String get errUpiNotConfigured =>
      'Set up the store\'s UPI details before taking UPI payments.';

  @override
  String get errBillNotDraft =>
      'This bill is already finished and can\'t be changed.';

  @override
  String get errCustomerPhoneConflict =>
      'Another customer already has this phone number.';

  @override
  String get errInvalidCreditDueDate =>
      'Choose a payment date that is today or later.';

  @override
  String get errCustomerNotFound => 'This customer couldn\'t be found.';

  @override
  String get errInvalidFixedQuantity =>
      'This item is sold in whole packs only. Enter a whole number.';

  @override
  String get errProductInactive =>
      'This product is inactive. Restore it to sell it.';

  @override
  String get errSellingOptionInactive =>
      'This way of selling is inactive. Choose another or restore it.';

  @override
  String get errDuplicateBarcode =>
      'This barcode is already used by another product.';

  @override
  String get errBaseUnitLocked =>
      'The counting unit can\'t be changed once the product has stock history.';

  @override
  String get errProductNotDeletable =>
      'This product has history and can\'t be deleted. Make it inactive instead.';

  @override
  String get errDraftNotSynchronized =>
      'Connect to the internet to sync this bill before taking payment.';

  @override
  String get errDraftOtherDevice =>
      'Another device is working on this bill. Take it over on this device before payment.';

  @override
  String get errDraftOtherUser => 'Another person is working on this bill.';

  @override
  String get errUnknown => 'Something went wrong. Try again.';

  @override
  String get languageTitle => 'Language';

  @override
  String get languageDeviceDefault => 'Phone language';

  @override
  String get languageComingSoon => 'Coming soon';

  @override
  String get languageChangeTooltip => 'Change language';
}
