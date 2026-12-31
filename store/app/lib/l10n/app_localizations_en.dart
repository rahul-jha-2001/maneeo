// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get waTitle => 'WhatsApp Business';

  @override
  String get waConnect => 'Connect';

  @override
  String get waReconnect => 'Reconnect';

  @override
  String get waRefresh => 'Refresh WhatsApp status';

  @override
  String get waDisconnect => 'Disconnect';

  @override
  String get waDisconnected => 'Not connected';

  @override
  String get waActive => 'Connected';

  @override
  String get waConnecting => 'Connecting';

  @override
  String get waAttention => 'Needs attention';

  @override
  String get waConfirm => 'Disconnect WhatsApp?';

  @override
  String get waHint =>
      'Also disconnect in the WhatsApp Business app under Settings > Account > Business Platform > Disconnect.';

  @override
  String get waError => 'Couldn’t update WhatsApp. Refresh and try again.';

  @override
  String get waPayment => 'Add a payment method in Meta, then retry.';

  @override
  String get waOpen => 'Open WhatsApp Business on your phone, then retry.';

  @override
  String get waDelivered => 'First reply delivered';

  @override
  String get waTest =>
      'Send a message from another phone to test the first reply.';

  @override
  String get appConnecting => 'Connecting to store...';

  @override
  String get appRetry => 'Retry';

  @override
  String get appSignOut => 'Sign Out';

  @override
  String get appBillingTitle => 'Billing';

  @override
  String get appBillsTitle => 'Bills';

  @override
  String get appCustomersTitle => 'Customers';

  @override
  String get appInventoryTitle => 'Inventory';

  @override
  String get appStaffTitle => 'Staff';

  @override
  String get appPrivacyPolicyTitle => 'Privacy policy';

  @override
  String get authWelcomeTitle => 'Your shop, organised.';

  @override
  String get authWelcomeBody =>
      'Inventory, billing and your daily shop work in one place.';

  @override
  String get authWelcomeTagline =>
      'Bill faster · Know your stock · Manage your team';

  @override
  String get authWelcomeSetUp => 'Set up my store';

  @override
  String get authWelcomeHaveAccount => 'I already have an account';

  @override
  String get authPrivacyPolicy => 'Privacy policy';

  @override
  String get authPhoneInvalid => 'Enter a valid 10-digit mobile number.';

  @override
  String get authOtpTooShort => 'Please enter the 6-digit SMS code.';

  @override
  String get authOtpSessionExpired =>
      'Session expired. Please request a new code.';

  @override
  String get authEnterCodeTitle => 'Enter the 6-digit code';

  @override
  String get authEnterPhoneTitle => 'Enter your mobile number';

  @override
  String authCodeSentBody(String phone) {
    return 'We sent an SMS code to $phone.';
  }

  @override
  String get authSmsNotice => 'We\'ll send a verification code by SMS.';

  @override
  String get authMobileNumberLabel => 'Mobile number';

  @override
  String get authSendCode => 'Send code';

  @override
  String get authVerifyContinue => 'Verify and continue';

  @override
  String get authChangeNumber => 'Change number';

  @override
  String get authResendNotice =>
      'You can request another code after the current SMS attempt finishes.';

  @override
  String get authOtpSemanticsLabel => '6-digit OTP';

  @override
  String get authOtpSemanticsHint => 'Enter the SMS verification code';

  @override
  String get authCancel => 'Cancel';

  @override
  String get authSignOutAction => 'Sign out';

  @override
  String get authSignOutCaps => 'Sign Out';

  @override
  String get authRetry => 'Retry';

  @override
  String get authRoleOwner => 'Owner';

  @override
  String get authRoleInventory => 'Inventory';

  @override
  String get authRoleCashier => 'Cashier';

  @override
  String get authRoleStaff => 'Staff';

  @override
  String get authRoleInventoryManager => 'Inventory Manager';

  @override
  String get authRoleInventoryManagerDesc =>
      'Catalog products and stock adjustments';

  @override
  String get authRoleCashierDesc => 'Billing, sales, and checkout';

  @override
  String get authBadgeOwner => 'OWNER';

  @override
  String get authBadgeInventoryCashier => 'INVENTORY + CASHIER';

  @override
  String get authBadgeInventory => 'INVENTORY';

  @override
  String get authBadgeCashier => 'CASHIER';

  @override
  String get authBadgeStaff => 'STAFF';

  @override
  String get authStoreTypeKirana => 'Kirana / Grocery';

  @override
  String get authStoreTypePharmacy => 'Pharmacy';

  @override
  String get authStoreTypeStationery => 'Stationery';

  @override
  String get authStoreTypeHardware => 'Hardware';

  @override
  String get authStoreTypeClothing => 'Clothing';

  @override
  String get authStoreTypeElectronics => 'Electronics / Mobile';

  @override
  String get authStoreTypeFood => 'Food & Beverage';

  @override
  String get authStoreTypeOther => 'Other retail';

  @override
  String get authStoreTypeSheetTitle => 'What kind of store is this?';

  @override
  String get authStoreTypeSheetBody =>
      'This helps us improve future defaults. It will not limit what you can sell.';

  @override
  String get authSelectStoreTitle => 'Select Store';

  @override
  String get authSwitchStoreFailed => 'Couldn\'t switch store. Try again.';

  @override
  String authRoleLine(String role) {
    return 'Role: $role';
  }

  @override
  String get authJoinTitle => 'Enter your store code';

  @override
  String get authJoinBody =>
      'Ask the store owner for their six-character code.';

  @override
  String get authJoinCodeLabel => 'Store code';

  @override
  String get authJoinCodeHelper => 'The owner must approve your request.';

  @override
  String get authJoinRequesting => 'Requesting…';

  @override
  String get authJoinRequestAccess => 'Request access';

  @override
  String get authCreateTitle => 'Tell us about your store';

  @override
  String get authCreateSubtitle => 'You can change operational details later.';

  @override
  String get authStoreNameLabel => 'Store name';

  @override
  String get authStoreNameHelper =>
      'This name appears in the app and on bills.';

  @override
  String get authChooseStoreType => 'Choose store type';

  @override
  String get authCreating => 'Creating…';

  @override
  String get authCreateStoreButton => 'Create store';

  @override
  String get authPathTitle => 'How will you use the app?';

  @override
  String get authPathBody => 'Choose the path that matches your work today.';

  @override
  String get authPathCreateTitle => 'Create my store';

  @override
  String get authPathCreateBody => 'I own or manage this shop.';

  @override
  String get authPathJoinTitle => 'Join a store';

  @override
  String get authPathJoinBody => 'I work at an existing shop.';

  @override
  String get authBackTooltip => 'Back';

  @override
  String get authCreateStoreDialogTitle => 'Create Store';

  @override
  String get authStoreNameDialogLabel => 'Store Name';

  @override
  String get authStoreNameDialogHint => 'e.g. My General Store';

  @override
  String get authCreate => 'Create';

  @override
  String get authPendingTitle => 'Pending Approval';

  @override
  String get authPendingHeading => 'Access Pending Approval';

  @override
  String get authPendingBody =>
      'Your request to join has been sent to the store owner. Once approved, you will be able to access the store.';

  @override
  String authPendingStatusLine(String status, String date) {
    return 'Status: $status • Requested: $date';
  }

  @override
  String get authStatusPending => 'PENDING';

  @override
  String get authStatusApproved => 'APPROVED';

  @override
  String get authStatusRejected => 'REJECTED';

  @override
  String get authStatusCancelled => 'CANCELLED';

  @override
  String get authRefreshStatus => 'Refresh Status';

  @override
  String get authCreateOwnStore => 'Or Create Your Own Store';

  @override
  String get authProfileTitle => 'What should we call you?';

  @override
  String get authProfileBody =>
      'This name will be visible to your store owner and team.';

  @override
  String get authNameRequired => 'Enter your name to continue.';

  @override
  String get authNameTooLong => 'Use 100 characters or fewer.';

  @override
  String get authMoreOptionsTooltip => 'More options';

  @override
  String get authNameLabel => 'Your name';

  @override
  String get authNameHint => 'Ramesh Kumar';

  @override
  String get authContinue => 'Continue';

  @override
  String authApproveTitle(String name) {
    return 'Approve $name';
  }

  @override
  String get authSelectRolesToAssign => 'Select staff roles to assign:';

  @override
  String get authRoleRequired => 'At least one role must be selected';

  @override
  String get authApprove => 'Approve';

  @override
  String authApproved(String name) {
    return 'Approved $name';
  }

  @override
  String get authRejectTitle => 'Reject Access Request?';

  @override
  String authRejectBody(String name, String phone) {
    return 'Are you sure you want to reject $name ($phone)?';
  }

  @override
  String get authReject => 'Reject';

  @override
  String authRejected(String name) {
    return 'Rejected request from $name';
  }

  @override
  String authEditRolesTitle(String name) {
    return 'Edit Roles for $name';
  }

  @override
  String get authSelectAssignedRoles => 'Select assigned roles:';

  @override
  String get authActiveStaffRoleRequired =>
      'Active staff must have at least one role';

  @override
  String get authSaveRoles => 'Save Roles';

  @override
  String authRolesUpdated(String name) {
    return 'Updated roles for $name';
  }

  @override
  String get authSuspendTitle => 'Suspend Staff Member?';

  @override
  String authSuspendBody(String name) {
    return 'Are you sure you want to suspend $name? They will immediately lose access to the store until reactivated.';
  }

  @override
  String get authSuspend => 'Suspend';

  @override
  String authSuspended(String name) {
    return 'Suspended $name';
  }

  @override
  String authReactivated(String name) {
    return 'Reactivated $name';
  }

  @override
  String get authJoinCodeCardTitle => 'Store Join Code';

  @override
  String get authJoinCodeCardBody =>
      'Share this 6-character code with your staff to let them request access to this store.';

  @override
  String get authJoinCodeCopied => 'Join code copied to clipboard!';

  @override
  String get authCopy => 'Copy';

  @override
  String get authPendingRequests => 'Pending Requests';

  @override
  String get authNoPendingRequests => 'No pending access requests.';

  @override
  String authRequestedLine(String phone, String date) {
    return '$phone • Requested: $date';
  }

  @override
  String get authActiveStaff => 'Active Staff';

  @override
  String get authNoActiveStaff => 'No active staff members yet.';

  @override
  String get authEditRolesTooltip => 'Edit Roles';

  @override
  String get authSuspendTooltip => 'Suspend Staff';

  @override
  String get authSuspendedStaff => 'Suspended Staff';

  @override
  String authPriorRolesLine(String phone, String roles) {
    return '$phone • Prior roles: $roles';
  }

  @override
  String get authReactivate => 'Reactivate';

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
  String get ordersReservedWarning => 'Some of this stock is held for orders';

  @override
  String billingStockShortage(String required, String available) {
    return 'These items need $required; the stock count says $available';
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
  String get billingPayUpiNotAdded => 'UPI has not been added';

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
  String get billingUpiSaveFailed =>
      'Could not save UPI settings. Check your connection and try again.';

  @override
  String get billingSearchLoadFailed => 'Could not load products. Try again.';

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
  String get inventoryScanBarcodeTitle => 'Scan barcode';

  @override
  String get inventoryScanPackBarcodeTitle => 'Scan pack barcode';

  @override
  String get inventoryScanProduct => 'Scan product';

  @override
  String get inventoryScanPurpose => 'scan a product barcode';

  @override
  String get inventoryPostSaveTitle => 'Product saved';

  @override
  String inventoryPostSaveBody(String name) {
    return '$name has zero stock until you record what arrived.';
  }

  @override
  String get inventoryAddStockNow => 'Add stock now';

  @override
  String get inventoryDone => 'Done';

  @override
  String inventoryRestoredActive(String name) {
    return '\"$name\" is active again';
  }

  @override
  String inventoryRestoreVersionConflict(String name) {
    return '\"$name\" changed since you scanned it. Review the latest version and try again.';
  }

  @override
  String inventoryRestoreFailed(String error) {
    return 'Could not restore the product: $error';
  }

  @override
  String get inventoryOfflineMutation =>
      'Internet is required to change inventory';

  @override
  String inventoryLastChecked(String time) {
    return 'Last checked $time';
  }

  @override
  String get inventoryDiscardTitle => 'Discard changes?';

  @override
  String get inventoryDiscardBody =>
      'Your edits to this product have not been saved.';

  @override
  String get inventoryKeepEditing => 'Keep editing';

  @override
  String get inventoryDiscard => 'Discard';

  @override
  String get inventoryStopCarryingTitle => 'Stop carrying product?';

  @override
  String inventoryStopCarryingBody(String name) {
    return '\"$name\" will be hidden from Inventory and Billing. Its stock, history and barcode are kept, and you can restore it later.';
  }

  @override
  String get inventoryCancel => 'Cancel';

  @override
  String get inventoryMakeInactive => 'Make inactive';

  @override
  String get inventoryRestoreTitle => 'Restore product';

  @override
  String get inventoryRestoreBody => 'This product is inactive. Restore it?';

  @override
  String get inventoryChangedSinceOpened =>
      'This product changed since you opened it. Close it, review the latest version and try again.';

  @override
  String get inventoryChangeBarcodeTitle => 'Change barcode';

  @override
  String inventoryBarcodeCurrent(String code) {
    return 'Current: $code';
  }

  @override
  String get inventoryNewBarcodeLabel => 'New barcode';

  @override
  String get inventoryScanBarcodeTooltip => 'Scan barcode';

  @override
  String inventoryChangeBarcodeWarning(String name) {
    return 'The current code will stop identifying \"$name\" and can be given to another product. Past bills are not changed. This is saved immediately.';
  }

  @override
  String get inventoryRemoveBarcode => 'Remove barcode';

  @override
  String get inventoryDeletePermanently => 'Delete permanently';

  @override
  String get inventoryDeleteConfirmTitle => 'Delete permanently?';

  @override
  String inventoryDeleteConfirmBody(String name) {
    return 'Only products that have never been stocked or billed can be permanently deleted.\n\nAre you sure you want to permanently delete \"$name\"? This action cannot be undone.';
  }

  @override
  String get inventoryCannotDeleteTitle => 'Cannot delete product';

  @override
  String inventoryCannotDeleteBody(String name) {
    return '\"$name\" cannot be permanently deleted.';
  }

  @override
  String get inventoryCannotDeleteDefaultReason =>
      'It has stock or recorded history.';

  @override
  String get inventoryCannotDeleteAdvice =>
      'Make it inactive instead to hide it from Inventory and Billing while keeping its history.';

  @override
  String get inventoryBlockerStock => 'This product still has stock.';

  @override
  String get inventoryBlockerLedger =>
      'Stock movements have already been recorded.';

  @override
  String get inventoryBlockerBill => 'This product appears on a bill.';

  @override
  String get inventoryBlockerOther => 'This product has recorded history.';

  @override
  String get inventoryLoadMoreFailed =>
      'Could not load more products. Try again.';

  @override
  String get inventoryAddProduct => 'Add product';

  @override
  String get inventorySearchHint => 'Search inventory';

  @override
  String get inventoryInactiveProductsTooltip => 'Inactive products';

  @override
  String get inventoryLoadMore => 'Load more products';

  @override
  String get inventoryLoadFailed =>
      'Could not load inventory. Check your connection and try again.';

  @override
  String get inventoryRetry => 'Retry';

  @override
  String get inventoryPackUnavailable => 'This pack is no longer available';

  @override
  String get inventoryPackNotSold => 'This pack is not currently sold';

  @override
  String inventoryNoMatch(String query) {
    return 'No products match \"$query\"';
  }

  @override
  String get inventoryCheckSpelling =>
      'Check the spelling or try a different name.';

  @override
  String get inventoryNoProducts => 'No products yet';

  @override
  String get inventoryAddFirst => 'Add your first product';

  @override
  String get inventoryEmptyReadOnly =>
      'Products added to this store will appear here.';

  @override
  String get inventoryLowStock => 'Low stock';

  @override
  String get inventoryStockHistoryTooltip => 'Stock history';

  @override
  String get inventoryAddCorrectStockTooltip => 'Add or correct stock';

  @override
  String inventoryDeactivateFailed(String error) {
    return 'Could not make the product inactive: $error';
  }

  @override
  String inventoryPhotoSelectFailed(String error) {
    return 'Could not select photo: $error';
  }

  @override
  String get inventoryProductSavedPhotosFailed =>
      'Product saved. Some photos did not upload — tap retry or leave to discard them.';

  @override
  String get inventoryProductSavedSnack => 'Product saved';

  @override
  String get inventoryFormVersionConflict =>
      'Someone else changed this product. Review the latest saved version below, then save again.';

  @override
  String inventorySaveFailed(String error) {
    return 'Could not save product: $error';
  }

  @override
  String inventoryNowInactive(String name) {
    return '\"$name\" is now inactive';
  }

  @override
  String inventoryDeletedPermanently(String name) {
    return '\"$name\" deleted permanently';
  }

  @override
  String inventoryDeleteFailed(String error) {
    return 'Could not delete product: $error';
  }

  @override
  String get inventoryBarcodeRemoved => 'Barcode removed';

  @override
  String get inventoryBarcodeChanged => 'Barcode changed';

  @override
  String inventoryBarcodeChangeFailed(String error) {
    return 'Could not change the barcode: $error';
  }

  @override
  String inventoryStoppedSelling(String name) {
    return 'Stopped selling $name';
  }

  @override
  String get inventoryThisOption => 'this option';

  @override
  String get inventoryLatestSaved => 'Latest saved version';

  @override
  String inventoryLatestLine(String name, String price) {
    return '$name · $price';
  }

  @override
  String get inventoryKeepMyEdits => 'Keep my edits';

  @override
  String get inventoryLoadLatest => 'Load latest';

  @override
  String get inventoryBackToDetailsTooltip => 'Back to product details';

  @override
  String get inventoryEditProduct => 'Edit product';

  @override
  String get inventoryStopCarryingTooltip => 'Stop carrying product';

  @override
  String get inventoryStepDetails => 'Step 1 of 2 · Product details';

  @override
  String get inventoryStepSelling => 'Step 2 of 2 · Selling options';

  @override
  String get inventoryChange => 'Change';

  @override
  String get inventoryOk => 'OK';

  @override
  String get inventoryAmountInvalid => 'Enter an amount like 40 or 40.50';

  @override
  String get inventoryPriceRequired => 'Selling price is required';

  @override
  String get inventoryQuantityRequired => 'Quantity is required';

  @override
  String get inventoryQuantityInvalid => 'Enter a valid positive quantity';

  @override
  String get inventoryPackNameRequired => 'Pack name is required';

  @override
  String get inventoryBarcodeInUse => 'Barcode is already in use';

  @override
  String get inventoryUnitItem => 'item';

  @override
  String get inventoryUnitItems => 'items';

  @override
  String get inventoryUnitLitre => 'litre';

  @override
  String inventoryItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String inventoryCurrentStock(String stock) {
    return 'Current stock: $stock';
  }

  @override
  String inventoryCostPerItem(String price) {
    return '$price/item';
  }

  @override
  String inventoryCostPerLitre(String price) {
    return '$price/litre';
  }

  @override
  String get inventoryRecountTitle => 'Change how stock is counted?';

  @override
  String get inventoryRecountBody =>
      'The pack sizes and other ways to sell you added for this product will be removed.';

  @override
  String get inventoryNameRequired => 'Name is required';

  @override
  String get inventoryWhyLockedTitle => 'Why is this locked?';

  @override
  String get inventoryWhyLockedBody =>
      'Previous stock and sales are recorded in this unit. Changing it would make those quantities incorrect. Create a new product if the original unit was wrong.';

  @override
  String get inventoryProductNameLabel => 'Product name';

  @override
  String get inventoryBarcodeOptionalLabel => 'Barcode (optional)';

  @override
  String get inventoryCategoryLabel => 'Category (optional)';

  @override
  String get inventoryAddPhoto => 'Add product photo';

  @override
  String get inventoryChangePhoto => 'Change product photo';

  @override
  String get inventoryHowCounted => 'How is stock counted?';

  @override
  String get inventoryWhy => 'Why?';

  @override
  String get inventoryLockedBecauseSaved =>
      'Locked because this product is already saved.';

  @override
  String get inventoryByItem => 'By item';

  @override
  String get inventoryByWeight => 'By weight';

  @override
  String get inventoryByVolume => 'By volume';

  @override
  String get inventoryHintPiece => 'Items count individually';

  @override
  String get inventoryHintGram => 'Weight stores grams';

  @override
  String get inventoryHintMillilitre => 'Volume stores millilitres';

  @override
  String get inventoryNextSelling => 'Next: Selling options';

  @override
  String get inventoryHowSell => 'How do you sell it?';

  @override
  String get inventoryModeLoose => 'Loose quantity';

  @override
  String get inventoryModeLooseDesc => 'Any custom amount';

  @override
  String get inventoryModeLooseVolumeOff =>
      'Loose volume sales are not enabled yet';

  @override
  String get inventoryModeFixed => 'Fixed pack only';

  @override
  String get inventoryModeFixedDesc => 'Sealed pack only';

  @override
  String inventoryModeSemantics(String title, String description) {
    return '$title. $description';
  }

  @override
  String get inventoryPriceLabelItem => 'Selling price per item';

  @override
  String get inventoryPriceBasisHeading => 'Price basis';

  @override
  String get inventoryCustom => 'Custom';

  @override
  String get inventoryCustomBasisLabel => 'Custom price basis quantity';

  @override
  String inventoryPriceLabelBasis(String basis) {
    return 'Selling price for $basis';
  }

  @override
  String get inventoryPackNameLabel => 'Pack name';

  @override
  String get inventoryPackNameHint => 'e.g. 500 g pouch, 1 kg bag';

  @override
  String get inventoryPackContains => 'Pack contains';

  @override
  String get inventoryPriceLabelPack => 'Selling price per pack';

  @override
  String get inventoryPackBarcodeLabel => 'Pack barcode (optional)';

  @override
  String get inventoryCostLabel => 'Estimated purchase cost (optional)';

  @override
  String get inventoryCostHelperItem => 'Cost for 1 item';

  @override
  String inventoryCostHelperBasis(String basis) {
    return 'Cost for $basis';
  }

  @override
  String inventoryCostHelperPackNamed(String name) {
    return 'Cost for this $name';
  }

  @override
  String get inventoryCostHelperPack => 'Cost for this pack';

  @override
  String get inventoryCostCleared =>
      'Cost estimate cleared because its quantity basis changed.';

  @override
  String get inventoryLowStockLabel => 'Low-stock alert threshold (optional)';

  @override
  String get inventorySavingProduct => 'Saving product';

  @override
  String get inventorySaveProduct => 'Save product';

  @override
  String inventorySummaryItem(String price) {
    return 'Customers buy 1 item · $price per item · stock stored in items';
  }

  @override
  String inventoryPerQuantity(String quantity) {
    return 'per $quantity';
  }

  @override
  String inventoryContainsItems(num count, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Contains $amount items',
      one: 'Contains $amount item',
    );
    return '$_temp0';
  }

  @override
  String inventoryContainsUnit(String amount, String unit) {
    return 'Contains $amount $unit';
  }

  @override
  String get inventoryWaysToSell => 'Ways to sell';

  @override
  String inventoryWaysOn(int on) {
    return '$on on';
  }

  @override
  String inventoryWaysOnOff(int on, int off) {
    return '$on on · $off off';
  }

  @override
  String get inventoryMustStayOn => 'At least one way to sell must stay on';

  @override
  String get inventoryAddPackOption => 'Add pack size or another option';

  @override
  String get inventoryAddAnotherOption =>
      'Add another pack size or selling option';

  @override
  String inventoryEditNamedTooltip(String name) {
    return 'Edit $name';
  }

  @override
  String inventoryRemoveNamedTooltip(String name) {
    return 'Remove $name';
  }

  @override
  String inventorySellNamed(String name) {
    return 'Sell $name';
  }

  @override
  String inventoryPackDetail(String price, String contains) {
    return '$price · $contains';
  }

  @override
  String inventoryPackDetailNotSold(String price, String contains) {
    return '$price · $contains · Not sold';
  }

  @override
  String inventoryDefaultDetailLoose(String price, String basis) {
    return '$price per $basis';
  }

  @override
  String inventoryDefaultDetailEach(String price) {
    return '$price each';
  }

  @override
  String get inventoryPackSheetAddTitle => 'Add pack size or selling option';

  @override
  String get inventoryPackSheetEditTitle => 'Edit pack size';

  @override
  String get inventoryOptionNameLabel => 'Option name';

  @override
  String get inventoryOptionNameHint => 'e.g. 5 kg bag, Packet of 10';

  @override
  String get inventoryPackExists => 'A pack with this name already exists';

  @override
  String get inventoryContainsAmountLabel => 'Contains amount';

  @override
  String get inventorySellingPriceLabel => 'Selling price';

  @override
  String get inventoryPackMinItems => 'A pack must contain at least 2 items';

  @override
  String inventoryConsequenceItems(num count, String name, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '1 $name removes $amount items from stock',
      one: '1 $name removes $amount item from stock',
    );
    return '$_temp0';
  }

  @override
  String inventoryConsequenceUnit(String name, String amount, String unit) {
    return '1 $name removes $amount $unit from stock';
  }

  @override
  String get inventoryAddOption => 'Add option';

  @override
  String get inventorySaveOption => 'Save option';

  @override
  String get inventoryTakePhoto => 'Take photo';

  @override
  String get inventoryChooseGallery => 'Choose from gallery';

  @override
  String get inventoryCameraUnavailable =>
      'Camera not available. Choose from gallery instead.';

  @override
  String get inventoryPhotosUnavailable =>
      'Could not open your photos. Try again.';

  @override
  String get inventoryPhotoAdvice =>
      'A sharp, well-lit photo of the pack front makes this product easier to recognise.';

  @override
  String get inventoryUseAnyway => 'Use anyway';

  @override
  String get inventoryRetake => 'Retake';

  @override
  String get inventoryChooseAnother => 'Choose another';

  @override
  String get inventoryMainPhotoFailed =>
      'Could not change the main photo. Try again.';

  @override
  String get inventoryDeletePhotoTitle => 'Delete this photo?';

  @override
  String get inventoryDeletePhotoBody =>
      'It is removed from this product right away.';

  @override
  String get inventoryDelete => 'Delete';

  @override
  String get inventoryPhotos => 'Photos';

  @override
  String get inventoryPhotosHint =>
      'Pack front, filling the frame, plain background if you can.';

  @override
  String get inventoryNoPhotos => 'No photos yet.';

  @override
  String get inventoryAddPhotoSemantics => 'Add photo';

  @override
  String get inventoryAddShort => 'Add';

  @override
  String get inventoryProductPhotoSemantics => 'Product photo';

  @override
  String get inventoryRetryUploadTooltip => 'Retry upload';

  @override
  String get inventoryMakeMainTooltip => 'Make main photo';

  @override
  String get inventoryDeletePhotoTooltip => 'Delete photo';

  @override
  String get inventoryNotUploaded => 'Not uploaded, retry';

  @override
  String get inventoryCostDecimals =>
      'Cost cannot have more than 2 decimal places';

  @override
  String get inventoryCostInvalid => 'Enter a valid non-negative amount';

  @override
  String get inventoryAmountTooLarge => 'Amount is too large';

  @override
  String get inventoryEnterQuantity => 'Please enter a quantity';

  @override
  String inventoryStockReceived(String quantity, String total) {
    return 'Stock received: $quantity (Total: $total)';
  }

  @override
  String inventoryStockReceivedUpdated(String total) {
    return 'Stock received: updated (Total: $total)';
  }

  @override
  String inventoryReceiveFailed(String error) {
    return 'Could not receive stock: $error';
  }

  @override
  String inventoryReceiveQuantity(String quantity) {
    return 'Receive $quantity';
  }

  @override
  String get inventoryReceiveStock => 'Receive stock';

  @override
  String get inventoryReceivedAs => 'Received as';

  @override
  String get inventoryCustomAmount => 'Custom amount';

  @override
  String get inventoryNumberOfPacks => 'Number of packs';

  @override
  String get inventoryQuantityLabel => 'Quantity';

  @override
  String get inventoryUnitLabel => 'Unit';

  @override
  String get inventoryTotalCostLabel => 'Total purchase cost (₹)';

  @override
  String get inventoryTotalCostRequired => 'Total purchase cost is required';

  @override
  String inventoryReceiptSellingPriceLabel(String option) {
    return 'Selling price for $option';
  }

  @override
  String inventoryReceiptSellingPriceHistory(String price, String basis) {
    return 'Selling price: $price for $basis';
  }

  @override
  String get inventoryReceiptSummary => 'Receipt summary';

  @override
  String inventoryAddsToStock(String quantity) {
    return 'Adds $quantity to stock';
  }

  @override
  String inventoryTotalCost(String cost) {
    return 'Total cost: $cost';
  }

  @override
  String inventoryUnitCost(String cost) {
    return 'Unit cost: $cost';
  }

  @override
  String get inventoryCorrectInstead => 'Correct stock instead';

  @override
  String get inventoryCorrectStock => 'Correct stock';

  @override
  String get inventoryCloseTooltip => 'Close';

  @override
  String get inventoryIncrease => 'Increase';

  @override
  String get inventoryDecrease => 'Decrease';

  @override
  String get inventoryCorrectionAmountLabel => 'Correction amount';

  @override
  String get inventoryCorrectionReasonLabel => 'Reason for correction *';

  @override
  String get inventoryCorrectionReasonHint =>
      'e.g. Audit variance, Spillage, Damaged pack';

  @override
  String inventoryCorrectionSummaryIncrease(String amount, String unit) {
    return 'Increase stock by $amount $unit';
  }

  @override
  String inventoryCorrectionSummaryDecrease(String amount, String unit) {
    return 'Decrease stock by $amount $unit';
  }

  @override
  String get inventoryReasonRequired => 'Reason is required';

  @override
  String get inventoryEnterValidQuantity => 'Enter a valid quantity';

  @override
  String inventoryCorrectFailed(String error) {
    return 'Could not correct stock: $error';
  }

  @override
  String get inventorySaveCorrection => 'Save correction';

  @override
  String get inventoryRefreshLedgerTooltip => 'Refresh ledger';

  @override
  String get inventoryNoMovements => 'No stock movements recorded yet';

  @override
  String get inventoryTxOpening => 'opening';

  @override
  String get inventoryTxAddition => 'addition';

  @override
  String get inventoryTxCorrection => 'correction';

  @override
  String get inventoryTxSale => 'sale';

  @override
  String get inventoryInactiveTitle => 'Inactive products';

  @override
  String get inventoryRestore => 'Restore';

  @override
  String get inventoryLedgerLoadFailed =>
      'Could not load stock history. Try again.';

  @override
  String inventorySuggestionVerified(
    String source,
    String confidence,
    String date,
  ) {
    return 'Suggested from $source · $confidence confidence. Verified $date. Check every field before saving.';
  }

  @override
  String inventorySuggestionUnverified(String source, String confidence) {
    return 'Suggested from $source · $confidence confidence. Verification date unavailable. Check every field before saving.';
  }

  @override
  String get inventoryConfidenceHigh => 'high';

  @override
  String get inventoryConfidenceMedium => 'medium';

  @override
  String get inventoryConfidenceLow => 'low';

  @override
  String inventoryCountedBy(String method, String unit) {
    return 'Counted by $method · stored in $unit';
  }

  @override
  String get inventoryMethodItem => 'item';

  @override
  String get inventoryMethodWeight => 'weight';

  @override
  String get inventoryMethodVolume => 'volume';

  @override
  String get inventoryStoredPieces => 'pieces';

  @override
  String get inventoryStoredGrams => 'grams';

  @override
  String get inventoryStoredMillilitres => 'millilitres';

  @override
  String inventoryStockByHeader(String name, String method) {
    return '$name · stock by $method';
  }

  @override
  String inventorySummaryLoose(
    String unit,
    String price,
    String basis,
    String stockUnit,
  ) {
    return 'Customers enter quantity in $unit · $price per $basis · stock stored in $stockUnit';
  }

  @override
  String inventorySummaryPack(String pack, String price, String stockUnit) {
    return 'Customers buy $pack · $price per $pack · stock stored in $stockUnit';
  }

  @override
  String inventoryPhotoLooks(String problems) {
    return 'Photo looks $problems';
  }

  @override
  String get inventoryIssueBlurry => 'blurry';

  @override
  String get inventoryIssueDark => 'dark';

  @override
  String get inventoryIssueBright => 'too bright';

  @override
  String inventoryIssueJoin(String first, String second) {
    return '$first and $second';
  }

  @override
  String inventoryLedgerCurrentStock(String quantity, String unit) {
    return 'Current stock: $quantity $unit';
  }

  @override
  String inventoryInactiveStockKept(String quantity, String unit) {
    return 'Inactive · $quantity $unit kept in stock';
  }

  @override
  String get inventoryBaseUnitPiece => 'piece';

  @override
  String get inventoryBaseUnitGram => 'gram';

  @override
  String get inventoryBaseUnitMillilitre => 'millilitre';

  @override
  String get legalLoadFailedTitle => 'This document could not be opened.';

  @override
  String get legalLoadFailedBody =>
      'Please update the app, or contact support if this continues.';

  @override
  String get legalPrivacyPolicyTitle => 'Privacy policy';

  @override
  String get legalDeleteConfirmTitle => 'Delete this account?';

  @override
  String legalDeleteConfirmBody(String phoneNumber) {
    return 'Your account for $phoneNumber will be closed, your personal data will be deleted and you will be signed out. Bills and stock records for the shop are kept, as explained above. This cannot be undone.';
  }

  @override
  String get legalKeepAccount => 'Keep my account';

  @override
  String get legalDeleteAccountButton => 'Delete account';

  @override
  String get legalDeleteSucceeded =>
      'Your account and personal data were deleted.';

  @override
  String legalDeleteBlockedShops(String message, String shops) {
    return '$message Shops: $shops.';
  }

  @override
  String get legalWhatIsDeletedTitle => 'What is deleted';

  @override
  String get legalWhatIsDeletedBody =>
      'Your account and the personal data attached to it: your name, your phone number, your sign-in credentials, your membership in each shop and any join requests you have pending.';

  @override
  String get legalWhatIsKeptTitle => 'What is kept';

  @override
  String get legalWhatIsKeptBody =>
      'Bills, payments and stock records stay with the shop, because other staff rely on them and tax and accounting rules require them to be kept. These records are no longer linked to you as a person.';

  @override
  String get legalAccountBeingDeletedTitle => 'The account being deleted';

  @override
  String get legalBeforeContinueTitle => 'Before you continue';

  @override
  String get legalBeforeContinueBody =>
      'If you are the only owner of a shop that has other staff, transfer ownership or remove those staff first. Otherwise those staff would be left with a shop nobody can administer, so deletion is refused until you do.';

  @override
  String legalPrivacyContact(String email) {
    return 'Privacy contact: $email';
  }

  @override
  String get legalReadPrivacyPolicy => 'Read the privacy policy';

  @override
  String get legalDeleteMyAccount => 'Delete my account';

  @override
  String get legalSoleOwnerBlocked =>
      'You are the only owner of a shop that still has other staff.';

  @override
  String get profileYourAccount => 'Your account';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileCurrentShop => 'Current shop';

  @override
  String get profileSwitchStore => 'Switch store';

  @override
  String get profilePrivacyPolicy => 'Privacy policy';

  @override
  String get profileSignOut => 'Sign out';

  @override
  String get profileDeleteAccount => 'Delete account';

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

  @override
  String get storesUpiIdRequired => 'UPI ID is required';

  @override
  String get storesPayeeNameRequired => 'Payee Name is required';

  @override
  String get storesUpiSaved => 'UPI settings saved';

  @override
  String get storesProfileReloaded =>
      'Payment profile was modified elsewhere. Reloaded.';

  @override
  String get storesProfileConflict => 'Profile version conflict. Please retry.';

  @override
  String get storesQrReadFailed => 'Could not read UPI details from QR';

  @override
  String get storesInfoTitle => 'Store info';

  @override
  String get storesStoreIdLabel => 'Store ID';

  @override
  String get storesPaymentTitle => 'Payment (UPI)';

  @override
  String get storesPaymentIntro =>
      'Set your business UPI ID and payee name so customers can pay via dynamic QR codes. You can also scan your existing payment QR box to auto-fill these details.';

  @override
  String get storesUpiIdLabel => 'UPI ID (VPA)';

  @override
  String get storesUpiIdHint => 'e.g. store@icici or mobile@upi';

  @override
  String get storesPayeeNameLabel => 'Store / Payee Name';

  @override
  String get storesPayeeNameHint => 'e.g. Sharma Supermarket';

  @override
  String get storesScanQr => 'Scan QR';

  @override
  String get storesSaveUpi => 'Save UPI';

  @override
  String get storesScanQrTitle => 'Scan payment QR';

  @override
  String get storesCloseTooltip => 'Close';

  @override
  String get storesScanQrPurpose => 'scan a payment QR code';

  @override
  String get storesStockPolicyTitle => 'When recorded stock runs out';

  @override
  String get storesStockPolicyAllow => 'Sell without asking';

  @override
  String get storesStockPolicyWarn => 'Warn the cashier';

  @override
  String get storesStockPolicyBlock => 'Don\'t allow the sale';

  @override
  String get storesStockPolicySaved => 'Stock settings saved';

  @override
  String get ordersTitle => 'Orders';

  @override
  String get ordersHomeTitle => 'Orders';

  @override
  String get ordersHomeDescription => 'Pack and hand over';

  @override
  String get ordersTabWaiting => 'Waiting';

  @override
  String get ordersTabDone => 'Done';

  @override
  String get ordersEmptyWaiting => 'No orders right now';

  @override
  String get ordersEmptyDone => 'No past orders';

  @override
  String get ordersLoadFailed => 'Could not load orders';

  @override
  String ordersNumber(int number) {
    return '#$number';
  }

  @override
  String get ordersStatusPlaced => 'Placed';

  @override
  String get ordersStatusAccepted => 'Accepted';

  @override
  String get ordersStatusDeclined => 'Declined';

  @override
  String get ordersStatusCancelled => 'Cancelled';

  @override
  String get ordersStatusPacked => 'Packed';

  @override
  String get ordersStatusOutForDelivery => 'Out for delivery';

  @override
  String get ordersStatusReadyForPickup => 'Ready for pickup';

  @override
  String get ordersStatusCompleted => 'Completed';

  @override
  String get ordersStatusReturned => 'Returned';

  @override
  String get ordersFulfilmentPickup => 'Pickup';

  @override
  String get ordersFulfilmentDelivery => 'Delivery';

  @override
  String get ordersAgeNow => 'Just now';

  @override
  String ordersAgeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min ago',
    );
    return '$_temp0';
  }

  @override
  String ordersAgeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hrs ago',
      one: '1 hr ago',
    );
    return '$_temp0';
  }

  @override
  String ordersAgeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get ordersChangedReload => 'This order changed. Check it again.';

  @override
  String get ordersAcceptShortConfirm =>
      'Stock count is lower than this order. You can still accept it; packing will take the count below zero.';

  @override
  String get ordersActionAccept => 'Accept';

  @override
  String get ordersActionDecline => 'Decline';

  @override
  String get ordersActionCancel => 'Cancel order';

  @override
  String get ordersActionPack => 'Pack';

  @override
  String get ordersActionPay => 'Paid';

  @override
  String get ordersActionReturned => 'Returned';

  @override
  String get ordersOutForDelivery => 'Out for delivery';

  @override
  String get ordersReadyForPickup => 'Ready for pickup';

  @override
  String get ordersReasonTitle => 'Reason';

  @override
  String get ordersReasonHint => 'Why?';

  @override
  String get ordersReasonSave => 'Save';

  @override
  String get ordersDialogCancel => 'Back';

  @override
  String get ordersConfirmYes => 'Yes';

  @override
  String get ordersActionFailed => 'Could not complete. Try again.';

  @override
  String get ordersCustomer => 'Customer';

  @override
  String get ordersAddress => 'Address';

  @override
  String get ordersItems => 'Items';

  @override
  String get ordersTotal => 'Total';

  @override
  String get ordersShortages => 'Short on stock';

  @override
  String ordersShortageLine(String product, String available, String required) {
    return '$product: $available of $required available';
  }

  @override
  String ordersLineQuantity(String quantity, String option) {
    return '$quantity × $option';
  }

  @override
  String ordersLinePacked(String quantity) {
    return 'Packed: $quantity';
  }

  @override
  String get ordersHistory => 'History';

  @override
  String get ordersPackTitle => 'Pack order';

  @override
  String get ordersPackScan => 'Scan';

  @override
  String get ordersPackPhoto => 'Photo';

  @override
  String get ordersPackConfirm => 'Confirm';

  @override
  String get ordersPackUnavailable => 'Not available';

  @override
  String get ordersPackNoMatch => 'This item is not in this order';

  @override
  String get ordersPackDone => 'Mark as packed';

  @override
  String ordersPackProgress(int checked, int total) {
    return '$checked of $total checked';
  }

  @override
  String get ordersPackChecked => 'Checked';

  @override
  String get ordersPackChange => 'Change';

  @override
  String get ordersPackChangeWeight => 'Change packed weight';

  @override
  String get ordersPackPending => 'To pack';

  @override
  String get ordersPackUnavailableChip => 'Not available';

  @override
  String ordersPackOrdered(String quantity) {
    return 'Ordered: $quantity';
  }

  @override
  String get ordersPackWeightTitle => 'Weight packed';

  @override
  String ordersPackWeightHint(String unit) {
    return 'Amount in $unit';
  }

  @override
  String get ordersPackWeightSave => 'Save';

  @override
  String get ordersPackFailed => 'Could not capture a photo';

  @override
  String get ordersPackNothingToPack =>
      'Nothing to pack. Use Cancel on the order instead.';

  @override
  String get ordersPackNothingPacked =>
      'Nothing was packed. Use Cancel on the order instead.';

  @override
  String get ordersPackInvalidQuantity =>
      'A packed amount is more than is in stock or ordered.';

  @override
  String get ordersPayTitle => 'Take payment';

  @override
  String get ordersPayInFull => 'Pay in full';

  @override
  String get ordersRecordPayment => 'Record payment';

  @override
  String ordersCashReceived(String amount) {
    return 'Received $amount';
  }

  @override
  String get ordersCashConfirmHint => 'Confirm cash has been received.';

  @override
  String get ordersPayCreditAction => 'Save as credit';

  @override
  String get ordersPayCash => 'Cash';

  @override
  String get ordersPayUpi => 'UPI';

  @override
  String get ordersPayReference => 'UPI reference';

  @override
  String ordersNewOrderSnack(String number) {
    return 'New order #$number';
  }

  @override
  String get ordersNewOrderOpen => 'Open';

  @override
  String ordersWaitingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count waiting',
    );
    return '$_temp0';
  }

  @override
  String ordersWaitingMany(int count) {
    return '$count+ waiting';
  }

  @override
  String ordersNewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new',
    );
    return '$_temp0';
  }

  @override
  String ordersTabWaitingCount(String count) {
    return 'Waiting ($count)';
  }

  @override
  String get ordersEmptyWaitingHint => 'New WhatsApp orders show up here.';

  @override
  String get billingPayShortageTitle => 'Stock count is lower than this bill';

  @override
  String billingPayShortageLine(
    String product,
    String required,
    String available,
  ) {
    return '$product: selling $required, count says $available';
  }

  @override
  String get billingPayShortageContinue => 'Sell and take payment';

  @override
  String get billingPayShortageFix => 'Change quantity';

  @override
  String get billingPayShortageContinueBlock => 'Check stock and pay';

  @override
  String get billingPayShortageNoteBlock =>
      'This shop doesn\'t sell below zero. Payment goes through only if the latest stock count covers this bill.';

  @override
  String get billingPayShortageNoteWarn =>
      'Selling takes the count below zero. You can correct it later in Inventory → Below zero.';

  @override
  String get inventoryBelowZeroTooltip => 'Below zero';

  @override
  String get inventoryBelowZeroTitle => 'Below zero';

  @override
  String get belowZeroProductsEmpty =>
      'No products below zero. Products sold below zero appear here so you can receive stock.';

  @override
  String get belowZeroProductsLoadFailed =>
      'Couldn\'t load below-zero products. Check your connection and try again.';

  @override
  String billingQtyStockShowsCanAdd(String quantity) {
    return 'Stock shows $quantity; you can still add it';
  }

  @override
  String billingQtyProjectedAfterLine(String projected) {
    return 'Projected stock after this line: $projected';
  }
}
