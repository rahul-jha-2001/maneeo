// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String billingBillNumber(int number) {
    return 'Bill #$number';
  }

  @override
  String billingBillNewOrdinal(int ordinal) {
    return 'New bill $ordinal';
  }

  @override
  String get billingBillDraft => 'Draft';

  @override
  String billingFlashlightFailed(String error) {
    return 'Flashlight could not be toggled: $error';
  }

  @override
  String get billingMenuMoreOptions => 'More options';

  @override
  String get billingMenuRenameBill => 'Rename Bill';

  @override
  String get billingMenuCancelBill => 'Cancel Bill';

  @override
  String get billingMenuInventory => 'Inventory';

  @override
  String get billingMenuUsers => 'Users';

  @override
  String get billingMenuSwitchStore => 'Switch Store';

  @override
  String get billingMenuSignOut => 'Sign Out';

  @override
  String get billingLastAdded => 'Last added: ';

  @override
  String get billingCouldNotAddItem => 'Could not add that item';

  @override
  String billingScanningInto(String bill) {
    return 'Scanning into $bill';
  }

  @override
  String get billingNoActiveBills => 'No active bills';

  @override
  String get billingStartBill => 'Start a bill';

  @override
  String get billingProductNotFound => 'Product not found';

  @override
  String get billingCatalogSuggestion => 'Catalog suggestion';

  @override
  String get billingNoActiveSellingOptions =>
      'Product has no active selling options';

  @override
  String get billingInvalidSellingOption => 'Invalid selling option';

  @override
  String get billingProductUnavailable => 'This product is no longer available';

  @override
  String get billingProductInactiveLine =>
      'This product is not currently active. Restore it from Inventory to change this line.';

  @override
  String get billingBillNameLabel => 'Bill display name';

  @override
  String get billingBillNameHint => 'e.g. Counter 2, Table 5';

  @override
  String get billingCancel => 'Cancel';

  @override
  String get billingSave => 'Save';

  @override
  String get billingCancelBillTitle => 'Cancel Bill?';

  @override
  String billingCancelBillBody(String bill, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'Are you sure you want to cancel $bill ($_temp0)? This action cannot be undone.';
  }

  @override
  String get billingKeepBill => 'Keep Bill';

  @override
  String billingBillCancelled(String bill) {
    return '$bill cancelled';
  }

  @override
  String get billingStoreDataLoadFailed => 'Could not load store data.';

  @override
  String get billingRetry => 'Retry';

  @override
  String get billingOpenSettingsFailed =>
      'Could not open Settings. Open Settings and allow camera access.';

  @override
  String get billingCameraStartFailed =>
      'The camera could not start. Try again.';

  @override
  String get billingStatusLookingUp => 'Looking up product…';

  @override
  String get billingStatusAdding => 'Adding to bill…';

  @override
  String get billingStatusAdded => 'Item added';

  @override
  String get billingStatusRejected => 'Could not add item';

  @override
  String get billingStatusNeedsQuantity => 'Select quantity';

  @override
  String get billingStatusNotFound => 'Barcode not found';

  @override
  String get billingStatusSwitching => 'Switching bill…';

  @override
  String get billingStatusPaused => 'Scanner paused';

  @override
  String get billingStatusCameraUnavailable => 'Camera unavailable';

  @override
  String get billingStatusPointCamera => 'Point camera at barcode';

  @override
  String get billingStatusReady => 'Scanner ready';

  @override
  String get billingStatusReviewMode => 'Scanner paused · Review mode';

  @override
  String get billingStatusReviewAnnounce => 'Scanner paused. Review mode';

  @override
  String get billingSuggestProducts => 'Suggest products';

  @override
  String billingScanningPausedFor(String bill) {
    return 'Scanning paused for $bill';
  }

  @override
  String get billingResumeScanning => 'Resume scanning';

  @override
  String get billingReviewBill => 'Review bill';

  @override
  String get billingBack => 'Back';

  @override
  String get billingFlashOff => 'Turn off flash';

  @override
  String get billingFlashOn => 'Turn on flash';

  @override
  String billingItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String billingBillTitleNamed(String name, String bill) {
    return '$name ($bill)';
  }

  @override
  String billingCancelNamedTitle(String bill) {
    return 'Cancel $bill?';
  }

  @override
  String billingCancelNamedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'This bill has $_temp0. Cancelling will discard all items in this bill.';
  }

  @override
  String get billingTitle => 'Billing';

  @override
  String get billingScannerPaneSemantic => 'Billing scanner';

  @override
  String billingAllBillsCount(int count) {
    return 'All ($count)';
  }

  @override
  String get billingNewBill => 'New Bill';

  @override
  String billingOpenBillsTitle(int count) {
    return 'Open Bills ($count)';
  }

  @override
  String get billingOpenBillsSubtitle =>
      'Select a bill to switch or create a new one';

  @override
  String get billingLoadMoreBills => 'Load More Bills';

  @override
  String get billingCreateNewBill => 'Create New Bill';

  @override
  String get billingDismissSuggestions => 'Dismiss suggestions';

  @override
  String get billingDrawerBackToScanning => 'Back to scanning';

  @override
  String billingDrawerReviewSemantic(String bill, int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'Review Bill $bill, $_temp0, total $total';
  }

  @override
  String billingDrawerCollapseSemantic(String bill) {
    return 'Collapse Bill $bill and resume scanner';
  }

  @override
  String get billingSearchItem => 'Search item';

  @override
  String billingReviewAndPay(String amount) {
    return 'Review & Pay · $amount';
  }

  @override
  String get billingDraftNeedsAttention => 'Draft needs attention';

  @override
  String get billingCartEmpty => 'Cart is empty';

  @override
  String get billingCartEmptyHint =>
      'Scan barcodes or use \"Search item\" below to add products';

  @override
  String get billingShortOnStock => 'Short on stock';

  @override
  String billingStockShortage(String required, String available) {
    return 'These items need $required; only $available is available';
  }

  @override
  String billingLineMeasuredDetail(String quantity, String price) {
    return '$quantity at $price';
  }

  @override
  String billingLinePackDetail(String packs, String stock) {
    return '$packs · uses $stock from stock';
  }

  @override
  String billingPricePerPack(String price, String label) {
    return '$price per $label';
  }

  @override
  String billingPricePerQuantity(String price, String quantity) {
    return '$price per $quantity';
  }

  @override
  String get billingSearchProductsLabel => 'Search products';

  @override
  String get billingSearchNoProducts => 'No products in inventory';

  @override
  String billingSearchNoMatch(String query) {
    return 'No products matching \"$query\"';
  }

  @override
  String billingSearchStockLine(int stock, String price) {
    return 'Stock: $stock • $price';
  }

  @override
  String get billingUnknownNotInShop => 'Not in this shop yet';

  @override
  String get billingUnknownTitle => 'Unknown Barcode';

  @override
  String billingUnknownBarcodeLine(String barcode) {
    return 'Barcode: $barcode';
  }

  @override
  String get billingUnknownCatalogBadge =>
      'Catalogue Suggestion · Not store data';

  @override
  String billingUnknownBrand(String brand) {
    return 'Brand: $brand';
  }

  @override
  String billingUnknownSource(String source) {
    return 'Source: $source';
  }

  @override
  String billingUnknownConfidence(String level) {
    return 'Confidence: $level';
  }

  @override
  String get billingConfidenceHigh => 'High';

  @override
  String get billingConfidenceMedium => 'Medium';

  @override
  String get billingConfidenceLow => 'Low';

  @override
  String billingUnknownVerified(String date) {
    return 'Verified: $date';
  }

  @override
  String get billingUnknownNotLinked =>
      'This barcode is not linked to any product in your catalog.';

  @override
  String billingUnknownAddSuggested(String name) {
    return 'Add \"$name\"';
  }

  @override
  String get billingUnknownCreateProduct => 'Create New Product';

  @override
  String get billingUnknownAssignProduct => 'Assign to Existing Product';

  @override
  String get billingUnknownAskOwnerMessage =>
      'Please ask a store owner to add this product to inventory.';

  @override
  String get billingUnknownAskOwner => 'Ask Store Owner to Add Product';

  @override
  String get billingUnknownSearchItem => 'Search Item';

  @override
  String get billingUnknownScanAgain => 'Scan Again';

  @override
  String get billingSyncNeedsAttention => 'Needs attention';

  @override
  String get billingSyncSavingLocally => 'Saving locally';

  @override
  String get billingSyncOffline => 'Offline';

  @override
  String get billingSyncWaiting => 'Waiting to sync';

  @override
  String get billingSyncSynced => 'Synced';

  @override
  String get billingSyncCheckoutHint =>
      'Connect to sync this bill before payment';

  @override
  String get billingSyncReconnectHint => 'Reconnect to continue editing';

  @override
  String get billingSyncRetry => 'Retry sync';

  @override
  String get billingQtyNoActiveOption =>
      'This product has no active selling option';

  @override
  String billingQtyHeaderEditBill(int number) {
    return 'EDITING LINE · BILL #$number';
  }

  @override
  String get billingQtyHeaderEdit => 'EDITING LINE';

  @override
  String billingQtyHeaderAddBill(int number) {
    return 'ADDING TO BILL #$number';
  }

  @override
  String get billingQtyHeaderAdd => 'ADDING TO BILL';

  @override
  String billingQtyCurrentStock(String quantity) {
    return 'Current stock: $quantity';
  }

  @override
  String get billingQtySellingOption => 'Selling option';

  @override
  String billingQtyUnitPrice(String price) {
    return 'Unit price: $price';
  }

  @override
  String billingQtyOnlyAvailable(String quantity) {
    return 'Only $quantity available';
  }

  @override
  String billingQtyUses(String quantity, String projected) {
    return 'Uses $quantity from current stock · projected after checkout: $projected';
  }

  @override
  String get billingQtyCalculatedTotal => 'Calculated Line Total:';

  @override
  String billingQtyUpdateLineTotal(String total) {
    return 'Update line · $total';
  }

  @override
  String get billingQtyUpdateLine => 'Update line';

  @override
  String billingQtyAddTotalToBillNumber(String total, int number) {
    return 'Add $total to Bill #$number';
  }

  @override
  String billingQtyAddToBillNumber(int number) {
    return 'Add to Bill #$number';
  }

  @override
  String billingQtyAddTotalToBill(String total) {
    return 'Add $total to Bill';
  }

  @override
  String get billingQtyAddToBill => 'Add to Bill';

  @override
  String get billingQtyCustom => 'Custom';

  @override
  String billingQtyInputLabel(String unit) {
    return 'Quantity ($unit)';
  }

  @override
  String get billingQtyErrorPositive => 'Enter a positive quantity';

  @override
  String get billingQtyErrorTooSmall =>
      'Quantity is smaller than the base unit';

  @override
  String billingCheckoutBillTitle(String bill, String name) {
    return '$bill • $name';
  }

  @override
  String billingCheckoutSummary(int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0 • $total';
  }

  @override
  String get billingCheckoutNetworkUnavailable =>
      'Network unavailable. Please retry.';

  @override
  String get billingPayCash => 'Cash';

  @override
  String get billingPayCashHint => 'Collect cash and compute exact change';

  @override
  String get billingPayUpi => 'UPI QR';

  @override
  String get billingPayUpiHint => 'Display QR code for customer scan';

  @override
  String get billingPayUpiSetupRequired => 'UPI setup required';

  @override
  String get billingPayUpiSetUp => 'Set up';

  @override
  String get billingPayUpiAskOwner => 'Ask owner to set up';

  @override
  String get billingPayCredit => 'Credit (Udhar)';

  @override
  String get billingPayCreditHint => 'Record balance against customer account';

  @override
  String get billingCashTotalDue => 'Bill Total Due:';

  @override
  String get billingCashReceivedLabel => 'Cash Received (₹)';

  @override
  String get billingCashTooLow => 'Amount cannot be less than total bill';

  @override
  String billingCashExact(String amount) {
    return 'Exact $amount';
  }

  @override
  String get billingCashChangeToReturn => 'Change to Return:';

  @override
  String get billingCashShortfall => 'Shortfall:';

  @override
  String get billingCashChange => 'Change:';

  @override
  String billingCashExactChange(String amount) {
    return '$amount (Exact)';
  }

  @override
  String get billingProcessing => 'Processing…';

  @override
  String get billingCompleteCashPayment => 'Complete Cash Payment';

  @override
  String get billingUpiAmountDue => 'Amount Due';

  @override
  String get billingUpiQrSemantic => 'UPI QR Code for customer payment';

  @override
  String billingUpiReference(String reference) {
    return 'Reference: $reference';
  }

  @override
  String get billingUpiWaiting => 'Waiting for customer payment…';

  @override
  String get billingUpiVerify =>
      'Verify the notification in your UPI app or soundbox before confirming.';

  @override
  String get billingUpiConfirming => 'Confirming…';

  @override
  String billingUpiReceived(String amount) {
    return 'I Have Received $amount';
  }

  @override
  String get billingCreditAmount => 'Credit Amount:';

  @override
  String get billingCreditPhoneLabel => 'Customer Mobile Number';

  @override
  String get billingCreditPhoneHint => '10-digit mobile number';

  @override
  String billingCreditExistingCustomer(String name) {
    return 'Existing Customer: $name';
  }

  @override
  String get billingCreditNameLabel => 'Customer Name';

  @override
  String get billingCreditNameHint => 'Enter customer name';

  @override
  String get billingCreditDueLabel => 'Expected Payment Date (Optional)';

  @override
  String get billingCreditDueSelect => 'Select due date';

  @override
  String get billingCreditNoteLabel => 'Note (Optional)';

  @override
  String get billingCreditNoteHint => 'e.g. promised on salary day';

  @override
  String get billingSaving => 'Saving…';

  @override
  String billingSaveAsCredit(String amount) {
    return 'Save $amount as Credit';
  }

  @override
  String get billingSuccessCreditRecorded => 'Credit Recorded';

  @override
  String billingSuccessCreditDetail(String amount, String name) {
    return '$amount outstanding for $name';
  }

  @override
  String get billingSuccessPaymentReceived => 'Payment Received';

  @override
  String billingSuccessUpiDetail(String amount) {
    return '$amount received via UPI';
  }

  @override
  String billingSuccessReturn(String amount) {
    return 'Return $amount';
  }

  @override
  String billingSuccessCashDetail(String total, String cash) {
    return '$total paid with $cash cash';
  }

  @override
  String get billingSuccessExactCash => 'Exact Cash Received';

  @override
  String billingSuccessPaidInFull(String amount) {
    return '$amount paid in full';
  }

  @override
  String get billingSuccessPaymentSuccessful => 'Payment Successful';

  @override
  String billingSuccessSettled(String amount) {
    return '$amount settled';
  }

  @override
  String billingSuccessBillSummary(String bill, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$bill • $_temp0';
  }

  @override
  String get billingSuccessDoneNext => 'Done — Next Bill';

  @override
  String get billingClose => 'Close';

  @override
  String get billingUpiSetupTitle => 'Store UPI Setup';

  @override
  String get billingUpiSetupIntro =>
      'Enter your business UPI ID and name to generate dynamic payment QR codes for customers.';

  @override
  String get billingUpiIdLabel => 'UPI ID (VPA)';

  @override
  String get billingUpiIdHint => 'e.g. store@icici or mobile@upi';

  @override
  String get billingUpiPayeeLabel => 'Store / Payee Name';

  @override
  String get billingUpiPayeeHint => 'e.g. Sharma Supermarket';

  @override
  String get billingUpiSave => 'Save UPI Settings';

  @override
  String get billingUpiIdRequired => 'UPI ID is required';

  @override
  String get billingUpiPayeeRequired => 'Payee Name is required';

  @override
  String get billingUpiProfileReloaded =>
      'Payment profile was modified elsewhere. Reloaded.';

  @override
  String get billingUpiProfileConflict =>
      'Profile version conflict. Please retry.';

  @override
  String get billingStatusDraftBadge => 'Draft';

  @override
  String get billingStatusCompletedBadge => 'Completed';

  @override
  String get billingStatusCancelledBadge => 'Cancelled';

  @override
  String get billingMethodCash => 'Cash';

  @override
  String get billingMethodUpi => 'UPI';

  @override
  String get billingMethodCredit => 'Credit';

  @override
  String billingHistoryOutstanding(String amount) {
    return '$amount outstanding';
  }

  @override
  String get billingHistorySearchHint => 'Bill number, name or phone';

  @override
  String get billingHistoryFilters => 'Filters';

  @override
  String billingHistoryStatusChip(String status) {
    return 'Status: $status';
  }

  @override
  String billingHistoryMethodChip(String method) {
    return 'Method: $method';
  }

  @override
  String billingHistoryDatesChip(String range) {
    return 'Dates: $range';
  }

  @override
  String get billingHistoryClear => 'Clear';

  @override
  String get billingTryAgain => 'Try again';

  @override
  String get billingLoadOlderBills => 'Load older bills';

  @override
  String get billingHistoryEmptyFilteredTitle => 'No matching bills';

  @override
  String get billingHistoryEmptyTitle => 'No bills yet';

  @override
  String get billingHistoryEmptyFilteredBody =>
      'Try a different bill number, name, phone number or date range, or clear the filters to see every bill.';

  @override
  String get billingHistoryEmptyBody =>
      'Bills you complete at the counter will appear here, newest first.';

  @override
  String get billingHistoryClearFilters => 'Clear filters';

  @override
  String get billingHistoryBillStatus => 'Bill status';

  @override
  String get billingHistoryAll => 'All';

  @override
  String get billingHistoryPaymentMethod => 'Payment method';

  @override
  String get billingHistoryDateRange => 'Date range';

  @override
  String get billingHistoryClearDates => 'Clear dates';

  @override
  String get billingHistoryDone => 'Done';

  @override
  String get billingHistoryAnyDate => 'Any date';

  @override
  String billingHistoryRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String billingHistoryFrom(String date) {
    return 'From $date';
  }

  @override
  String billingHistoryUntil(String date) {
    return 'Until $date';
  }

  @override
  String get billingDetailsTitle => 'Bill';

  @override
  String get billingDetailsNotFound => 'This bill could not be found.';

  @override
  String get billingDetailsLoadFailed => 'Could not load this bill.';

  @override
  String get billingDetailsCustomer => 'Customer';

  @override
  String get billingDetailsName => 'Name';

  @override
  String get billingDetailsPhone => 'Phone';

  @override
  String get billingDetailsTotalDue => 'Total due';

  @override
  String get billingDetailsCreated => 'Created';

  @override
  String get billingDetailsCompleted => 'Completed';

  @override
  String get billingDetailsMethod => 'Method';

  @override
  String get billingDetailsTendered => 'Tendered';

  @override
  String get billingDetailsChange => 'Change';

  @override
  String get billingDetailsReference => 'Reference';

  @override
  String get billingDetailsDueDate => 'Due date';

  @override
  String get billingDetailsNote => 'Note';

  @override
  String get billingDetailsPayment => 'Payment';

  @override
  String get billingDetailsItems => 'Items';

  @override
  String billingDetailsItemsCount(int count) {
    return 'Items ($count)';
  }

  @override
  String get billingDetailsNoItems => 'No items on this bill.';

  @override
  String get billingSettlementPaid => 'Paid';

  @override
  String get billingSettlementOutstanding => 'Outstanding';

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

  @override
  String get customersCreditAll => 'All';

  @override
  String get customersCreditHasCredit => 'Has credit';

  @override
  String get customersCreditOverdue => 'Overdue';

  @override
  String get customersSortHighestCredit => 'Highest credit';

  @override
  String get customersSortRecentPurchase => 'Recent purchase';

  @override
  String get customersSortNewest => 'Newest customer';

  @override
  String get customersSortNameAsc => 'Name (A–Z)';

  @override
  String get customersSearchHint => 'Name or phone number';

  @override
  String get customersSortTooltip => 'Sort customers';

  @override
  String get customersClearFilter => 'Clear';

  @override
  String get customersTryAgain => 'Try again';

  @override
  String get customersLoadMore => 'Load more customers';

  @override
  String get customersEmptyFilteredTitle => 'No matching customers';

  @override
  String get customersEmptyTitle => 'No customers yet';

  @override
  String get customersEmptyFilteredBody =>
      'Try a different name or phone number, or clear the filters to see every customer.';

  @override
  String get customersEmptyBody =>
      'Customers you record at checkout will appear here, highest credit first.';

  @override
  String get customersClearFilters => 'Clear filters';

  @override
  String get customersOutstandingCredit => 'Outstanding credit';

  @override
  String get customersNoCreditDue => 'No credit due';

  @override
  String customersOpenBills(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open bills',
      one: '1 open bill',
    );
    return '$_temp0';
  }

  @override
  String get customersNoPurchasesYet => 'No purchases yet';

  @override
  String customersLastPurchase(String date) {
    return 'Last purchase $date';
  }

  @override
  String customersCardOutstandingSemantic(String amount) {
    return '$amount outstanding';
  }

  @override
  String customersCardOverdueSemantic(String amount) {
    return '$amount overdue';
  }

  @override
  String customersOverdueBadge(String amount) {
    return 'Overdue $amount';
  }

  @override
  String customersOverdueBadgeBills(String amount, int count) {
    return 'Overdue $amount · $count bills';
  }

  @override
  String get customersDetailsTitle => 'Customer';

  @override
  String get customersNotFound => 'This customer could not be found.';

  @override
  String get customersBillHistory => 'Bill history';

  @override
  String get customersLoadOlderBills => 'Load older bills';

  @override
  String get customersTotalOutstanding => 'Total outstanding credit';

  @override
  String get customersUpcoming => 'Upcoming';

  @override
  String get customersNoOverdueBills => 'No overdue bills';

  @override
  String get customersNoUpcomingBills => 'No upcoming bills';

  @override
  String customersOverdueBillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count overdue bills',
      one: '1 overdue bill',
    );
    return '$_temp0';
  }

  @override
  String customersUpcomingBillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count upcoming bills',
      one: '1 upcoming bill',
    );
    return '$_temp0';
  }

  @override
  String get customersNoBillsTitle => 'No bills yet';

  @override
  String get customersNoBillsBody =>
      'Bills you complete for this customer will appear here, newest first.';

  @override
  String get homeBillingTitle => 'Billing';

  @override
  String get homeBillingDescription => 'Scan items and create a bill';

  @override
  String get homeBillsTitle => 'Bills';

  @override
  String get homeBillsDescription => 'Past bills and payments';

  @override
  String get homeCustomersTitle => 'Customers';

  @override
  String get homeCustomersDescription => 'Credit balances and history';

  @override
  String get homeInventoryTitle => 'Inventory';

  @override
  String get homeInventoryDescription => 'Products and stock';

  @override
  String get homeStaffTitle => 'Staff';

  @override
  String get homeStaffDescription => 'Manage store access';

  @override
  String get homeOpenProfile => 'Open profile';

  @override
  String homeCardSemanticLabel(String description, String title) {
    return '$title. $description';
  }

  @override
  String get homeNoWorkspaces => 'No workspaces available';

  @override
  String get homeNoWorkspacesHint =>
      'Ask the store owner to update your access.';

  @override
  String get scannerFailurePermissionTitle => 'Camera permission is off';

  @override
  String get scannerFailurePermissionMessage =>
      'Allow camera access in Settings to scan barcodes.';

  @override
  String get scannerFailurePermissionAction => 'Open settings';

  @override
  String get scannerFailureRestartTitle => 'Camera did not restart';

  @override
  String get scannerFailureRestartMessage =>
      'Close other apps using the camera, then try again.';

  @override
  String get scannerFailureUnavailableTitle => 'Camera is unavailable';

  @override
  String get scannerFailureUnavailableMessage =>
      'Check that the camera is not in use, then try again.';

  @override
  String get scannerTryAgain => 'Try again';

  @override
  String get scannerRequestingPermission => 'Requesting camera permission…';

  @override
  String get scannerStartingCamera => 'Starting camera…';

  @override
  String get scannerPermissionDeniedTitle => 'Camera permission denied';

  @override
  String get scannerPermissionDeniedMessage =>
      'Allow camera access in system settings, then return and try again.';

  @override
  String get scannerUnavailableTitle => 'Camera unavailable';

  @override
  String get scannerUnavailableMessage =>
      'Check that another app is not using the camera, then try again.';

  @override
  String get scannerDisclosureTitle => 'Camera access';

  @override
  String get scannerDisclosureCopy =>
      'This app uses your camera to scan barcodes and product labels. Barcode scanning happens on your device. When you tap Suggest and on-device matching is unavailable, a cropped product image may be sent securely to your store service to find matches. The image is not added to your product catalog.';

  @override
  String get scannerDisclosureDeclinedTitle => 'Camera is off';

  @override
  String get scannerDisclosureDeclinedMessage =>
      'You can turn the camera on whenever you want to scan.';

  @override
  String get scannerDisclosureNotNow => 'Not now';

  @override
  String get scannerDisclosureAllow => 'Allow camera';

  @override
  String get scannerDisclosureTurnOn => 'Turn on camera';
}
