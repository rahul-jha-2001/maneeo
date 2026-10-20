// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Oriya (`or`).
class AppLocalizationsOr extends AppLocalizations {
  AppLocalizationsOr([String locale = 'or']) : super(locale);

  @override
  String billingBillNumber(int number) {
    return 'ବିଲ୍ #$number';
  }

  @override
  String billingBillNewOrdinal(int ordinal) {
    return 'ନୂଆ ବିଲ୍ $ordinal';
  }

  @override
  String get billingBillDraft => 'ଅସମ୍ପୂର୍ଣ୍ଣ ବିଲ୍';

  @override
  String billingFlashlightFailed(String error) {
    return 'ଫ୍ଲାସଲାଇଟ୍ ଚାଲୁ ବା ବନ୍ଦ କରାଯାଇପାରିଲା ନାହିଁ: $error';
  }

  @override
  String get billingMenuMoreOptions => 'ଅଧିକ ବିକଳ୍ପ';

  @override
  String get billingMenuRenameBill => 'ବିଲ୍‌ର ନାମ ବଦଳାନ୍ତୁ';

  @override
  String get billingMenuCancelBill => 'ବିଲ୍ ବାତିଲ୍ କରନ୍ତୁ';

  @override
  String get billingMenuInventory => 'ଇନଭେଣ୍ଟୋରୀ';

  @override
  String get billingMenuUsers => 'କର୍ମଚାରୀ';

  @override
  String get billingMenuSwitchStore => 'ଦୋକାନ ବଦଳାନ୍ତୁ';

  @override
  String get billingMenuSignOut => 'ସାଇନ୍ ଆଉଟ୍';

  @override
  String get billingLastAdded => 'ଶେଷରେ ଯୋଡ଼ାଗଲା: ';

  @override
  String get billingCouldNotAddItem => 'ସେହି ଆଇଟମ୍ ଯୋଡ଼ାଗଲା ନାହିଁ';

  @override
  String billingScanningInto(String bill) {
    return '$bill ରେ ସ୍କାନ୍ ହେଉଛି';
  }

  @override
  String get billingNoActiveBills => 'କୌଣସି ଚାଲୁ ବିଲ୍ ନାହିଁ';

  @override
  String get billingStartBill => 'ବିଲ୍ ଆରମ୍ଭ କରନ୍ତୁ';

  @override
  String get billingProductNotFound => 'ପ୍ରଡକ୍ଟ ମିଳିଲା ନାହିଁ';

  @override
  String get billingCatalogSuggestion => 'କାଟାଲଗ୍ ସୁପାରିଶ';

  @override
  String get billingNoActiveSellingOptions =>
      'ଏହି ପ୍ରଡକ୍ଟର ବିକ୍ରି କରିବାର କୌଣସି ଉପାୟ ସକ୍ରିୟ ନାହିଁ';

  @override
  String get billingInvalidSellingOption => 'ବିକ୍ରି କରିବାର ଉପାୟ ଠିକ୍ ନୁହେଁ';

  @override
  String get billingProductUnavailable => 'ଏହି ପ୍ରଡକ୍ଟ ଆଉ ଉପଲବ୍ଧ ନାହିଁ';

  @override
  String get billingProductInactiveLine =>
      'ଏହି ପ୍ରଡକ୍ଟ ବର୍ତ୍ତମାନ ନିଷ୍କ୍ରିୟ ଅଛି। ଏହି ଧାଡ଼ି ବଦଳାଇବାକୁ ଏହାକୁ ଇନଭେଣ୍ଟୋରୀରୁ ପୁଣି ସକ୍ରିୟ କରନ୍ତୁ।';

  @override
  String get billingBillNameLabel => 'ବିଲ୍‌ର ନାମ';

  @override
  String get billingBillNameHint => 'ଯେପରି କାଉଣ୍ଟର 2, ଟେବୁଲ୍ 5';

  @override
  String get billingCancel => 'ବାତିଲ୍ କରନ୍ତୁ';

  @override
  String get billingSave => 'ସେଭ୍ କରନ୍ତୁ';

  @override
  String get billingCancelBillTitle => 'ବିଲ୍ ବାତିଲ୍ କରିବେ?';

