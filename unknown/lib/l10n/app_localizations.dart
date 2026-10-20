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

  /// Name of a bill that has a server-issued number, shown wherever a bill is identified (headers, lists, dialogs). Bill means one sale record.
  ///
  /// In en, this message translates to:
  /// **'Bill #{number}'**
  String billingBillNumber(int number);

  /// Name of a new bill that has no server number yet, only a position on this device.
  ///
  /// In en, this message translates to:
  /// **'New bill {ordinal}'**
  String billingBillNewOrdinal(int ordinal);

  /// Name of a bill that has neither a server number nor a device position. A draft is an unfinished bill that can be resumed.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get billingBillDraft;

  /// Snackbar shown when turning the camera flashlight on or off fails.
  ///
  /// In en, this message translates to:
  /// **'Flashlight could not be toggled: {error}'**
  String billingFlashlightFailed(String error);

  /// Tooltip of the three-dot menu button at the top right of the billing screen.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get billingMenuMoreOptions;

  /// Menu item and dialog title for giving the current bill a display name.
  ///
  /// In en, this message translates to:
  /// **'Rename Bill'**
  String get billingMenuRenameBill;

  /// Menu item and dialog button that cancels (voids) the current unfinished bill.
  ///
  /// In en, this message translates to:
  /// **'Cancel Bill'**
  String get billingMenuCancelBill;

  /// Menu item on the billing screen that opens the Inventory (products and stock) screen.
  ///
  /// In en, this message translates to:
  /// **'Inventory'**
  String get billingMenuInventory;

  /// Menu item on the billing screen that opens the screen for managing store staff.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get billingMenuUsers;

  /// Menu item and dialog title on the billing screen for choosing another store the user belongs to.
  ///
  /// In en, this message translates to:
  /// **'Switch Store'**
  String get billingMenuSwitchStore;

  /// Menu item on the billing screen that signs the user out.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get billingMenuSignOut;

  /// Label (with a trailing space) in front of the name of the product most recently added to the bill.
  ///
  /// In en, this message translates to:
  /// **'Last added: '**
  String get billingLastAdded;

  /// Snackbar when adding a suggested product to the bill fails because of a network or server problem. The suggestions stay so the user can retry.
  ///
  /// In en, this message translates to:
  /// **'Could not add that item'**
  String get billingCouldNotAddItem;

  /// Snackbar after a new bill is started, telling the user which bill scanned items will go into.
  ///
  /// In en, this message translates to:
  /// **'Scanning into {bill}'**
  String billingScanningInto(String bill);

  /// Text on the billing screen when there is no unfinished bill.
  ///
  /// In en, this message translates to:
  /// **'No active bills'**
  String get billingNoActiveBills;

  /// Button on the billing screen that starts a new bill.
  ///
  /// In en, this message translates to:
  /// **'Start a bill'**
  String get billingStartBill;

  /// Snackbar after scanning a barcode that matches no product.
  ///
  /// In en, this message translates to:
  /// **'Product not found'**
  String get billingProductNotFound;

  /// Snackbar after scanning a barcode that is not in the store but matches a shared catalog entry.
  ///
  /// In en, this message translates to:
  /// **'Catalog suggestion'**
  String get billingCatalogSuggestion;

  /// Snackbar when the user adds a product that has no selling option (pack or loose) switched on.
  ///
  /// In en, this message translates to:
  /// **'Product has no active selling options'**
  String get billingNoActiveSellingOptions;

  /// Snackbar when the scanned code points to a selling option that does not exist.
  ///
  /// In en, this message translates to:
  /// **'Invalid selling option'**
  String get billingInvalidSellingOption;

  /// Snackbar when the user edits a bill line whose product has been removed.
  ///
  /// In en, this message translates to:
  /// **'This product is no longer available'**
  String get billingProductUnavailable;

  /// Snackbar when the user edits a bill line for a product that is inactive (hidden from Billing but history kept).
  ///
  /// In en, this message translates to:
  /// **'This product is not currently active. Restore it from Inventory to change this line.'**
  String get billingProductInactiveLine;

  /// Label of the text field in the rename-bill dialog.
  ///
  /// In en, this message translates to:
  /// **'Bill display name'**
  String get billingBillNameLabel;

  /// Example shown inside the bill-name field of the rename-bill dialog.
  ///
  /// In en, this message translates to:
  /// **'e.g. Counter 2, Table 5'**
  String get billingBillNameHint;

  /// Button that closes a billing dialog without doing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get billingCancel;

  /// Button that saves in a billing dialog.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get billingSave;

  /// Title of the confirmation dialog for cancelling the current bill.
  ///
  /// In en, this message translates to:
  /// **'Cancel Bill?'**
  String get billingCancelBillTitle;

  /// Body of the confirmation dialog for cancelling the current bill, naming the bill and how many items are on it.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to cancel {bill} ({count, plural, =1{1 item} other{{count} items}})? This action cannot be undone.'**
  String billingCancelBillBody(String bill, int count);

  /// Button in the cancel-bill dialog that keeps the bill instead of cancelling it.
  ///
  /// In en, this message translates to:
  /// **'Keep Bill'**
  String get billingKeepBill;

  /// Snackbar after a bill has been cancelled.
  ///
  /// In en, this message translates to:
  /// **'{bill} cancelled'**
  String billingBillCancelled(String bill);

  /// Message on the billing screen when the first load of the store's products fails and nothing is saved on the phone.
  ///
  /// In en, this message translates to:
  /// **'Could not load store data.'**
  String get billingStoreDataLoadFailed;

  /// Button that retries loading.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get billingRetry;

  /// Snackbar when the app cannot open the phone settings screen for the camera permission.
  ///
  /// In en, this message translates to:
  /// **'Could not open Settings. Open Settings and allow camera access.'**
  String get billingOpenSettingsFailed;

  /// Snackbar when retrying the camera fails.
  ///
  /// In en, this message translates to:
  /// **'The camera could not start. Try again.'**
  String get billingCameraStartFailed;

  /// Scanner status shown while the barcode is being matched to a product.
  ///
  /// In en, this message translates to:
  /// **'Looking up product…'**
  String get billingStatusLookingUp;

  /// Scanner status shown while the scanned item is being added to the bill.
  ///
  /// In en, this message translates to:
  /// **'Adding to bill…'**
  String get billingStatusAdding;

  /// Scanner status shown after an item was added to the bill.
  ///
  /// In en, this message translates to:
  /// **'Item added'**
  String get billingStatusAdded;

  /// Scanner status shown when the scanned item could not be added to the bill.
  ///
  /// In en, this message translates to:
  /// **'Could not add item'**
  String get billingStatusRejected;

  /// Scanner status shown when the user must choose a quantity before the item is added.
  ///
  /// In en, this message translates to:
  /// **'Select quantity'**
  String get billingStatusNeedsQuantity;

  /// Scanner status shown when the scanned barcode matches no product. Barcode is a product code.
  ///
  /// In en, this message translates to:
  /// **'Barcode not found'**
  String get billingStatusNotFound;

  /// Scanner status shown while the user changes to another bill.
  ///
  /// In en, this message translates to:
  /// **'Switching bill…'**
  String get billingStatusSwitching;

  /// Scanner status shown when scanning is paused, for example while a sheet is open.
  ///
  /// In en, this message translates to:
  /// **'Scanner paused'**
  String get billingStatusPaused;

  /// Scanner status and panel text shown when the camera cannot be used.
  ///
  /// In en, this message translates to:
  /// **'Camera unavailable'**
  String get billingStatusCameraUnavailable;

  /// Scanner hint shown when the scanner is ready and waiting for a barcode.
  ///
  /// In en, this message translates to:
  /// **'Point camera at barcode'**
  String get billingStatusPointCamera;

  /// Short scanner status in the billing header when the scanner is ready.
  ///
  /// In en, this message translates to:
  /// **'Scanner ready'**
  String get billingStatusReady;

  /// Short scanner status in the billing header while the user is reviewing the bill and scanning is paused.
  ///
  /// In en, this message translates to:
  /// **'Scanner paused · Review mode'**
  String get billingStatusReviewMode;

  /// Screen reader announcement when the user opens the bill review and scanning pauses.
  ///
  /// In en, this message translates to:
  /// **'Scanner paused. Review mode'**
  String get billingStatusReviewAnnounce;

  /// Tooltip of the button that photographs an item without a barcode and suggests matching products. Suggest is the action name.
  ///
  /// In en, this message translates to:
  /// **'Suggest products'**
  String get billingSuggestProducts;

  /// Text on the collapsed scanner panel while the user reviews a bill.
  ///
  /// In en, this message translates to:
  /// **'Scanning paused for {bill}'**
  String billingScanningPausedFor(String bill);

  /// Tooltip of the camera button that goes back from bill review to scanning.
  ///
  /// In en, this message translates to:
  /// **'Resume scanning'**
  String get billingResumeScanning;

  /// Button on the scanner panel that opens the bill for review.
  ///
  /// In en, this message translates to:
  /// **'Review bill'**
  String get billingReviewBill;

  /// Tooltip of the back arrow in the billing header.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get billingBack;

  /// Tooltip of the camera flashlight button when the flashlight is on.
  ///
  /// In en, this message translates to:
  /// **'Turn off flash'**
  String get billingFlashOff;

  /// Tooltip of the camera flashlight button when the flashlight is off.
  ///
  /// In en, this message translates to:
  /// **'Turn on flash'**
  String get billingFlashOn;

  /// Number of items (bill lines) on a bill, shown as a small badge.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String billingItemCount(int count);

  /// Title of a bill that has a display name: the name the user gave it followed by its number label in brackets.
  ///
  /// In en, this message translates to:
  /// **'{name} ({bill})'**
  String billingBillTitleNamed(String name, String bill);

  /// Title of the confirmation dialog for cancelling a bill.
  ///
  /// In en, this message translates to:
  /// **'Cancel {bill}?'**
  String billingCancelNamedTitle(String bill);

  /// Body of the confirmation dialog for cancelling a bill, saying how many items will be lost.
  ///
  /// In en, this message translates to:
  /// **'This bill has {count, plural, =1{1 item} other{{count} items}}. Cancelling will discard all items in this bill.'**
  String billingCancelNamedBody(int count);

  /// Title of the billing header when no bill is open.
  ///
  /// In en, this message translates to:
  /// **'Billing'**
  String get billingTitle;

  /// Screen reader label of the camera scanner area on the billing screen.
  ///
  /// In en, this message translates to:
  /// **'Billing scanner'**
  String get billingScannerPaneSemantic;

  /// Chip at the end of the recent-bills row that opens the full list; the number is how many open bills there are.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String billingAllBillsCount(int count);

  /// Tooltip of the plus button that starts a new bill.
  ///
  /// In en, this message translates to:
  /// **'New Bill'**
  String get billingNewBill;

  /// Title of the sheet listing all unfinished bills; the number is how many there are.
  ///
  /// In en, this message translates to:
  /// **'Open Bills ({count})'**
  String billingOpenBillsTitle(int count);

  /// Subtitle of the sheet listing all unfinished bills.
  ///
  /// In en, this message translates to:
  /// **'Select a bill to switch or create a new one'**
  String get billingOpenBillsSubtitle;

  /// Button at the end of the open-bills list that loads more bills.
  ///
  /// In en, this message translates to:
  /// **'Load More Bills'**
  String get billingLoadMoreBills;

  /// Button at the bottom of the open-bills sheet that starts a new bill.
  ///
  /// In en, this message translates to:
  /// **'Create New Bill'**
  String get billingCreateNewBill;

  /// Tooltip of the close button on the row of suggested products.
  ///
  /// In en, this message translates to:
  /// **'Dismiss suggestions'**
  String get billingDismissSuggestions;

  /// Heading of the bill drawer while the bill is open for review.
  ///
  /// In en, this message translates to:
  /// **'Back to scanning'**
  String get billingDrawerBackToScanning;

  /// Screen reader label of the collapsed bill drawer header: opens the bill for review. The bill is its number or name.
  ///
  /// In en, this message translates to:
  /// **'Review Bill {bill}, {count, plural, =1{1 item} other{{count} items}}, total {total}'**
  String billingDrawerReviewSemantic(String bill, int count, String total);

  /// Screen reader label of the expanded bill drawer header: closes the review and goes back to scanning.
  ///
  /// In en, this message translates to:
  /// **'Collapse Bill {bill} and resume scanner'**
  String billingDrawerCollapseSemantic(String bill);

  /// Button that opens the product search while billing.
  ///
  /// In en, this message translates to:
  /// **'Search item'**
  String get billingSearchItem;

  /// Button that opens the checkout for the bill, with the bill total.
  ///
  /// In en, this message translates to:
  /// **'Review & Pay · {amount}'**
  String billingReviewAndPay(String amount);

  /// Text of the sheet that tells the user an unfinished bill has a problem to resolve. A draft is an unfinished bill.
  ///
  /// In en, this message translates to:
  /// **'Draft needs attention'**
  String get billingDraftNeedsAttention;

  /// Heading shown in the bill when no item has been added yet.
  ///
  /// In en, this message translates to:
  /// **'Cart is empty'**
  String get billingCartEmpty;

  /// Explanation shown in an empty bill. The quoted name matches the Search item button.
  ///
  /// In en, this message translates to:
  /// **'Scan barcodes or use \"Search item\" below to add products'**
  String get billingCartEmptyHint;

  /// Warning on a bill line when the product has less stock than the bill needs. Stock means quantity on hand.
  ///
  /// In en, this message translates to:
  /// **'Short on stock'**
  String get billingShortOnStock;

  /// Banner shown when checkout is refused for lack of stock; the values are quantities with units.
  ///
  /// In en, this message translates to:
  /// **'These items need {required}; only {available} is available'**
  String billingStockShortage(String required, String available);

  /// Detail line under a loose (measured) product in the bill: the quantity and the price rate.
  ///
  /// In en, this message translates to:
  /// **'{quantity} at {price}'**
  String billingLineMeasuredDetail(String quantity, String price);

  /// Detail line under a pack product in the bill: how many packs and how much stock they use.
  ///
  /// In en, this message translates to:
  /// **'{packs} · uses {stock} from stock'**
  String billingLinePackDetail(String packs, String stock);

  /// Price of a pack, e.g. ₹1,350 per sack; the label is the pack name given by the store.
  ///
  /// In en, this message translates to:
  /// **'{price} per {label}'**
  String billingPricePerPack(String price, String label);

  /// Price of a loose product per quantity, e.g. ₹8 per 100 g.
  ///
  /// In en, this message translates to:
  /// **'{price} per {quantity}'**
  String billingPricePerQuantity(String price, String quantity);

  /// Label of the search box in the product search sheet.
  ///
  /// In en, this message translates to:
  /// **'Search products'**
  String get billingSearchProductsLabel;

  /// Text in the product search sheet when the store has no products.
  ///
  /// In en, this message translates to:
  /// **'No products in inventory'**
  String get billingSearchNoProducts;

  /// Text in the product search sheet when the search finds nothing; the query is what the user typed.
  ///
  /// In en, this message translates to:
  /// **'No products matching \"{query}\"'**
  String billingSearchNoMatch(String query);

  /// Second line of a product in the search sheet: quantity on hand and selling price.
  ///
  /// In en, this message translates to:
  /// **'Stock: {stock} • {price}'**
  String billingSearchStockLine(int stock, String price);

  /// Heading of the sheet shown after scanning a barcode that is in the shared catalog but not in this store.
  ///
  /// In en, this message translates to:
  /// **'Not in this shop yet'**
  String get billingUnknownNotInShop;

  /// Heading of the sheet shown after scanning a barcode that matches no product.
  ///
  /// In en, this message translates to:
  /// **'Unknown Barcode'**
  String get billingUnknownTitle;

  /// Line in the unknown-barcode sheet showing the scanned code.
  ///
  /// In en, this message translates to:
  /// **'Barcode: {barcode}'**
  String billingUnknownBarcodeLine(String barcode);

  /// Label on a product suggestion that comes from a shared catalogue and is not part of this store's own data.
  ///
  /// In en, this message translates to:
  /// **'Catalogue Suggestion · Not store data'**
  String get billingUnknownCatalogBadge;

  /// Brand line of a catalogue suggestion.
  ///
  /// In en, this message translates to:
  /// **'Brand: {brand}'**
  String billingUnknownBrand(String brand);

  /// Line naming where a catalogue suggestion came from.
  ///
  /// In en, this message translates to:
  /// **'Source: {source}'**
  String billingUnknownSource(String source);

  /// Line showing how reliable a catalogue suggestion is; the level is High, Medium or Low.
  ///
  /// In en, this message translates to:
  /// **'Confidence: {level}'**
  String billingUnknownConfidence(String level);

  /// Reliability level of a catalogue suggestion: high.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get billingConfidenceHigh;

  /// Reliability level of a catalogue suggestion: medium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get billingConfidenceMedium;

  /// Reliability level of a catalogue suggestion: low.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get billingConfidenceLow;

  /// Line giving the date a catalogue suggestion was last verified.
  ///
  /// In en, this message translates to:
  /// **'Verified: {date}'**
  String billingUnknownVerified(String date);

  /// Explanation in the unknown-barcode sheet.
  ///
  /// In en, this message translates to:
  /// **'This barcode is not linked to any product in your catalog.'**
  String get billingUnknownNotLinked;

  /// Button that adds the suggested catalogue product to the store; the name is the product name.
  ///
  /// In en, this message translates to:
  /// **'Add \"{name}\"'**
  String billingUnknownAddSuggested(String name);

  /// Button in the unknown-barcode sheet that opens the form to create a product with the scanned barcode.
  ///
  /// In en, this message translates to:
  /// **'Create New Product'**
  String get billingUnknownCreateProduct;

  /// Button in the unknown-barcode sheet that attaches the scanned barcode to a product already in the store.
  ///
  /// In en, this message translates to:
  /// **'Assign to Existing Product'**
  String get billingUnknownAssignProduct;

  /// Snackbar telling a user without permission to ask the store owner to add the product.
  ///
  /// In en, this message translates to:
  /// **'Please ask a store owner to add this product to inventory.'**
  String get billingUnknownAskOwnerMessage;

  /// Button for users who cannot add products; tapping it explains they should ask the store owner.
  ///
  /// In en, this message translates to:
  /// **'Ask Store Owner to Add Product'**
  String get billingUnknownAskOwner;

  /// Button in the unknown-barcode sheet that opens the product search.
  ///
  /// In en, this message translates to:
  /// **'Search Item'**
  String get billingUnknownSearchItem;

  /// Button in the unknown-barcode sheet that closes it and scans again.
  ///
  /// In en, this message translates to:
  /// **'Scan Again'**
  String get billingUnknownScanAgain;

  /// Sync status label for a bill with a conflict that must be resolved.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get billingSyncNeedsAttention;

  /// Sync status label while a change is being saved on the phone.
  ///
  /// In en, this message translates to:
  /// **'Saving locally'**
  String get billingSyncSavingLocally;

  /// Sync status label when the phone has no internet.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get billingSyncOffline;

  /// Sync status label for bills that are saved on the phone but not yet sent to the server.
  ///
  /// In en, this message translates to:
  /// **'Waiting to sync'**
  String get billingSyncWaiting;

  /// Sync status label when everything is saved on the server.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get billingSyncSynced;

  /// Hint under the sync status when the bill must be synced to the server before payment can be taken.
  ///
  /// In en, this message translates to:
  /// **'Connect to sync this bill before payment'**
  String get billingSyncCheckoutHint;

  /// Hint and status when the saved sign-in has expired offline and bills are read-only until the user reconnects.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue editing'**
  String get billingSyncReconnectHint;

  /// Button in the sync status strip that tries to sync again.
  ///
  /// In en, this message translates to:
  /// **'Retry sync'**
  String get billingSyncRetry;

  /// Snackbar when the user tries to add a product that has no selling option switched on.
  ///
  /// In en, this message translates to:
  /// **'This product has no active selling option'**
  String get billingQtyNoActiveOption;

  /// Small heading of the quantity sheet when changing a line of bill number N.
  ///
  /// In en, this message translates to:
  /// **'EDITING LINE · BILL #{number}'**
  String billingQtyHeaderEditBill(int number);

  /// Small heading of the quantity sheet when changing a line of a bill that has no number yet.
  ///
  /// In en, this message translates to:
  /// **'EDITING LINE'**
  String get billingQtyHeaderEdit;

  /// Small heading of the quantity sheet when adding a product to bill number N.
  ///
  /// In en, this message translates to:
  /// **'ADDING TO BILL #{number}'**
  String billingQtyHeaderAddBill(int number);

  /// Small heading of the quantity sheet when adding a product to a bill that has no number yet.
  ///
  /// In en, this message translates to:
  /// **'ADDING TO BILL'**
  String get billingQtyHeaderAdd;

  /// Line in the quantity sheet showing how much of the product is in stock, with unit.
  ///
  /// In en, this message translates to:
  /// **'Current stock: {quantity}'**
  String billingQtyCurrentStock(String quantity);

  /// Label of the dropdown in the quantity sheet for choosing how the product is sold (a pack or loose).
  ///
  /// In en, this message translates to:
  /// **'Selling option'**
  String get billingQtySellingOption;

  /// Helper text under the selling-option dropdown showing the price rate.
  ///
  /// In en, this message translates to:
  /// **'Unit price: {price}'**
  String billingQtyUnitPrice(String price);

  /// Error in the quantity sheet when the entered quantity is more than the stock.
  ///
  /// In en, this message translates to:
  /// **'Only {quantity} available'**
  String billingQtyOnlyAvailable(String quantity);

  /// Line in the quantity sheet saying how much stock this sale uses and what will be left after checkout.
  ///
  /// In en, this message translates to:
  /// **'Uses {quantity} from current stock · projected after checkout: {projected}'**
  String billingQtyUses(String quantity, String projected);

  /// Label before the computed price of the line in the quantity sheet.
  ///
  /// In en, this message translates to:
  /// **'Calculated Line Total:'**
  String get billingQtyCalculatedTotal;

  /// Button in the quantity sheet that saves the changed line; shows the line total.
  ///
  /// In en, this message translates to:
  /// **'Update line · {total}'**
  String billingQtyUpdateLineTotal(String total);

  /// Button in the quantity sheet that saves the changed line.
  ///
  /// In en, this message translates to:
  /// **'Update line'**
  String get billingQtyUpdateLine;

  /// Button in the quantity sheet that adds the product to bill number N; shows the amount.
  ///
  /// In en, this message translates to:
  /// **'Add {total} to Bill #{number}'**
  String billingQtyAddTotalToBillNumber(String total, int number);

  /// Button in the quantity sheet that adds the product to bill number N.
  ///
  /// In en, this message translates to:
  /// **'Add to Bill #{number}'**
  String billingQtyAddToBillNumber(int number);

  /// Button in the quantity sheet that adds the product to the open bill; shows the amount.
  ///
  /// In en, this message translates to:
  /// **'Add {total} to Bill'**
  String billingQtyAddTotalToBill(String total);

  /// Button in the quantity sheet that adds the product to the open bill.
  ///
  /// In en, this message translates to:
  /// **'Add to Bill'**
  String get billingQtyAddToBill;

  /// Chip in the quantity sheet that lets the user type any quantity instead of a quick amount.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get billingQtyCustom;

  /// Label of the quantity text box in the quantity sheet; the unit is the selling option name.
  ///
  /// In en, this message translates to:
  /// **'Quantity ({unit})'**
  String billingQtyInputLabel(String unit);

  /// Error under the quantity box when the quantity is empty, zero or not a number.
  ///
  /// In en, this message translates to:
  /// **'Enter a positive quantity'**
  String get billingQtyErrorPositive;

  /// Error under the quantity box when the quantity is too small to count in the product's smallest unit.
  ///
  /// In en, this message translates to:
  /// **'Quantity is smaller than the base unit'**
  String get billingQtyErrorTooSmall;

  /// Title of the checkout sheet for a bill that has a display name: its number label, then the name.
  ///
  /// In en, this message translates to:
  /// **'{bill} • {name}'**
  String billingCheckoutBillTitle(String bill, String name);

  /// Second line of the checkout sheet header: number of items and the bill total.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}} • {total}'**
  String billingCheckoutSummary(int count, String total);

  /// Banner in the checkout sheet when payment could not be sent because the network was down.
  ///
  /// In en, this message translates to:
  /// **'Network unavailable. Please retry.'**
  String get billingCheckoutNetworkUnavailable;

  /// Payment method card title in checkout: cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get billingPayCash;

  /// Description of the cash payment method card.
  ///
  /// In en, this message translates to:
  /// **'Collect cash and compute exact change'**
  String get billingPayCashHint;

  /// Payment method card title in checkout: UPI payment by showing a QR code. UPI stays as UPI.
  ///
  /// In en, this message translates to:
  /// **'UPI QR'**
  String get billingPayUpi;

  /// Description of the UPI payment method card when UPI is set up.
  ///
  /// In en, this message translates to:
  /// **'Display QR code for customer scan'**
  String get billingPayUpiHint;

  /// Description of the UPI payment method card when the store has not set up UPI yet.
  ///
  /// In en, this message translates to:
  /// **'UPI setup required'**
  String get billingPayUpiSetupRequired;

  /// Button on the UPI payment card (owners only) that opens the UPI setup sheet.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get billingPayUpiSetUp;

  /// Text on the UPI payment card for users who are not the owner.
  ///
  /// In en, this message translates to:
  /// **'Ask owner to set up'**
  String get billingPayUpiAskOwner;

  /// Payment method card title in checkout: the customer pays later and the amount is recorded against them (udhaar).
  ///
  /// In en, this message translates to:
  /// **'Credit (Udhar)'**
  String get billingPayCredit;

  /// Description of the credit payment method card.
  ///
  /// In en, this message translates to:
  /// **'Record balance against customer account'**
  String get billingPayCreditHint;

  /// Label before the bill total on the cash payment screen.
  ///
  /// In en, this message translates to:
  /// **'Bill Total Due:'**
  String get billingCashTotalDue;

  /// Label of the box where the cashier types how much cash the customer gave.
  ///
  /// In en, this message translates to:
  /// **'Cash Received (₹)'**
  String get billingCashReceivedLabel;

  /// Error under the cash box when the amount is less than the bill total.
  ///
  /// In en, this message translates to:
  /// **'Amount cannot be less than total bill'**
  String get billingCashTooLow;

  /// Quick-pick chip that fills in exactly the bill total as cash received.
  ///
  /// In en, this message translates to:
  /// **'Exact {amount}'**
  String billingCashExact(String amount);

  /// Label before the amount of change the cashier must give back.
  ///
  /// In en, this message translates to:
  /// **'Change to Return:'**
  String get billingCashChangeToReturn;

  /// Label before the amount still missing when the cash given is less than the total.
  ///
  /// In en, this message translates to:
  /// **'Shortfall:'**
  String get billingCashShortfall;

  /// Label before the change amount when it is zero.
  ///
  /// In en, this message translates to:
  /// **'Change:'**
  String get billingCashChange;

  /// Zero change, shown when the cash given equals the bill total.
  ///
  /// In en, this message translates to:
  /// **'{amount} (Exact)'**
  String billingCashExactChange(String amount);

  /// Button text while a payment is being sent.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get billingProcessing;

  /// Button that confirms the cash payment.
  ///
  /// In en, this message translates to:
  /// **'Complete Cash Payment'**
  String get billingCompleteCashPayment;

  /// Label above the amount on the UPI QR screen.
  ///
  /// In en, this message translates to:
  /// **'Amount Due'**
  String get billingUpiAmountDue;

  /// Screen reader label of the QR code the customer scans to pay.
  ///
  /// In en, this message translates to:
  /// **'UPI QR Code for customer payment'**
  String get billingUpiQrSemantic;

  /// Line on the UPI QR screen with the payment reference code.
  ///
  /// In en, this message translates to:
  /// **'Reference: {reference}'**
  String billingUpiReference(String reference);

  /// Banner on the UPI QR screen while waiting for the customer to pay.
  ///
  /// In en, this message translates to:
  /// **'Waiting for customer payment…'**
  String get billingUpiWaiting;

  /// Warning on the UPI QR screen: check that the money has arrived before confirming.
  ///
  /// In en, this message translates to:
  /// **'Verify the notification in your UPI app or soundbox before confirming.'**
  String get billingUpiVerify;

  /// Button text while the UPI payment is being confirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirming…'**
  String get billingUpiConfirming;

  /// Button on the UPI QR screen that confirms the money has arrived.
  ///
  /// In en, this message translates to:
  /// **'I Have Received {amount}'**
  String billingUpiReceived(String amount);

  /// Label before the bill total on the credit payment screen.
  ///
  /// In en, this message translates to:
  /// **'Credit Amount:'**
  String get billingCreditAmount;

  /// Label of the customer phone box on the credit payment screen.
  ///
  /// In en, this message translates to:
  /// **'Customer Mobile Number'**
  String get billingCreditPhoneLabel;

  /// Hint inside the customer phone box.
  ///
  /// In en, this message translates to:
  /// **'10-digit mobile number'**
  String get billingCreditPhoneHint;

  /// Line shown when the phone number matches a customer already saved.
  ///
  /// In en, this message translates to:
  /// **'Existing Customer: {name}'**
  String billingCreditExistingCustomer(String name);

  /// Label of the customer name box on the credit payment screen.
  ///
  /// In en, this message translates to:
  /// **'Customer Name'**
  String get billingCreditNameLabel;

  /// Hint inside the customer name box.
  ///
  /// In en, this message translates to:
  /// **'Enter customer name'**
  String get billingCreditNameHint;

  /// Label of the optional date when the customer promises to pay.
  ///
  /// In en, this message translates to:
  /// **'Expected Payment Date (Optional)'**
  String get billingCreditDueLabel;

  /// Placeholder in the date box before a date is chosen.
  ///
  /// In en, this message translates to:
  /// **'Select due date'**
  String get billingCreditDueSelect;

  /// Label of the optional note box on the credit payment screen.
  ///
  /// In en, this message translates to:
  /// **'Note (Optional)'**
  String get billingCreditNoteLabel;

  /// Example inside the note box.
  ///
  /// In en, this message translates to:
  /// **'e.g. promised on salary day'**
  String get billingCreditNoteHint;

  /// Button text while the credit is being saved.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get billingSaving;

  /// Button that records the bill total as credit (udhaar) against the customer.
  ///
  /// In en, this message translates to:
  /// **'Save {amount} as Credit'**
  String billingSaveAsCredit(String amount);

  /// Headline after a bill was saved as credit.
  ///
  /// In en, this message translates to:
  /// **'Credit Recorded'**
  String get billingSuccessCreditRecorded;

  /// Detail after a bill was saved as credit: the amount the named customer now owes.
  ///
  /// In en, this message translates to:
  /// **'{amount} outstanding for {name}'**
  String billingSuccessCreditDetail(String amount, String name);

  /// Headline after a UPI payment was confirmed.
  ///
  /// In en, this message translates to:
  /// **'Payment Received'**
  String get billingSuccessPaymentReceived;

  /// Detail after a UPI payment was confirmed.
  ///
  /// In en, this message translates to:
  /// **'{amount} received via UPI'**
  String billingSuccessUpiDetail(String amount);

  /// Headline after a cash payment where change must be given back.
  ///
  /// In en, this message translates to:
  /// **'Return {amount}'**
  String billingSuccessReturn(String amount);

  /// Detail after a cash payment with change: the bill total and the cash given.
  ///
  /// In en, this message translates to:
  /// **'{total} paid with {cash} cash'**
  String billingSuccessCashDetail(String total, String cash);

  /// Headline after a cash payment that matched the total exactly.
  ///
  /// In en, this message translates to:
  /// **'Exact Cash Received'**
  String get billingSuccessExactCash;

  /// Detail after an exact cash payment.
  ///
  /// In en, this message translates to:
  /// **'{amount} paid in full'**
  String billingSuccessPaidInFull(String amount);

  /// Generic headline after a payment succeeded.
  ///
  /// In en, this message translates to:
  /// **'Payment Successful'**
  String get billingSuccessPaymentSuccessful;

  /// Generic detail after a payment succeeded.
  ///
  /// In en, this message translates to:
  /// **'{amount} settled'**
  String billingSuccessSettled(String amount);

  /// Chip on the payment success screen: bill label and number of items.
  ///
  /// In en, this message translates to:
  /// **'{bill} • {count, plural, =1{1 item} other{{count} items}}'**
  String billingSuccessBillSummary(String bill, int count);

  /// Button on the payment success screen that closes it and goes to the next bill.
  ///
  /// In en, this message translates to:
  /// **'Done — Next Bill'**
  String get billingSuccessDoneNext;

  /// Button that closes a billing screen or sheet.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get billingClose;

  /// Title of the sheet where the owner enters the store's UPI details.
  ///
  /// In en, this message translates to:
  /// **'Store UPI Setup'**
  String get billingUpiSetupTitle;

  /// Explanation at the top of the UPI setup sheet.
  ///
  /// In en, this message translates to:
  /// **'Enter your business UPI ID and name to generate dynamic payment QR codes for customers.'**
  String get billingUpiSetupIntro;

  /// Label of the UPI ID box. VPA is the virtual payment address.
  ///
  /// In en, this message translates to:
  /// **'UPI ID (VPA)'**
  String get billingUpiIdLabel;

  /// Example inside the UPI ID box.
  ///
  /// In en, this message translates to:
  /// **'e.g. store@icici or mobile@upi'**
  String get billingUpiIdHint;

  /// Label of the box for the name that customers see when paying by UPI.
  ///
  /// In en, this message translates to:
  /// **'Store / Payee Name'**
  String get billingUpiPayeeLabel;

  /// Example inside the payee name box.
  ///
  /// In en, this message translates to:
  /// **'e.g. Sharma Supermarket'**
  String get billingUpiPayeeHint;

  /// Button that saves the UPI details.
  ///
  /// In en, this message translates to:
  /// **'Save UPI Settings'**
  String get billingUpiSave;

  /// Error in the UPI setup sheet when a name is given but the UPI ID is empty.
  ///
  /// In en, this message translates to:
  /// **'UPI ID is required'**
  String get billingUpiIdRequired;

  /// Error in the UPI setup sheet when a UPI ID is given but the name is empty.
  ///
  /// In en, this message translates to:
  /// **'Payee Name is required'**
  String get billingUpiPayeeRequired;

  /// Error in the UPI setup sheet when someone else changed the UPI details; the latest details were loaded.
  ///
  /// In en, this message translates to:
  /// **'Payment profile was modified elsewhere. Reloaded.'**
  String get billingUpiProfileReloaded;

  /// Error in the UPI setup sheet when the UPI details changed elsewhere and could not be reloaded.
  ///
  /// In en, this message translates to:
  /// **'Profile version conflict. Please retry.'**
  String get billingUpiProfileConflict;

  /// Status of a bill that is not finished yet, shown as a badge and in filters. A draft is an unfinished bill.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get billingStatusDraftBadge;

  /// Status of a bill that is finished and paid or recorded as credit.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get billingStatusCompletedBadge;

  /// Status of a bill that was cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get billingStatusCancelledBadge;

  /// Payment method name: cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get billingMethodCash;

  /// Payment method name: UPI.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get billingMethodUpi;

  /// Payment method name: credit, the customer pays later (udhaar).
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get billingMethodCredit;

  /// Line on a bill card showing the credit amount the customer has not paid yet.
  ///
  /// In en, this message translates to:
  /// **'{amount} outstanding'**
  String billingHistoryOutstanding(String amount);

  /// Hint inside the search box on the bills list.
  ///
  /// In en, this message translates to:
  /// **'Bill number, name or phone'**
  String get billingHistorySearchHint;

  /// Tooltip of the filter button and title of the filter sheet on the bills list.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get billingHistoryFilters;

  /// Chip showing the active bill status filter.
  ///
  /// In en, this message translates to:
  /// **'Status: {status}'**
  String billingHistoryStatusChip(String status);

  /// Chip showing the active payment method filter.
  ///
  /// In en, this message translates to:
  /// **'Method: {method}'**
  String billingHistoryMethodChip(String method);

  /// Chip showing the active date range filter.
  ///
  /// In en, this message translates to:
  /// **'Dates: {range}'**
  String billingHistoryDatesChip(String range);

  /// Button on the bills list that removes all active filters.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get billingHistoryClear;

  /// Button to retry loading bills or a bill.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get billingTryAgain;

  /// Button at the end of the bills list that loads older bills.
  ///
  /// In en, this message translates to:
  /// **'Load older bills'**
  String get billingLoadOlderBills;

  /// Heading shown when a search or filter on the bills list finds nothing.
  ///
  /// In en, this message translates to:
  /// **'No matching bills'**
  String get billingHistoryEmptyFilteredTitle;

  /// Heading shown on the bills list when the store has no bills.
  ///
  /// In en, this message translates to:
  /// **'No bills yet'**
  String get billingHistoryEmptyTitle;

  /// Explanation shown when a search or filter on the bills list finds nothing.
  ///
  /// In en, this message translates to:
  /// **'Try a different bill number, name, phone number or date range, or clear the filters to see every bill.'**
  String get billingHistoryEmptyFilteredBody;

  /// Explanation shown on the bills list when the store has no bills yet.
  ///
  /// In en, this message translates to:
  /// **'Bills you complete at the counter will appear here, newest first.'**
  String get billingHistoryEmptyBody;

  /// Button on the empty bills list that removes all active filters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get billingHistoryClearFilters;

  /// Heading above the bill status choices in the filter sheet.
  ///
  /// In en, this message translates to:
  /// **'Bill status'**
  String get billingHistoryBillStatus;

  /// Filter choice that matches every bill status or payment method.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get billingHistoryAll;

  /// Heading above the payment method choices in the filter sheet.
  ///
  /// In en, this message translates to:
  /// **'Payment method'**
  String get billingHistoryPaymentMethod;

  /// Heading above the date range button in the filter sheet.
  ///
  /// In en, this message translates to:
  /// **'Date range'**
  String get billingHistoryDateRange;

  /// Button in the filter sheet that removes the date range.
  ///
  /// In en, this message translates to:
  /// **'Clear dates'**
  String get billingHistoryClearDates;

  /// Button that closes the filter sheet.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get billingHistoryDone;

  /// Date range button text when no date range is chosen.
  ///
  /// In en, this message translates to:
  /// **'Any date'**
  String get billingHistoryAnyDate;

  /// A date range, from one date to another.
  ///
  /// In en, this message translates to:
  /// **'{from} – {to}'**
  String billingHistoryRange(String from, String to);

  /// A date range with only a start date.
  ///
  /// In en, this message translates to:
  /// **'From {date}'**
  String billingHistoryFrom(String date);

  /// A date range with only an end date.
  ///
  /// In en, this message translates to:
  /// **'Until {date}'**
  String billingHistoryUntil(String date);

  /// App bar title of the bill details screen while the bill is not loaded.
  ///
  /// In en, this message translates to:
  /// **'Bill'**
  String get billingDetailsTitle;

  /// Error on the bill details screen when the bill does not exist.
  ///
  /// In en, this message translates to:
  /// **'This bill could not be found.'**
  String get billingDetailsNotFound;

  /// Error on the bill details screen when loading fails.
  ///
  /// In en, this message translates to:
  /// **'Could not load this bill.'**
  String get billingDetailsLoadFailed;

  /// Heading of the customer card on the bill details screen.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get billingDetailsCustomer;

  /// Row label for the customer's name on the bill details screen.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get billingDetailsName;

  /// Row label for the customer's phone number on the bill details screen.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get billingDetailsPhone;

  /// Label for the bill total on the bill details screen.
  ///
  /// In en, this message translates to:
  /// **'Total due'**
  String get billingDetailsTotalDue;

  /// Row label for when the bill was created.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get billingDetailsCreated;

  /// Row label for when the bill was completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get billingDetailsCompleted;

  /// Row label for the payment method.
  ///
  /// In en, this message translates to:
  /// **'Method'**
  String get billingDetailsMethod;

  /// Row label for the cash amount the customer handed over.
  ///
  /// In en, this message translates to:
  /// **'Tendered'**
  String get billingDetailsTendered;

  /// Row label for the change given back for a cash payment.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get billingDetailsChange;

  /// Row label for the UPI payment reference.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get billingDetailsReference;

  /// Row label for the date a credit amount is expected to be paid.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get billingDetailsDueDate;

  /// Row label for the note on a credit payment.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get billingDetailsNote;

  /// Heading of the payment card on the bill details screen.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get billingDetailsPayment;

  /// Heading of the items card when the bill has no items.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get billingDetailsItems;

  /// Heading of the items card with the number of items.
  ///
  /// In en, this message translates to:
  /// **'Items ({count})'**
  String billingDetailsItemsCount(int count);

  /// Text on the bill details screen when the bill has no items.
  ///
  /// In en, this message translates to:
  /// **'No items on this bill.'**
  String get billingDetailsNoItems;

  /// Status badge: the bill is fully paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get billingSettlementPaid;

  /// Status badge: money is still owed on the bill (credit).
  ///
  /// In en, this message translates to:
  /// **'Outstanding'**
  String get billingSettlementOutstanding;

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

  /// Filter chip on the customer list that shows every customer, regardless of credit.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get customersCreditAll;

  /// Filter chip on the customer list that shows only customers who owe money (credit means sales paid later, udhaar).
  ///
  /// In en, this message translates to:
  /// **'Has credit'**
  String get customersCreditHasCredit;

  /// Filter chip on the customer list, and a label on the customer details screen, for credit that has passed its due date.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get customersCreditOverdue;

  /// Sort menu option on the customer list: customers owing the most come first.
  ///
  /// In en, this message translates to:
  /// **'Highest credit'**
  String get customersSortHighestCredit;

  /// Sort menu option on the customer list: customers who bought most recently come first.
  ///
  /// In en, this message translates to:
  /// **'Recent purchase'**
  String get customersSortRecentPurchase;

  /// Sort menu option on the customer list: most recently added customers come first.
  ///
  /// In en, this message translates to:
  /// **'Newest customer'**
  String get customersSortNewest;

  /// Sort menu option on the customer list: alphabetical by name.
  ///
  /// In en, this message translates to:
  /// **'Name (A–Z)'**
  String get customersSortNameAsc;

  /// Hint text inside the search box at the top of the customer list.
  ///
  /// In en, this message translates to:
  /// **'Name or phone number'**
  String get customersSearchHint;

  /// Tooltip of the sort button next to the search box on the customer list.
  ///
  /// In en, this message translates to:
  /// **'Sort customers'**
  String get customersSortTooltip;

  /// Button on the customer list that removes the active search and credit filters.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get customersClearFilter;

  /// Button to retry loading customers or customer bills after a failure.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get customersTryAgain;

  /// Button at the end of the customer list that loads the next page of customers.
  ///
  /// In en, this message translates to:
  /// **'Load more customers'**
  String get customersLoadMore;

  /// Heading shown when a search or filter on the customer list finds nobody.
  ///
  /// In en, this message translates to:
  /// **'No matching customers'**
  String get customersEmptyFilteredTitle;

  /// Heading shown on the customer list when the store has no customers.
  ///
  /// In en, this message translates to:
  /// **'No customers yet'**
  String get customersEmptyTitle;

  /// Explanation shown when a search or filter on the customer list finds nobody.
  ///
  /// In en, this message translates to:
  /// **'Try a different name or phone number, or clear the filters to see every customer.'**
  String get customersEmptyFilteredBody;

  /// Explanation shown on the customer list when the store has no customers yet.
  ///
  /// In en, this message translates to:
  /// **'Customers you record at checkout will appear here, highest credit first.'**
  String get customersEmptyBody;

  /// Button on the empty customer list that removes the active search and credit filters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get customersClearFilters;

  /// Caption under the amount on a customer card: the amount this customer still owes (credit means sales paid later).
  ///
  /// In en, this message translates to:
  /// **'Outstanding credit'**
  String get customersOutstandingCredit;

  /// Caption on a customer card when the customer owes nothing.
  ///
  /// In en, this message translates to:
  /// **'No credit due'**
  String get customersNoCreditDue;

  /// Number of this customer's bills that are not fully paid yet. Shown on a customer card.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 open bill} other{{count} open bills}}'**
  String customersOpenBills(int count);

  /// Text on a customer card when the customer has never bought anything.
  ///
  /// In en, this message translates to:
  /// **'No purchases yet'**
  String get customersNoPurchasesYet;

  /// Text on a customer card with the date of the customer's most recent purchase.
  ///
  /// In en, this message translates to:
  /// **'Last purchase {date}'**
  String customersLastPurchase(String date);

  /// Screen reader text on a customer card: the amount the customer still owes.
  ///
  /// In en, this message translates to:
  /// **'{amount} outstanding'**
  String customersCardOutstandingSemantic(String amount);

  /// Screen reader text on a customer card: the part of the credit that is past its due date.
  ///
  /// In en, this message translates to:
  /// **'{amount} overdue'**
  String customersCardOverdueSemantic(String amount);

  /// Warning badge on a customer card showing the overdue credit amount when one bill is overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue {amount}'**
  String customersOverdueBadge(String amount);

  /// Warning badge on a customer card showing the overdue credit amount and the number of overdue bills (always two or more).
  ///
  /// In en, this message translates to:
  /// **'Overdue {amount} · {count} bills'**
  String customersOverdueBadgeBills(String amount, int count);

  /// App bar title of the customer details screen while the customer's name is not known yet.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get customersDetailsTitle;

  /// Error on the customer details screen when the customer does not exist.
  ///
  /// In en, this message translates to:
  /// **'This customer could not be found.'**
  String get customersNotFound;

  /// Section heading on the customer details screen above the list of this customer's bills.
  ///
  /// In en, this message translates to:
  /// **'Bill history'**
  String get customersBillHistory;

  /// Button at the end of a customer's bill list that loads older bills.
  ///
  /// In en, this message translates to:
  /// **'Load older bills'**
  String get customersLoadOlderBills;

  /// Label above the total amount a customer owes on the customer details screen.
  ///
  /// In en, this message translates to:
  /// **'Total outstanding credit'**
  String get customersTotalOutstanding;

  /// Label on the customer details screen for credit that is not due yet.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get customersUpcoming;

  /// Text on the customer details screen when this customer has no overdue bills.
  ///
  /// In en, this message translates to:
  /// **'No overdue bills'**
  String get customersNoOverdueBills;

  /// Text on the customer details screen when this customer has no bills falling due later.
  ///
  /// In en, this message translates to:
  /// **'No upcoming bills'**
  String get customersNoUpcomingBills;

  /// Number of this customer's bills that are past their due date. Shown on the customer details screen.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 overdue bill} other{{count} overdue bills}}'**
  String customersOverdueBillCount(int count);

  /// Number of this customer's bills that are not due yet. Shown on the customer details screen.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 upcoming bill} other{{count} upcoming bills}}'**
  String customersUpcomingBillCount(int count);

  /// Heading on the customer details screen when this customer has no bills.
  ///
  /// In en, this message translates to:
  /// **'No bills yet'**
  String get customersNoBillsTitle;

  /// Explanation on the customer details screen when this customer has no bills.
  ///
  /// In en, this message translates to:
  /// **'Bills you complete for this customer will appear here, newest first.'**
  String get customersNoBillsBody;

  /// Title of the Billing card on the home screen. Opens the screen where the user scans items and makes a bill.
  ///
  /// In en, this message translates to:
  /// **'Billing'**
  String get homeBillingTitle;

  /// Subtitle of the Billing card on the home screen.
  ///
  /// In en, this message translates to:
  /// **'Scan items and create a bill'**
  String get homeBillingDescription;

  /// Title of the card on the home screen that opens the list of past bills.
  ///
  /// In en, this message translates to:
  /// **'Bills'**
  String get homeBillsTitle;

  /// Subtitle of the Bills card on the home screen.
  ///
  /// In en, this message translates to:
  /// **'Past bills and payments'**
  String get homeBillsDescription;

  /// Title of the card on the home screen that opens the customer list.
  ///
  /// In en, this message translates to:
  /// **'Customers'**
  String get homeCustomersTitle;

  /// Subtitle of the Customers card on the home screen. Credit means sales paid later (udhaar).
  ///
  /// In en, this message translates to:
  /// **'Credit balances and history'**
  String get homeCustomersDescription;

  /// Title of the card on the home screen that opens the product inventory.
  ///
  /// In en, this message translates to:
  /// **'Inventory'**
  String get homeInventoryTitle;

  /// Subtitle of the Inventory card on the home screen. Stock means quantity on hand.
  ///
  /// In en, this message translates to:
  /// **'Products and stock'**
  String get homeInventoryDescription;

  /// Title of the card on the home screen that opens store staff management.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get homeStaffTitle;

  /// Subtitle of the Staff card on the home screen.
  ///
  /// In en, this message translates to:
  /// **'Manage store access'**
  String get homeStaffDescription;

  /// Screen reader label for the round profile button at the top right of the home screen.
  ///
  /// In en, this message translates to:
  /// **'Open profile'**
  String get homeOpenProfile;

  /// Screen reader label of a home screen card, reading the card title followed by its subtitle.
  ///
  /// In en, this message translates to:
  /// **'{title}. {description}'**
  String homeCardSemanticLabel(String description, String title);

  /// Heading shown on the home screen when the user's role gives access to no sections.
  ///
  /// In en, this message translates to:
  /// **'No workspaces available'**
  String get homeNoWorkspaces;

  /// Explanation under the no-workspaces heading on the home screen.
  ///
  /// In en, this message translates to:
  /// **'Ask the store owner to update your access.'**
  String get homeNoWorkspacesHint;

  /// Heading shown over the scanner area when the camera permission was denied.
  ///
  /// In en, this message translates to:
  /// **'Camera permission is off'**
  String get scannerFailurePermissionTitle;

  /// Instruction under the camera-permission-off heading on the scanner. Barcode is a product code.
  ///
  /// In en, this message translates to:
  /// **'Allow camera access in Settings to scan barcodes.'**
  String get scannerFailurePermissionMessage;

  /// Button on the scanner that opens the phone's app settings so the user can allow the camera.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get scannerFailurePermissionAction;

  /// Heading shown over the scanner area when the camera failed to start again after the app was paused.
  ///
  /// In en, this message translates to:
  /// **'Camera did not restart'**
  String get scannerFailureRestartTitle;

  /// Instruction under the camera-did-not-restart heading on the scanner.
  ///
  /// In en, this message translates to:
  /// **'Close other apps using the camera, then try again.'**
  String get scannerFailureRestartMessage;

  /// Heading shown over the scanner area when the camera cannot be used.
  ///
  /// In en, this message translates to:
  /// **'Camera is unavailable'**
  String get scannerFailureUnavailableTitle;

  /// Instruction under the camera-unavailable heading on the scanner.
  ///
  /// In en, this message translates to:
  /// **'Check that the camera is not in use, then try again.'**
  String get scannerFailureUnavailableMessage;

  /// Button on the scanner to retry starting the camera.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get scannerTryAgain;

  /// Text shown over a black background while the system asks for camera permission.
  ///
  /// In en, this message translates to:
  /// **'Requesting camera permission…'**
  String get scannerRequestingPermission;

  /// Text shown over a black background while the camera is starting.
  ///
  /// In en, this message translates to:
  /// **'Starting camera…'**
  String get scannerStartingCamera;

  /// Heading of the scanner error panel when the user denied camera permission.
  ///
  /// In en, this message translates to:
  /// **'Camera permission denied'**
  String get scannerPermissionDeniedTitle;

  /// Instruction in the scanner error panel when camera permission was denied.
  ///
  /// In en, this message translates to:
  /// **'Allow camera access in system settings, then return and try again.'**
  String get scannerPermissionDeniedMessage;

  /// Heading of the scanner error panel when the camera cannot be used.
  ///
  /// In en, this message translates to:
  /// **'Camera unavailable'**
  String get scannerUnavailableTitle;

  /// Instruction in the scanner error panel when the camera cannot be used.
  ///
  /// In en, this message translates to:
  /// **'Check that another app is not using the camera, then try again.'**
  String get scannerUnavailableMessage;

  /// Heading of the camera disclosure shown before the app asks for camera permission.
  ///
  /// In en, this message translates to:
  /// **'Camera access'**
  String get scannerDisclosureTitle;

  /// Required privacy disclosure shown before the camera permission prompt. Must stay accurate: barcode scanning is on-device; a cropped product image may be sent securely when the user taps Suggest and on-device matching is unavailable; the image is not saved to the catalog. Suggest is the button name for product suggestions.
  ///
  /// In en, this message translates to:
  /// **'This app uses your camera to scan barcodes and product labels. Barcode scanning happens on your device. When you tap Suggest and on-device matching is unavailable, a cropped product image may be sent securely to your store service to find matches. The image is not added to your product catalog.'**
  String get scannerDisclosureCopy;

  /// Heading shown in place of the scanner after the user chose Not now on the camera disclosure.
  ///
  /// In en, this message translates to:
  /// **'Camera is off'**
  String get scannerDisclosureDeclinedTitle;

  /// Text shown after the user declined the camera disclosure, explaining they can turn the camera on later.
  ///
  /// In en, this message translates to:
  /// **'You can turn the camera on whenever you want to scan.'**
  String get scannerDisclosureDeclinedMessage;

  /// Button on the camera disclosure that declines for now.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get scannerDisclosureNotNow;

  /// Button on the camera disclosure that accepts and lets the app ask for camera permission.
  ///
  /// In en, this message translates to:
  /// **'Allow camera'**
  String get scannerDisclosureAllow;

  /// Button shown after the user declined the camera disclosure, to show the disclosure again and enable the camera.
  ///
  /// In en, this message translates to:
  /// **'Turn on camera'**
  String get scannerDisclosureTurnOn;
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