  @override
  String billingCancelBillBody(String bill, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ଆଇଟମ୍',
    );
    return 'ଆପଣ ନିଶ୍ଚିତ କି $bill ($_temp0) ବାତିଲ୍ କରିବେ? ଏହାକୁ ଫେରାଇ ହେବ ନାହିଁ।';
  }

  @override
  String get billingKeepBill => 'ବିଲ୍ ରଖନ୍ତୁ';

  @override
  String billingBillCancelled(String bill) {
    return '$bill ବାତିଲ୍ ହୋଇଗଲା';
  }

  @override
  String get billingStoreDataLoadFailed => 'ଦୋକାନର ଡାଟା ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।';

  @override
  String get billingRetry => 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get billingOpenSettingsFailed =>
      'ସେଟିଂସ୍ ଖୋଲିପାରିଲା ନାହିଁ। ସେଟିଂସ୍ ଖୋଲି କ୍ୟାମେରା ଅନୁମତି ଦିଅନ୍ତୁ।';

  @override
  String get billingCameraStartFailed =>
      'କ୍ୟାମେରା ଚାଲୁ ହୋଇପାରିଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get billingStatusLookingUp => 'ପ୍ରଡକ୍ଟ ଖୋଜାଯାଉଛି…';

  @override
  String get billingStatusAdding => 'ବିଲ୍‌ରେ ଯୋଡ଼ାଯାଉଛି…';

  @override
  String get billingStatusAdded => 'ଆଇଟମ୍ ଯୋଡ଼ାଗଲା';

  @override
  String get billingStatusRejected => 'ଆଇଟମ୍ ଯୋଡ଼ାଗଲା ନାହିଁ';

  @override
  String get billingStatusNeedsQuantity => 'ପରିମାଣ ବାଛନ୍ତୁ';

  @override
  String get billingStatusNotFound => 'ବାରକୋଡ୍ ମିଳିଲା ନାହିଁ';

  @override
  String get billingStatusSwitching => 'ବିଲ୍ ବଦଳାଯାଉଛି…';

  @override
  String get billingStatusPaused => 'ସ୍କାନର୍ ବିରତ ଅଛି';

  @override
  String get billingStatusCameraUnavailable => 'କ୍ୟାମେରା ଉପଲବ୍ଧ ନାହିଁ';

  @override
  String get billingStatusPointCamera => 'କ୍ୟାମେରାକୁ ବାରକୋଡ୍ ଆଡ଼କୁ ଧରନ୍ତୁ';

  @override
  String get billingStatusReady => 'ସ୍କାନର୍ ପ୍ରସ୍ତୁତ';

  @override
  String get billingStatusReviewMode => 'ସ୍କାନର୍ ବିରତ · ବିଲ୍ ଯାଞ୍ଚ ମୋଡ୍';

  @override
  String get billingStatusReviewAnnounce => 'ସ୍କାନର୍ ବିରତ। ବିଲ୍ ଯାଞ୍ଚ ମୋଡ୍';

  @override
  String get billingSuggestProducts => 'ପ୍ରଡକ୍ଟ ସୁପାରିଶ କରନ୍ତୁ';

  @override
  String billingScanningPausedFor(String bill) {
    return '$bill ପାଇଁ ସ୍କାନିଂ ବିରତ ଅଛି';
  }

  @override
  String get billingResumeScanning => 'ସ୍କାନିଂ ପୁଣି ଆରମ୍ଭ କରନ୍ତୁ';

  @override
  String get billingReviewBill => 'ବିଲ୍ ଦେଖନ୍ତୁ';

  @override
  String get billingBack => 'ପଛକୁ';

  @override
  String get billingFlashOff => 'ଫ୍ଲାସ୍ ବନ୍ଦ କରନ୍ତୁ';

  @override
  String get billingFlashOn => 'ଫ୍ଲାସ୍ ଚାଲୁ କରନ୍ତୁ';

  @override
  String billingItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ଆଇଟମ୍',
    );
    return '$_temp0';
  }

  @override
  String billingBillTitleNamed(String name, String bill) {
    return '$name ($bill)';
  }

  @override
  String billingCancelNamedTitle(String bill) {
    return '$bill ବାତିଲ୍ କରିବେ?';
  }

  @override
  String billingCancelNamedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ଆଇଟମ୍',
    );
    return 'ଏହି ବିଲ୍‌ରେ $_temp0 ଅଛି। ବାତିଲ୍ କଲେ ଏହି ବିଲ୍‌ର ସମସ୍ତ ଆଇଟମ୍ ହଟିଯିବ।';
  }

  @override
  String get billingTitle => 'ବିଲିଂ';

  @override
  String get billingScannerPaneSemantic => 'ବିଲିଂ ସ୍କାନର୍';

  @override
  String billingAllBillsCount(int count) {
    return 'ସମସ୍ତ ($count)';
  }

  @override
  String get billingNewBill => 'ନୂଆ ବିଲ୍';

  @override
  String billingOpenBillsTitle(int count) {
    return 'ଖୋଲା ବିଲ୍ ($count)';
  }

  @override
  String get billingOpenBillsSubtitle =>
      'ବିଲ୍ ବଦଳାଇବାକୁ ଗୋଟିଏ ବିଲ୍ ବାଛନ୍ତୁ ବା ନୂଆ ତିଆରି କରନ୍ତୁ';

  @override
  String get billingLoadMoreBills => 'ଅଧିକ ବିଲ୍ ଦେଖାନ୍ତୁ';

  @override
  String get billingCreateNewBill => 'ନୂଆ ବିଲ୍ ତିଆରି କରନ୍ତୁ';

  @override
  String get billingDismissSuggestions => 'ସୁପାରିଶ ହଟାନ୍ତୁ';

  @override
  String get billingDrawerBackToScanning => 'ସ୍କାନିଂକୁ ଫେରନ୍ତୁ';

  @override
  String billingDrawerReviewSemantic(String bill, int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ଆଇଟମ୍',
    );
    return 'ବିଲ୍ $bill ଦେଖନ୍ତୁ, $_temp0, ମୋଟ $total';
  }

  @override
  String billingDrawerCollapseSemantic(String bill) {
    return 'ବିଲ୍ $bill ବନ୍ଦ କରନ୍ତୁ ଏବଂ ସ୍କାନର୍ ପୁଣି ଚାଲୁ କରନ୍ତୁ';
  }

  @override
  String get billingSearchItem => 'ଆଇଟମ୍ ଖୋଜନ୍ତୁ';

  @override
  String billingReviewAndPay(String amount) {
    return 'ଦେଖନ୍ତୁ ଏବଂ ଦେୟ ଦିଅନ୍ତୁ · $amount';
  }

  @override
  String get billingDraftNeedsAttention =>
      'ଅସମ୍ପୂର୍ଣ୍ଣ ବିଲ୍ ଉପରେ ଧ୍ୟାନ ଦେବା ଦରକାର';

  @override
  String get billingCartEmpty => 'କାର୍ଟ ଖାଲି ଅଛି';

  @override
  String get billingCartEmptyHint =>
      'ବାରକୋଡ୍ ସ୍କାନ୍ କରନ୍ତୁ ବା ତଳେ “ଆଇଟମ୍ ଖୋଜନ୍ତୁ” ଦ୍ୱାରା ପ୍ରଡକ୍ଟ ଯୋଡ଼ନ୍ତୁ';

  @override
  String get billingShortOnStock => 'ଷ୍ଟକ୍ କମ୍ ଅଛି';

  @override
  String billingStockShortage(String required, String available) {
    return 'ଏହି ଆଇଟମ୍ ପାଇଁ $required ଦରକାର; କେବଳ $available ଉପଲବ୍ଧ';
  }

  @override
  String billingLineMeasuredDetail(String quantity, String price) {
    return '$price ହିସାବରେ $quantity';
  }

  @override
  String billingLinePackDetail(String packs, String stock) {
    return '$packs · ଷ୍ଟକ୍‌ରୁ $stock ଲାଗିବ';
  }

  @override
  String billingPricePerPack(String price, String label) {
    return '$price ପ୍ରତି $label';
  }

  @override
  String billingPricePerQuantity(String price, String quantity) {
    return '$price ପ୍ରତି $quantity';
  }

  @override
  String get billingSearchProductsLabel => 'ପ୍ରଡକ୍ଟ ଖୋଜନ୍ତୁ';

  @override
  String get billingSearchNoProducts => 'ଇନଭେଣ୍ଟୋରୀରେ କୌଣସି ପ୍ରଡକ୍ଟ ନାହିଁ';

  @override
  String billingSearchNoMatch(String query) {
    return '“$query” ସହ ମେଳ ଖାଉଥିବା କୌଣସି ପ୍ରଡକ୍ଟ ନାହିଁ';
  }

  @override
  String billingSearchStockLine(int stock, String price) {
    return 'ଷ୍ଟକ୍: $stock • $price';
  }

  @override
  String get billingUnknownNotInShop => 'ଏହା ଏପର୍ଯ୍ୟନ୍ତ ଏହି ଦୋକାନରେ ନାହିଁ';

  @override
  String get billingUnknownTitle => 'ଅଜଣା ବାରକୋଡ୍';

  @override
  String billingUnknownBarcodeLine(String barcode) {
    return 'ବାରକୋଡ୍: $barcode';
  }

  @override
  String get billingUnknownCatalogBadge =>
      'କାଟାଲଗ୍ ସୁପାରିଶ · ଦୋକାନର ଡାଟା ନୁହେଁ';

  @override
  String billingUnknownBrand(String brand) {
    return 'ବ୍ରାଣ୍ଡ: $brand';
  }

  @override
  String billingUnknownSource(String source) {
    return 'ଉତ୍ସ: $source';
  }

  @override
  String billingUnknownConfidence(String level) {
    return 'ଭରସା: $level';
  }

  @override
  String get billingConfidenceHigh => 'ଅଧିକ';

  @override
  String get billingConfidenceMedium => 'ମଧ୍ୟମ';

  @override
  String get billingConfidenceLow => 'କମ୍';

  @override
  String billingUnknownVerified(String date) {
    return 'ଯାଞ୍ଚ ହୋଇଛି: $date';
  }

  @override
  String get billingUnknownNotLinked =>
      'ଏହି ବାରକୋଡ୍ ଆପଣଙ୍କ କାଟାଲଗ୍‌ର କୌଣସି ପ୍ରଡକ୍ଟ ସହ ଯୋଡ଼ାଯାଇନାହିଁ।';

  @override
  String billingUnknownAddSuggested(String name) {
    return '“$name” ଯୋଡ଼ନ୍ତୁ';
  }

  @override
  String get billingUnknownCreateProduct => 'ନୂଆ ପ୍ରଡକ୍ଟ ତିଆରି କରନ୍ତୁ';

  @override
  String get billingUnknownAssignProduct => 'ବିଦ୍ୟମାନ ପ୍ରଡକ୍ଟ ସହ ଯୋଡ଼ନ୍ତୁ';

  @override
  String get billingUnknownAskOwnerMessage =>
      'ଦୟାକରି ଦୋକାନ ମାଲିକଙ୍କୁ କୁହନ୍ତୁ ଏହି ପ୍ରଡକ୍ଟକୁ ଇନଭେଣ୍ଟୋରୀରେ ଯୋଡ଼ିବାକୁ।';

  @override
  String get billingUnknownAskOwner => 'ମାଲିକଙ୍କୁ ପ୍ରଡକ୍ଟ ଯୋଡ଼ିବାକୁ କୁହନ୍ତୁ';

  @override
  String get billingUnknownSearchItem => 'ଆଇଟମ୍ ଖୋଜନ୍ତୁ';

  @override
  String get billingUnknownScanAgain => 'ପୁଣି ସ୍କାନ୍ କରନ୍ତୁ';

  @override
  String get billingSyncNeedsAttention => 'ଧ୍ୟାନ ଦେବା ଦରକାର';

  @override
  String get billingSyncSavingLocally => 'ଫୋନ୍‌ରେ ସେଭ୍ ହେଉଛି';

  @override
  String get billingSyncOffline => 'ଅଫଲାଇନ୍';

  @override
  String get billingSyncWaiting => 'ସିଙ୍କ୍ ହେବାକୁ ଅପେକ୍ଷା';

  @override
  String get billingSyncSynced => 'ସିଙ୍କ୍ ହୋଇଗଲା';

  @override
  String get billingSyncCheckoutHint =>
      'ଦେୟ ପୂର୍ବରୁ ଏହି ବିଲ୍ ସିଙ୍କ୍ କରିବାକୁ ଇଣ୍ଟରନେଟ୍‌ରେ ଯୋଡ଼ିହୁଅନ୍ତୁ';

  @override
  String get billingSyncReconnectHint =>
      'ସମ୍ପାଦନା ଜାରି ରଖିବାକୁ ପୁଣି ଇଣ୍ଟରନେଟ୍‌ରେ ଯୋଡ଼ିହୁଅନ୍ତୁ';

  @override
  String get billingSyncRetry => 'ସିଙ୍କ୍ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get billingQtyNoActiveOption =>
      'ଏହି ପ୍ରଡକ୍ଟର ବିକ୍ରି କରିବାର କୌଣସି ଉପାୟ ସକ୍ରିୟ ନାହିଁ';

  @override
  String billingQtyHeaderEditBill(int number) {
    return 'ଧାଡ଼ି ବଦଳାଯାଉଛି · ବିଲ୍ #$number';
  }

  @override
  String get billingQtyHeaderEdit => 'ଧାଡ଼ି ବଦଳାଯାଉଛି';

  @override
  String billingQtyHeaderAddBill(int number) {
    return 'ବିଲ୍ #$number ରେ ଯୋଡ଼ାଯାଉଛି';
  }

  @override
  String get billingQtyHeaderAdd => 'ବିଲ୍‌ରେ ଯୋଡ଼ାଯାଉଛି';

  @override
  String billingQtyCurrentStock(String quantity) {
    return 'ବର୍ତ୍ତମାନର ଷ୍ଟକ୍: $quantity';
  }

  @override
  String get billingQtySellingOption => 'ବିକ୍ରି କରିବାର ଉପାୟ';

  @override
  String billingQtyUnitPrice(String price) {
    return 'ଏକକ ମୂଲ୍ୟ: $price';
  }

  @override
  String billingQtyOnlyAvailable(String quantity) {
    return 'କେବଳ $quantity ଉପଲବ୍ଧ';
  }

  @override
  String billingQtyUses(String quantity, String projected) {
    return 'ବର୍ତ୍ତମାନର ଷ୍ଟକ୍‌ରୁ $quantity ଲାଗିବ · ଚେକ୍‌ଆଉଟ୍ ପରେ ବଳିବ: $projected';
  }

  @override
  String get billingQtyCalculatedTotal => 'ଏହି ଧାଡ଼ିର ମୋଟ:';

  @override
  String billingQtyUpdateLineTotal(String total) {
    return 'ଧାଡ଼ି ଅପଡେଟ୍ କରନ୍ତୁ · $total';
  }

  @override
  String get billingQtyUpdateLine => 'ଧାଡ଼ି ଅପଡେଟ୍ କରନ୍ତୁ';

  @override
  String billingQtyAddTotalToBillNumber(String total, int number) {
    return '$total ବିଲ୍ #$number ରେ ଯୋଡ଼ନ୍ତୁ';
  }

  @override
  String billingQtyAddToBillNumber(int number) {
    return 'ବିଲ୍ #$number ରେ ଯୋଡ଼ନ୍ତୁ';
  }

  @override
  String billingQtyAddTotalToBill(String total) {
    return '$total ବିଲ୍‌ରେ ଯୋଡ଼ନ୍ତୁ';
  }

  @override
  String get billingQtyAddToBill => 'ବିଲ୍‌ରେ ଯୋଡ଼ନ୍ତୁ';

  @override
  String get billingQtyCustom => 'ନିଜର ପରିମାଣ';

  @override
  String billingQtyInputLabel(String unit) {
    return 'ପରିମାଣ ($unit)';
  }

  @override
  String get billingQtyErrorPositive => 'ଶୂନ୍ୟଠାରୁ ଅଧିକ ପରିମାଣ ଲେଖନ୍ତୁ';

  @override
  String get billingQtyErrorTooSmall => 'ପରିମାଣ ସବୁଠୁ ଛୋଟ ଏକକଠାରୁ କମ୍';

  @override
  String billingCheckoutBillTitle(String bill, String name) {
    return '$bill • $name';
  }

  @override
  String billingCheckoutSummary(int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ଆଇଟମ୍',
    );
    return '$_temp0 • $total';
  }

  @override
  String get billingCheckoutNetworkUnavailable =>
      'ନେଟୱର୍କ ଉପଲବ୍ଧ ନାହିଁ। ଦୟାକରି ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get billingPayCash => 'ନଗଦ';

  @override
  String get billingPayCashHint => 'ନଗଦ ନିଅନ୍ତୁ ଏବଂ ଠିକ୍ ଫେରତ ରାଶି ଗଣନା କରନ୍ତୁ';

  @override
  String get billingPayUpi => 'UPI QR';

  @override
  String get billingPayUpiHint => 'ଗ୍ରାହକଙ୍କ ସ୍କାନ୍ ପାଇଁ QR କୋଡ୍ ଦେଖାନ୍ତୁ';

  @override
  String get billingPayUpiSetupRequired => 'UPI ସେଟ୍ କରିବା ଦରକାର';

  @override
  String get billingPayUpiSetUp => 'ସେଟ୍ କରନ୍ତୁ';

  @override
  String get billingPayUpiAskOwner => 'ମାଲିକଙ୍କୁ ସେଟ୍ କରିବାକୁ କୁହନ୍ତୁ';

  @override
  String get billingPayCredit => 'ଉଧାର';

  @override
  String get billingPayCreditHint => 'ଗ୍ରାହକଙ୍କ ଖାତାରେ ବାକି ଲେଖନ୍ତୁ';

  @override
  String get billingCashTotalDue => 'ବିଲ୍‌ର ମୋଟ ରାଶି:';

  @override
  String get billingCashReceivedLabel => 'ମିଳିଥିବା ନଗଦ ରାଶି (₹)';

  @override
  String get billingCashTooLow => 'ରାଶି ବିଲ୍‌ର ମୋଟଠାରୁ କମ୍ ହୋଇପାରିବ ନାହିଁ';

  @override
  String billingCashExact(String amount) {
    return 'ଠିକ୍ $amount';
  }

  @override
  String get billingCashChangeToReturn => 'ଫେରାଇବାକୁ ଥିବା ରାଶି:';

  @override
  String get billingCashShortfall => 'କମ୍ ପଡ଼ୁଥିବା ରାଶି:';

  @override
  String get billingCashChange => 'ଫେରତ ରାଶି:';

  @override
  String billingCashExactChange(String amount) {
    return '$amount (ଠିକ୍)';
  }

  @override
  String get billingProcessing => 'ପ୍ରକ୍ରିୟା ଚାଲିଛି…';

  @override
  String get billingCompleteCashPayment => 'ନଗଦ ଦେୟ ସମ୍ପୂର୍ଣ୍ଣ କରନ୍ତୁ';

  @override
  String get billingUpiAmountDue => 'ଦେୟ ରାଶି';

  @override
  String get billingUpiQrSemantic => 'ଗ୍ରାହକଙ୍କ ଦେୟ ପାଇଁ UPI QR କୋଡ୍';

  @override
  String billingUpiReference(String reference) {
    return 'ରେଫରେନ୍ସ: $reference';
  }

  @override
  String get billingUpiWaiting => 'ଗ୍ରାହକଙ୍କ ଦେୟର ଅପେକ୍ଷା…';

  @override
  String get billingUpiVerify =>
      'ନିଶ୍ଚିତ କରିବା ପୂର୍ବରୁ ଆପଣଙ୍କ UPI ଆପ୍ ବା ସାଉଣ୍ଡବକ୍ସରେ ପଇସା ଆସିବା ସୂଚନା ଦେଖିନିଅନ୍ତୁ।';

  @override
  String get billingUpiConfirming => 'ନିଶ୍ଚିତ କରାଯାଉଛି…';

  @override
  String billingUpiReceived(String amount) {
    return 'ମୁଁ $amount ପାଇଲି';
  }

  @override
  String get billingCreditAmount => 'ଉଧାର ରାଶି:';

  @override
  String get billingCreditPhoneLabel => 'ଗ୍ରାହକଙ୍କ ମୋବାଇଲ୍ ନମ୍ବର';

  @override
  String get billingCreditPhoneHint => '10 ଅଙ୍କର ମୋବାଇଲ୍ ନମ୍ବର';

  @override
  String billingCreditExistingCustomer(String name) {
    return 'ପୁରୁଣା ଗ୍ରାହକ: $name';
  }

  @override
  String get billingCreditNameLabel => 'ଗ୍ରାହକଙ୍କ ନାମ';

  @override
  String get billingCreditNameHint => 'ଗ୍ରାହକଙ୍କ ନାମ ଲେଖନ୍ତୁ';

  @override
  String get billingCreditDueLabel => 'ଦେୟ ଦେବାର ସମ୍ଭାବ୍ୟ ତାରିଖ (ଇଚ୍ଛାଧୀନ)';

  @override
  String get billingCreditDueSelect => 'ତାରିଖ ବାଛନ୍ତୁ';

  @override
  String get billingCreditNoteLabel => 'ନୋଟ୍ (ଇଚ୍ଛାଧୀନ)';

  @override
  String get billingCreditNoteHint => 'ଯେପରି ଦରମା ଦିନ ଦେବାକୁ କହିଛନ୍ତି';

  @override
  String get billingSaving => 'ସେଭ୍ ହେଉଛି…';

  @override
  String billingSaveAsCredit(String amount) {
    return '$amount ଉଧାରରେ ସେଭ୍ କରନ୍ତୁ';
  }

  @override
  String get billingSuccessCreditRecorded => 'ଉଧାର ଲେଖାହୋଇଗଲା';

  @override
  String billingSuccessCreditDetail(String amount, String name) {
    return '$name ଙ୍କ ଉପରେ $amount ବାକି';
  }

  @override
  String get billingSuccessPaymentReceived => 'ଦେୟ ମିଳିଗଲା';

  @override
  String billingSuccessUpiDetail(String amount) {
    return 'UPI ଦ୍ୱାରା $amount ମିଳିଲା';
  }

  @override
  String billingSuccessReturn(String amount) {
    return '$amount ଫେରାନ୍ତୁ';
  }

  @override
  String billingSuccessCashDetail(String total, String cash) {
    return '$total ର ବିଲ୍, $cash ନଗଦ ଦିଆଗଲା';
  }

  @override
  String get billingSuccessExactCash => 'ଠିକ୍ ନଗଦ ରାଶି ମିଳିଲା';

  @override
  String billingSuccessPaidInFull(String amount) {
    return '$amount ପୂରା ଦିଆଗଲା';
  }

  @override
  String get billingSuccessPaymentSuccessful => 'ଦେୟ ସଫଳ ହେଲା';

  @override
  String billingSuccessSettled(String amount) {
    return '$amount ର ହିସାବ ସମାପ୍ତ';
  }

  @override
  String billingSuccessBillSummary(String bill, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ଆଇଟମ୍',
    );
    return '$bill • $_temp0';
  }

  @override
  String get billingSuccessDoneNext => 'ହୋଇଗଲା — ପରବର୍ତ୍ତୀ ବିଲ୍';

  @override
  String get billingClose => 'ବନ୍ଦ କରନ୍ତୁ';

  @override
  String get billingUpiSetupTitle => 'ଦୋକାନର UPI ସେଟଅପ୍';

  @override
  String get billingUpiSetupIntro =>
      'ଗ୍ରାହକଙ୍କ ଦେୟ ପାଇଁ QR କୋଡ୍ ତିଆରି କରିବାକୁ ଆପଣଙ୍କ ଦୋକାନର UPI ID ଏବଂ ନାମ ଲେଖନ୍ତୁ।';

  @override
  String get billingUpiIdLabel => 'UPI ID (VPA)';

  @override
  String get billingUpiIdHint => 'ଯେପରି store@icici ବା mobile@upi';

  @override
  String get billingUpiPayeeLabel => 'ଦୋକାନ / ଗ୍ରହୀତାଙ୍କ ନାମ';

  @override
  String get billingUpiPayeeHint => 'ଯେପରି ଶର୍ମା ସୁପରମାର୍କେଟ୍';

  @override
  String get billingUpiSave => 'UPI ସେଟିଂସ୍ ସେଭ୍ କରନ୍ତୁ';

  @override
  String get billingUpiIdRequired => 'UPI ID ଲେଖିବା ଆବଶ୍ୟକ';

  @override
  String get billingUpiPayeeRequired => 'ଗ୍ରହୀତାଙ୍କ ନାମ ଲେଖିବା ଆବଶ୍ୟକ';

  @override
  String get billingUpiProfileReloaded =>
      'ଦେୟ ବିବରଣୀ ଅନ୍ୟ ସ୍ଥାନରେ ବଦଳାଯାଇଥିଲା। ନୂଆ ବିବରଣୀ ଲୋଡ୍ ହୋଇଗଲା।';

  @override
  String get billingUpiProfileConflict =>
      'ବିବରଣୀରେ ଦ୍ୱନ୍ଦ୍ୱ ହୋଇଛି। ଦୟାକରି ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get billingStatusDraftBadge => 'ଅସମ୍ପୂର୍ଣ୍ଣ';

  @override
  String get billingStatusCompletedBadge => 'ସମ୍ପୂର୍ଣ୍ଣ ହେଲା';

  @override
  String get billingStatusCancelledBadge => 'ବାତିଲ୍';

  @override
  String get billingMethodCash => 'ନଗଦ';

  @override
  String get billingMethodUpi => 'UPI';

  @override
  String get billingMethodCredit => 'ଉଧାର';

  @override
  String billingHistoryOutstanding(String amount) {
    return '$amount ବାକି';
  }

  @override
  String get billingHistorySearchHint => 'ବିଲ୍ ନମ୍ବର, ନାମ ବା ଫୋନ୍';

  @override
  String get billingHistoryFilters => 'ଫିଲ୍ଟର';

  @override
  String billingHistoryStatusChip(String status) {
    return 'ସ୍ଥିତି: $status';
  }

  @override
  String billingHistoryMethodChip(String method) {
    return 'ଉପାୟ: $method';
  }

  @override
  String billingHistoryDatesChip(String range) {
    return 'ତାରିଖ: $range';
  }

  @override
  String get billingHistoryClear => 'ହଟାନ୍ତୁ';

  @override
  String get billingTryAgain => 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get billingLoadOlderBills => 'ପୁରୁଣା ବିଲ୍ ଦେଖାନ୍ତୁ';

  @override
  String get billingHistoryEmptyFilteredTitle => 'ମେଳ ଖାଉଥିବା କୌଣସି ବିଲ୍ ନାହିଁ';

  @override
  String get billingHistoryEmptyTitle => 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ବିଲ୍ ନାହିଁ';

  @override
  String get billingHistoryEmptyFilteredBody =>
      'ଅନ୍ୟ ଏକ ବିଲ୍ ନମ୍ବର, ନାମ, ଫୋନ୍ ନମ୍ବର ବା ତାରିଖ ସୀମା ଚେଷ୍ଟା କରନ୍ତୁ, ବା ସମସ୍ତ ବିଲ୍ ଦେଖିବାକୁ ଫିଲ୍ଟର ହଟାନ୍ତୁ।';

  @override
  String get billingHistoryEmptyBody =>
      'କାଉଣ୍ଟରରେ ଆପଣ ଯେଉଁ ବିଲ୍ ସମ୍ପୂର୍ଣ୍ଣ କରିବେ ତାହା ଏଠାରେ ଦେଖାଯିବ, ସବୁଠୁ ନୂଆ ଆଗରେ।';

  @override
  String get billingHistoryClearFilters => 'ଫିଲ୍ଟର ହଟାନ୍ତୁ';

  @override
  String get billingHistoryBillStatus => 'ବିଲ୍‌ର ସ୍ଥିତି';

  @override
  String get billingHistoryAll => 'ସମସ୍ତ';

  @override
  String get billingHistoryPaymentMethod => 'ଦେୟ ଦେବାର ଉପାୟ';

  @override
  String get billingHistoryDateRange => 'ତାରିଖ ସୀମା';

  @override
  String get billingHistoryClearDates => 'ତାରିଖ ହଟାନ୍ତୁ';

  @override
  String get billingHistoryDone => 'ହୋଇଗଲା';

  @override
  String get billingHistoryAnyDate => 'ଯେକୌଣସି ତାରିଖ';

  @override
  String billingHistoryRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String billingHistoryFrom(String date) {
    return '$date ରୁ';
  }

  @override
  String billingHistoryUntil(String date) {
    return '$date ପର୍ଯ୍ୟନ୍ତ';
  }

  @override
  String get billingDetailsTitle => 'ବିଲ୍';

  @override
  String get billingDetailsNotFound => 'ଏହି ବିଲ୍ ମିଳିଲା ନାହିଁ।';

  @override
  String get billingDetailsLoadFailed => 'ଏହି ବିଲ୍ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।';

  @override
  String get billingDetailsCustomer => 'ଗ୍ରାହକ';

  @override
  String get billingDetailsName => 'ନାମ';

  @override
  String get billingDetailsPhone => 'ଫୋନ୍';

  @override
  String get billingDetailsTotalDue => 'ମୋଟ ଦେୟ';

  @override
  String get billingDetailsCreated => 'ତିଆରି ହୋଇଥିଲା';

  @override
  String get billingDetailsCompleted => 'ସମ୍ପୂର୍ଣ୍ଣ ହୋଇଥିଲା';

  @override
  String get billingDetailsMethod => 'ଉପାୟ';

  @override
  String get billingDetailsTendered => 'ଦିଆଯାଇଥିବା ନଗଦ ରାଶି';

  @override
  String get billingDetailsChange => 'ଫେରାଇଥିବା ରାଶି';

  @override
  String get billingDetailsReference => 'ରେଫରେନ୍ସ';

  @override
  String get billingDetailsDueDate => 'ଦେୟ ତାରିଖ';

  @override
  String get billingDetailsNote => 'ନୋଟ୍';

  @override
  String get billingDetailsPayment => 'ଦେୟ';

  @override
  String get billingDetailsItems => 'ଆଇଟମ୍';

  @override
  String billingDetailsItemsCount(int count) {
    return 'ଆଇଟମ୍ ($count)';
  }

  @override
  String get billingDetailsNoItems => 'ଏହି ବିଲ୍‌ରେ କୌଣସି ଆଇଟମ୍ ନାହିଁ।';

  @override
  String get billingSettlementPaid => 'ଦେୟ ଦିଆଯାଇଛି';

  @override
  String get billingSettlementOutstanding => 'ବାକି';

  @override
  String networkActionFailedApprove(String name) {
    return '$name ପାଇଁ ଅନୁମୋଦନ କରାଯାଇପାରିଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ରିଫ୍ରେସ୍ କରି ଦେଖନ୍ତୁ ଏହା ହୋଇଛି କି ନାହିଁ।';
  }

  @override
  String networkActionFailedReject(String name) {
    return '$name ପାଇଁ ଅସ୍ୱୀକାର କରାଯାଇପାରିଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ରିଫ୍ରେସ୍ କରି ଦେଖନ୍ତୁ ଏହା ହୋଇଛି କି ନାହିଁ।';
  }

  @override
  String networkActionFailedUpdateRoles(String name) {
    return '$name ପାଇଁ ଭୂମିକା ବଦଳାଯାଇପାରିଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ରିଫ୍ରେସ୍ କରି ଦେଖନ୍ତୁ ଏହା ହୋଇଛି କି ନାହିଁ।';
  }

  @override
  String networkActionFailedSuspend(String name) {
    return '$name ପାଇଁ ନିଲମ୍ବନ କରାଯାଇପାରିଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ରିଫ୍ରେସ୍ କରି ଦେଖନ୍ତୁ ଏହା ହୋଇଛି କି ନାହିଁ।';
  }

  @override
  String networkActionFailedReactivate(String name) {
    return '$name ପାଇଁ ପୁନଃସକ୍ରିୟ କରାଯାଇପାରିଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ରିଫ୍ରେସ୍ କରି ଦେଖନ୍ତୁ ଏହା ହୋଇଛି କି ନାହିଁ।';
  }

  @override
  String get inactiveProductsLoadFailed =>
      'ନିଷ୍କ୍ରିୟ ପ୍ରଡକ୍ଟ ଲୋଡ୍ ହେଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get tryAgain => 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get inactiveProductsEmpty =>
      'କୌଣସି ନିଷ୍କ୍ରିୟ ପ୍ରଡକ୍ଟ ନାହିଁ। ଆପଣ ଯେଉଁ ପ୍ରଡକ୍ଟକୁ ନିଷ୍କ୍ରିୟ କରିବେ, ସେଗୁଡ଼ିକ ଏଠାରେ ଦେଖାଯିବ, ଯାହାଦ୍ୱାରା ଆପଣ ସେଗୁଡ଼ିକୁ ପୁଣି ସକ୍ରିୟ କରିପାରିବେ।';

  @override
  String get errNetworkUnavailable =>
      'ସର୍ଭର ସହ ସଂଯୋଗ ହେଉନାହିଁ। ଆପଣଙ୍କ ଇଣ୍ଟରନେଟ୍ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get errServerUnavailable =>
      'ସର୍ଭର ବର୍ତ୍ତମାନ ଉପଲବ୍ଧ ନାହିଁ। କିଛି ମିନିଟ୍ ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get errUnexpectedServer =>
      'ଆମ ପକ୍ଷରୁ କିଛି ଭୁଲ ହୋଇଯାଇଛି। କିଛି ମିନିଟ୍ ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get errAuthRequired =>
      'ଆପଣଙ୍କ ସେସନ୍ ଶେଷ ହୋଇଯାଇଛି। ଜାରି ରଖିବାକୁ ପୁଣି ସାଇନ୍ ଇନ୍ କରନ୍ତୁ।';

  @override
  String get errStoreAccessDenied => 'ଏହି ଦୋକାନକୁ ଆପଣଙ୍କର ପ୍ରବେଶ ଅଧିକାର ନାହିଁ।';

  @override
  String get errPermissionDenied =>
      'ଏହା କରିବାକୁ ଆପଣଙ୍କର ଅନୁମତି ନାହିଁ। ଦୋକାନ ମାଲିକଙ୍କୁ ପଚାରନ୍ତୁ।';

  @override
  String get errInvalidJoinCode =>
      'ଏହି ଜଏନ୍ କୋଡ୍‌ ସହ କୌଣସି ଦୋକାନ ମେଳ ଖାଉନାହିଁ। ଦୋକାନ ମାଲିକଙ୍କ ସହ କୋଡ୍ ଯାଞ୍ଚ କରନ୍ତୁ।';

  @override
  String get errAlreadyStoreMember => 'ଆପଣ ଆଗରୁ ଏହି ଦୋକାନର ସଦସ୍ୟ ଅଟନ୍ତି।';

  @override
  String get errAccessRequestPending =>
      'ଏହି ଦୋକାନରେ ଯୋଗ ଦେବା ପାଇଁ ଆପଣଙ୍କ ଅନୁରୋଧ ଆଗରୁ ମାଲିକଙ୍କ ଅପେକ୍ଷାରେ ଅଛି।';

  @override
  String get errAccessRequestDecided =>
      'ଏହି ଅନୁରୋଧ ଆଗରୁ ଅନୁମୋଦିତ କିମ୍ବା ଅସ୍ୱୀକୃତ ହୋଇସାରିଛି। ଅତ୍ୟାଧୁନିକ ଦେଖିବାକୁ ରିଫ୍ରେସ୍ କରନ୍ତୁ।';

  @override
  String get errOwnerMembershipImmutable =>
      'ଦୋକାନ ମାଲିକଙ୍କୁ ବଦଳାଯାଇପାରିବ ନାହିଁ କିମ୍ବା ନିଲମ୍ବିତ କରାଯାଇପାରିବ ନାହିଁ।';

  @override
  String get errDisplayNameRequired =>
      'ପ୍ରୋଫାଇଲ୍ ସମ୍ପୂର୍ଣ୍ଣ କରିବାକୁ ଆପଣଙ୍କ ନାମ ଲେଖନ୍ତୁ।';

  @override
  String get errRoleRequired => 'ଅତି କମରେ ଗୋଟିଏ ଭୂମିକା ବାଛନ୍ତୁ।';

  @override
  String get errInvalidRole =>
      'ଏହି ଭୂମିକା ଠିକ୍ ନୁହେଁ। ତାଲିକାରୁ ଗୋଟିଏ ଭୂମିକା ବାଛନ୍ତୁ।';

  @override
  String get errPhoneNumberConflict => 'ଏହି ଫୋନ୍ ନମ୍ବର ଅନ୍ୟ ଏକ ଖାତାର ଅଟେ।';

  @override
  String get errVersionConflict =>
      'ଏହାକୁ ଅନ୍ୟ କେହି ବଦଳାଇ ଦେଇଛନ୍ତି। ଅତ୍ୟାଧୁନିକ ଦେଖିବାକୁ ରିଫ୍ରେସ୍ କରନ୍ତୁ, ତା’ପରେ ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get errIdempotencyConflict =>
      'ଏହି କାମ ଆଗରୁ ଚାଲିଛି କିମ୍ବା ସରିଛି। ଯାଞ୍ଚ କରିବାକୁ ରିଫ୍ରେସ୍ କରନ୍ତୁ।';

  @override
  String get errEmptyBill => 'ଚେକ୍‌ଆଉଟ୍ ପୂର୍ବରୁ ଅତି କମରେ ଗୋଟିଏ ଆଇଟମ୍ ଯୋଡ଼ନ୍ତୁ।';

  @override
  String get errCashTooLow => 'ପାଇଥିବା ନଗଦ ରାଶି ମୋଟ ଦେୟ ରାଶିଠାରୁ କମ୍।';

  @override
  String get errUpiNotConfigured =>
      'UPI ଦ୍ୱାରା ଦେୟ ନେବା ପୂର୍ବରୁ ଦୋକାନର UPI ବିବରଣୀ ସେଟ୍ କରନ୍ତୁ।';

  @override
  String get errBillNotDraft => 'ଏହି ବିଲ୍ ସରିସାରିଛି ଏବଂ ବଦଳାଯାଇପାରିବ ନାହିଁ।';

  @override
  String get errCustomerPhoneConflict =>
      'ଏହି ଫୋନ୍ ନମ୍ବର ଅନ୍ୟ ଜଣେ ଗ୍ରାହକଙ୍କ ପାଖରେ ଆଗରୁ ଅଛି।';

  @override
  String get errInvalidCreditDueDate => 'ଆଜି କିମ୍ବା ତା’ପରର ଦେୟ ତାରିଖ ବାଛନ୍ତୁ।';

  @override
  String get errCustomerNotFound => 'ଏହି ଗ୍ରାହକ ମିଳିଲେ ନାହିଁ।';

  @override
  String get errInvalidFixedQuantity =>
      'ଏହି ଆଇଟମ୍ କେବଳ ପୂରା ପ୍ୟାକ୍‌ରେ ବିକ୍ରି ହୁଏ। ଏକ ପୂର୍ଣ୍ଣ ସଂଖ୍ୟା ଲେଖନ୍ତୁ।';

  @override
  String get errProductInactive =>
      'ଏହି ପ୍ରଡକ୍ଟ ନିଷ୍କ୍ରିୟ ଅଛି। ବିକ୍ରି କରିବାକୁ ଏହାକୁ ପୁଣି ସକ୍ରିୟ କରନ୍ତୁ।';

  @override
  String get errSellingOptionInactive =>
      'ବିକ୍ରି କରିବାର ଏହି ଉପାୟ ନିଷ୍କ୍ରିୟ ଅଛି। ଅନ୍ୟଟି ବାଛନ୍ତୁ କିମ୍ବା ଏହାକୁ ପୁଣି ସକ୍ରିୟ କରନ୍ତୁ।';

  @override
  String get errDuplicateBarcode =>
      'ଏହି ବାରକୋଡ୍ ଆଗରୁ ଅନ୍ୟ ଏକ ପ୍ରଡକ୍ଟରେ ବ୍ୟବହୃତ ହୋଇଛି।';

  @override
  String get errBaseUnitLocked =>
      'ପ୍ରଡକ୍ଟର ଷ୍ଟକ୍ ଇତିହାସ ହୋଇଯିବା ପରେ ଗଣତି ଏକକ ବଦଳାଯାଇପାରିବ ନାହିଁ।';

  @override
  String get errProductNotDeletable =>
      'ଏହି ପ୍ରଡକ୍ଟର ଇତିହାସ ଅଛି, ତେଣୁ ଏହାକୁ ହଟାଯାଇପାରିବ ନାହିଁ। ଏହା ବଦଳରେ ଏହାକୁ ନିଷ୍କ୍ରିୟ କରନ୍ତୁ।';

  @override
  String get errDraftNotSynchronized =>
      'ଦେୟ ନେବା ପୂର୍ବରୁ ଏହି ବିଲ୍ ସିଙ୍କ୍ କରିବାକୁ ଇଣ୍ଟରନେଟ୍‌ରେ ଯୋଡ଼ିହୁଅନ୍ତୁ।';

  @override
  String get errDraftOtherDevice =>
      'ଏହି ବିଲ୍‌ରେ ଅନ୍ୟ ଏକ ଡିଭାଇସ୍ କାମ କରୁଛି। ଦେୟ ପୂର୍ବରୁ ଏହାକୁ ଏହି ଡିଭାଇସ୍‌କୁ ନିଅନ୍ତୁ।';

  @override
  String get errDraftOtherUser => 'ଏହି ବିଲ୍‌ରେ ଅନ୍ୟ ଜଣେ ବ୍ୟକ୍ତି କାମ କରୁଛନ୍ତି।';

  @override
  String get errUnknown => 'କିଛି ଭୁଲ ହୋଇଗଲା। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get languageTitle => 'ଭାଷା';

  @override
  String get languageDeviceDefault => 'ଫୋନ୍‌ର ଭାଷା';

  @override
  String get languageComingSoon => 'ଶୀଘ୍ର ଆସୁଛି';

  @override
  String get languageChangeTooltip => 'ଭାଷା ବଦଳାନ୍ତୁ';

  @override
  String get customersCreditAll => 'ସମସ୍ତ';

  @override
  String get customersCreditHasCredit => 'ଉଧାର ବାକି ଅଛି';

  @override
  String get customersCreditOverdue => 'ସମୟସୀମା ପାର';

  @override
  String get customersSortHighestCredit => 'ସବୁଠୁ ଅଧିକ ଉଧାର';

  @override
  String get customersSortRecentPurchase => 'ସାମ୍ପ୍ରତିକ କିଣାକିଣି';

  @override
  String get customersSortNewest => 'ସବୁଠୁ ନୂଆ ଗ୍ରାହକ';

  @override
  String get customersSortNameAsc => 'ନାମ (A–Z)';

  @override
  String get customersSearchHint => 'ନାମ ବା ଫୋନ୍ ନମ୍ବର';

  @override
  String get customersSortTooltip => 'ଗ୍ରାହକଙ୍କୁ କ୍ରମରେ ସଜାନ୍ତୁ';

  @override
  String get customersClearFilter => 'ହଟାନ୍ତୁ';

  @override
  String get customersTryAgain => 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get customersLoadMore => 'ଅଧିକ ଗ୍ରାହକ ଦେଖାନ୍ତୁ';

  @override
  String get customersEmptyFilteredTitle => 'ମେଳ ଖାଉଥିବା କୌଣସି ଗ୍ରାହକ ନାହିଁ';

  @override
  String get customersEmptyTitle => 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ଗ୍ରାହକ ନାହିଁ';

  @override
  String get customersEmptyFilteredBody =>
      'ଅନ୍ୟ ଏକ ନାମ ବା ଫୋନ୍ ନମ୍ବର ଚେଷ୍ଟା କରନ୍ତୁ, ବା ସମସ୍ତ ଗ୍ରାହକଙ୍କୁ ଦେଖିବାକୁ ଫିଲ୍ଟର ହଟାନ୍ତୁ।';

  @override
  String get customersEmptyBody =>
      'ଚେକ୍‌ଆଉଟ୍‌ରେ ଆପଣ ଯେଉଁ ଗ୍ରାହକଙ୍କୁ ଯୋଡ଼ିବେ ସେମାନେ ଏଠାରେ ଦେଖାଯିବେ, ସବୁଠୁ ଅଧିକ ଉଧାର ଥିବା ଗ୍ରାହକ ଆଗରେ।';

  @override
  String get customersClearFilters => 'ଫିଲ୍ଟର ହଟାନ୍ତୁ';

  @override
  String get customersOutstandingCredit => 'ବାକି ଉଧାର';

  @override
  String get customersNoCreditDue => 'କୌଣସି ଉଧାର ବାକି ନାହିଁ';

  @override
  String customersOpenBills(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ବାକି ବିଲ୍',
    );
    return '$_temp0';
  }

  @override
  String get customersNoPurchasesYet => 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି କିଣାକିଣି ନାହିଁ';

  @override
  String customersLastPurchase(String date) {
    return 'ଶେଷ କିଣାକିଣି $date';
  }

  @override
  String customersCardOutstandingSemantic(String amount) {
    return '$amount ବାକି';
  }

  @override
  String customersCardOverdueSemantic(String amount) {
    return '$amount ର ସମୟସୀମା ପାର';
  }

  @override
  String customersOverdueBadge(String amount) {
    return 'ସମୟସୀମା ପାର $amount';
  }

  @override
  String customersOverdueBadgeBills(String amount, int count) {
    return 'ସମୟସୀମା ପାର $amount · $countଟି ବିଲ୍';
  }

  @override
  String get customersDetailsTitle => 'ଗ୍ରାହକ';

  @override
  String get customersNotFound => 'ଏହି ଗ୍ରାହକ ମିଳିଲେ ନାହିଁ।';

  @override
  String get customersBillHistory => 'ବିଲ୍‌ର ଇତିହାସ';

  @override
  String get customersLoadOlderBills => 'ପୁରୁଣା ବିଲ୍ ଦେଖାନ୍ତୁ';

  @override
  String get customersTotalOutstanding => 'ମୋଟ ବାକି ଉଧାର';

  @override
  String get customersUpcoming => 'ଆଗାମୀ';

  @override
  String get customersNoOverdueBills => 'କୌଣସି ବିଲ୍ ସମୟସୀମା ପାର ନାହିଁ';

  @override
  String get customersNoUpcomingBills => 'କୌଣସି ଆଗାମୀ ବିଲ୍ ନାହିଁ';

  @override
  String customersOverdueBillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ବିଲ୍ ସମୟସୀମା ପାର',
    );
    return '$_temp0';
  }

  @override
  String customersUpcomingBillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countଟି ଆଗାମୀ ବିଲ୍',
    );
    return '$_temp0';
  }

  @override
  String get customersNoBillsTitle => 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ବିଲ୍ ନାହିଁ';

  @override
  String get customersNoBillsBody =>
      'ଏହି ଗ୍ରାହକଙ୍କ ପାଇଁ ଆପଣ ଯେଉଁ ବିଲ୍ ସମ୍ପୂର୍ଣ୍ଣ କରିବେ ତାହା ଏଠାରେ ଦେଖାଯିବ, ସବୁଠୁ ନୂଆ ଆଗରେ।';

  @override
  String get homeBillingTitle => 'ବିଲିଂ';

  @override
  String get homeBillingDescription =>
      'ଆଇଟମ୍ ସ୍କାନ୍ କରନ୍ତୁ ଏବଂ ବିଲ୍ ତିଆରି କରନ୍ତୁ';

  @override
  String get homeBillsTitle => 'ବିଲ୍';

  @override
  String get homeBillsDescription => 'ପୁରୁଣା ବିଲ୍ ଏବଂ ପେମେଣ୍ଟ';

  @override
  String get homeCustomersTitle => 'ଗ୍ରାହକ';

  @override
  String get homeCustomersDescription => 'ଉଧାର ବାକି ଏବଂ ଇତିହାସ';

  @override
  String get homeInventoryTitle => 'ଇନଭେଣ୍ଟୋରୀ';

  @override
  String get homeInventoryDescription => 'ପ୍ରଡକ୍ଟ ଏବଂ ଷ୍ଟକ୍';

  @override
  String get homeStaffTitle => 'କର୍ମଚାରୀ';

  @override
  String get homeStaffDescription => 'ଦୋକାନର ଆକ୍ସେସ୍ ସମ୍ଭାଳନ୍ତୁ';

  @override
  String get homeOpenProfile => 'ପ୍ରୋଫାଇଲ୍ ଖୋଲନ୍ତୁ';

  @override
  String homeCardSemanticLabel(String description, String title) {
    return '$title। $description';
  }

  @override
  String get homeNoWorkspaces => 'କୌଣସି ବିଭାଗ ଉପଲବ୍ଧ ନାହିଁ';

  @override
  String get homeNoWorkspacesHint =>
      'ଆପଣଙ୍କ ଆକ୍ସେସ୍ ବଦଳାଇବାକୁ ଦୋକାନ ମାଲିକଙ୍କୁ କୁହନ୍ତୁ।';

  @override
  String get scannerFailurePermissionTitle => 'କ୍ୟାମେରା ଅନୁମତି ବନ୍ଦ ଅଛି';

  @override
  String get scannerFailurePermissionMessage =>
      'ବାରକୋଡ୍ ସ୍କାନ୍ କରିବାକୁ ସେଟିଂସରେ କ୍ୟାମେରା ଅନୁମତି ଦିଅନ୍ତୁ।';

  @override
  String get scannerFailurePermissionAction => 'ସେଟିଂସ୍ ଖୋଲନ୍ତୁ';

  @override
  String get scannerFailureRestartTitle => 'କ୍ୟାମେରା ପୁଣି ଚାଲୁ ହେଲା ନାହିଁ';

  @override
  String get scannerFailureRestartMessage =>
      'କ୍ୟାମେରା ବ୍ୟବହାର କରୁଥିବା ଅନ୍ୟ ଆପ୍ ବନ୍ଦ କରନ୍ତୁ, ତା’ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get scannerFailureUnavailableTitle => 'କ୍ୟାମେରା ଉପଲବ୍ଧ ନାହିଁ';

  @override
  String get scannerFailureUnavailableMessage =>
      'ଦେଖନ୍ତୁ କ୍ୟାମେରା ଅନ୍ୟ କାମରେ ବ୍ୟବହାର ହେଉନାହିଁ ତ, ତା’ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get scannerTryAgain => 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get scannerRequestingPermission => 'କ୍ୟାମେରା ଅନୁମତି ମାଗାଯାଉଛି…';

  @override
  String get scannerStartingCamera => 'କ୍ୟାମେରା ଚାଲୁ ହେଉଛି…';

  @override
  String get scannerPermissionDeniedTitle => 'କ୍ୟାମେରା ଅନୁମତି ଦିଆଯାଇନାହିଁ';

  @override
  String get scannerPermissionDeniedMessage =>
      'ଫୋନ୍‌ର ସେଟିଂସରେ କ୍ୟାମେରା ଅନୁମତି ଦିଅନ୍ତୁ, ତା’ପରେ ଫେରି ଆସି ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get scannerUnavailableTitle => 'କ୍ୟାମେରା ଉପଲବ୍ଧ ନାହିଁ';

  @override
  String get scannerUnavailableMessage =>
      'ଦେଖନ୍ତୁ ଅନ୍ୟ କୌଣସି ଆପ୍ କ୍ୟାମେରା ବ୍ୟବହାର କରୁନାହିଁ ତ, ତା’ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get scannerDisclosureTitle => 'କ୍ୟାମେରା ଆକ୍ସେସ୍';

  @override
  String get scannerDisclosureCopy =>
      'ଏହି ଆପ୍ ଆପଣଙ୍କ କ୍ୟାମେରା ଦ୍ୱାରା ବାରକୋଡ୍ ଏବଂ ପ୍ରଡକ୍ଟ ଲେବଲ୍ ସ୍କାନ୍ କରେ। ବାରକୋଡ୍ ସ୍କାନ୍ ଆପଣଙ୍କ ଫୋନ୍‌ରେ ହିଁ ହୁଏ। ଆପଣ “ସୁପାରିଶ” ଦବାଇଲେ ଏବଂ ଫୋନ୍‌ରେ ମେଳ ଖୋଜିବା ଉପଲବ୍ଧ ନଥିଲେ, ମେଳ ଖୋଜିବା ପାଇଁ ପ୍ରଡକ୍ଟର କଟା ଯାଇଥିବା ଫଟୋ ସୁରକ୍ଷିତ ଭାବେ ଆପଣଙ୍କ ଦୋକାନର ସର୍ଭରକୁ ପଠାଯାଇପାରେ। ସେହି ଫଟୋ ଆପଣଙ୍କ ପ୍ରଡକ୍ଟ କାଟାଲଗ୍‌ରେ ଯୋଡ଼ାଯାଏ ନାହିଁ।';

  @override
  String get scannerDisclosureDeclinedTitle => 'କ୍ୟାମେରା ବନ୍ଦ ଅଛି';

  @override
  String get scannerDisclosureDeclinedMessage =>
      'ଯେତେବେଳେ ସ୍କାନ୍ କରିବାକୁ ଚାହିଁବେ, ଆପଣ କ୍ୟାମେରା ଚାଲୁ କରିପାରିବେ।';

  @override
  String get scannerDisclosureNotNow => 'ଏବେ ନୁହେଁ';

  @override
  String get scannerDisclosureAllow => 'କ୍ୟାମେରା ଅନୁମତି ଦିଅନ୍ତୁ';

  @override
  String get scannerDisclosureTurnOn => 'କ୍ୟାମେରା ଚାଲୁ କରନ୍ତୁ';
}
