// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String billingBillNumber(int number) {
    return 'बिल #$number';
  }

  @override
  String billingBillNewOrdinal(int ordinal) {
    return 'नया बिल $ordinal';
  }

  @override
  String get billingBillDraft => 'अधूरा बिल';

  @override
  String billingFlashlightFailed(String error) {
    return 'फ़्लैशलाइट चालू या बंद नहीं हो सकी: $error';
  }

  @override
  String get billingMenuMoreOptions => 'और विकल्प';

  @override
  String get billingMenuRenameBill => 'बिल का नाम बदलें';

  @override
  String get billingMenuCancelBill => 'बिल रद्द करें';

  @override
  String get billingMenuInventory => 'इन्वेंटरी';

  @override
  String get billingMenuUsers => 'कर्मचारी';

  @override
  String get billingMenuSwitchStore => 'दुकान बदलें';

  @override
  String get billingMenuSignOut => 'साइन आउट';

  @override
  String get billingLastAdded => 'आख़िरी जोड़ा: ';

  @override
  String get billingCouldNotAddItem => 'वह आइटम जोड़ा नहीं जा सका';

  @override
  String billingScanningInto(String bill) {
    return '$bill में स्कैन हो रहा है';
  }

  @override
  String get billingNoActiveBills => 'कोई चालू बिल नहीं';

  @override
  String get billingStartBill => 'बिल शुरू करें';

  @override
  String get billingProductNotFound => 'प्रोडक्ट नहीं मिला';

  @override
  String get billingCatalogSuggestion => 'कैटलॉग का सुझाव';

  @override
  String get billingNoActiveSellingOptions =>
      'इस प्रोडक्ट का बेचने का कोई तरीक़ा चालू नहीं है';

  @override
  String get billingInvalidSellingOption => 'बेचने का तरीक़ा सही नहीं है';

  @override
  String get billingProductUnavailable => 'यह प्रोडक्ट अब उपलब्ध नहीं है';

  @override
  String get billingProductInactiveLine =>
      'यह प्रोडक्ट अभी निष्क्रिय है। इस लाइन को बदलने के लिए इसे इन्वेंटरी से दोबारा चालू करें।';

  @override
  String get billingBillNameLabel => 'बिल का नाम';

  @override
  String get billingBillNameHint => 'जैसे काउंटर 2, टेबल 5';

  @override
  String get billingCancel => 'रद्द करें';

  @override
  String get billingSave => 'सहेजें';

  @override
  String get billingCancelBillTitle => 'बिल रद्द करें?';

  @override
  String billingCancelBillBody(String bill, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count आइटम',
    );
    return 'क्या आप $bill ($_temp0) रद्द करना चाहते हैं? इसे वापस नहीं किया जा सकता।';
  }

  @override
  String get billingKeepBill => 'बिल रखें';

  @override
  String billingBillCancelled(String bill) {
    return '$bill रद्द हो गया';
  }

  @override
  String get billingStoreDataLoadFailed => 'दुकान का डेटा लोड नहीं हो सका।';

  @override
  String get billingRetry => 'दोबारा कोशिश करें';

  @override
  String get billingOpenSettingsFailed =>
      'सेटिंग्स नहीं खुल सकीं। सेटिंग्स खोलकर कैमरे की अनुमति दें।';

  @override
  String get billingCameraStartFailed =>
      'कैमरा चालू नहीं हो सका। फिर कोशिश करें।';

  @override
  String get billingStatusLookingUp => 'प्रोडक्ट ढूँढा जा रहा है…';

  @override
  String get billingStatusAdding => 'बिल में जोड़ा जा रहा है…';

  @override
  String get billingStatusAdded => 'आइटम जुड़ गया';

  @override
  String get billingStatusRejected => 'आइटम जोड़ा नहीं जा सका';

  @override
  String get billingStatusNeedsQuantity => 'मात्रा चुनें';

  @override
  String get billingStatusNotFound => 'बारकोड नहीं मिला';

  @override
  String get billingStatusSwitching => 'बिल बदला जा रहा है…';

  @override
  String get billingStatusPaused => 'स्कैनर रुका हुआ है';

  @override
  String get billingStatusCameraUnavailable => 'कैमरा उपलब्ध नहीं है';

  @override
  String get billingStatusPointCamera => 'कैमरा बारकोड की तरफ़ करें';

  @override
  String get billingStatusReady => 'स्कैनर तैयार है';

  @override
  String get billingStatusReviewMode => 'स्कैनर रुका है · बिल जाँच मोड';

  @override
  String get billingStatusReviewAnnounce => 'स्कैनर रुका है। बिल जाँच मोड';

  @override
  String get billingSuggestProducts => 'प्रोडक्ट सुझाएँ';

  @override
  String billingScanningPausedFor(String bill) {
    return '$bill के लिए स्कैनिंग रुकी है';
  }

  @override
  String get billingResumeScanning => 'स्कैनिंग फिर शुरू करें';

  @override
  String get billingReviewBill => 'बिल देखें';

  @override
  String get billingBack => 'वापस';

  @override
  String get billingFlashOff => 'फ़्लैश बंद करें';

  @override
  String get billingFlashOn => 'फ़्लैश चालू करें';

  @override
  String billingItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count आइटम',
    );
    return '$_temp0';
  }

  @override
  String billingBillTitleNamed(String name, String bill) {
    return '$name ($bill)';
  }

  @override
  String billingCancelNamedTitle(String bill) {
    return '$bill रद्द करें?';
  }

  @override
  String billingCancelNamedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count आइटम',
    );
    return 'इस बिल में $_temp0 हैं। रद्द करने पर इस बिल के सारे आइटम हट जाएँगे।';
  }

  @override
  String get billingTitle => 'बिलिंग';

  @override
  String get billingScannerPaneSemantic => 'बिलिंग स्कैनर';

  @override
  String billingAllBillsCount(int count) {
    return 'सभी ($count)';
  }

  @override
  String get billingNewBill => 'नया बिल';

  @override
  String billingOpenBillsTitle(int count) {
    return 'खुले बिल ($count)';
  }

  @override
  String get billingOpenBillsSubtitle =>
      'बिल बदलने के लिए कोई बिल चुनें या नया बनाएँ';

  @override
  String get billingLoadMoreBills => 'और बिल दिखाएँ';

  @override
  String get billingCreateNewBill => 'नया बिल बनाएँ';

  @override
  String get billingDismissSuggestions => 'सुझाव हटाएँ';

  @override
  String get billingDrawerBackToScanning => 'वापस स्कैनिंग पर';

  @override
  String billingDrawerReviewSemantic(String bill, int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count आइटम',
    );
    return 'बिल $bill देखें, $_temp0, कुल $total';
  }

  @override
  String billingDrawerCollapseSemantic(String bill) {
    return 'बिल $bill बंद करें और स्कैनर फिर चालू करें';
  }

  @override
  String get billingSearchItem => 'आइटम खोजें';

  @override
  String billingReviewAndPay(String amount) {
    return 'देखें और भुगतान करें · $amount';
  }

  @override
  String get billingDraftNeedsAttention => 'अधूरे बिल पर ध्यान देना ज़रूरी है';

  @override
  String get billingCartEmpty => 'कार्ट खाली है';

  @override
  String get billingCartEmptyHint =>
      'बारकोड स्कैन करें या नीचे “आइटम खोजें” से प्रोडक्ट जोड़ें';

  @override
  String get billingShortOnStock => 'स्टॉक कम है';

  @override
  String billingStockShortage(String required, String available) {
    return 'इन आइटम के लिए $required चाहिए; सिर्फ़ $available उपलब्ध है';
  }

  @override
  String billingLineMeasuredDetail(String quantity, String price) {
    return '$price के हिसाब से $quantity';
  }

  @override
  String billingLinePackDetail(String packs, String stock) {
    return '$packs · स्टॉक से $stock लगेगा';
  }

  @override
  String billingPricePerPack(String price, String label) {
    return '$price प्रति $label';
  }

  @override
  String billingPricePerQuantity(String price, String quantity) {
    return '$price प्रति $quantity';
  }

  @override
  String get billingSearchProductsLabel => 'प्रोडक्ट खोजें';

  @override
  String get billingSearchNoProducts => 'इन्वेंटरी में कोई प्रोडक्ट नहीं';

  @override
  String billingSearchNoMatch(String query) {
    return '“$query” से मेल खाता कोई प्रोडक्ट नहीं';
  }

  @override
  String billingSearchStockLine(int stock, String price) {
    return 'स्टॉक: $stock • $price';
  }

  @override
  String get billingUnknownNotInShop => 'यह अभी इस दुकान में नहीं है';

  @override
  String get billingUnknownTitle => 'अनजान बारकोड';

  @override
  String billingUnknownBarcodeLine(String barcode) {
    return 'बारकोड: $barcode';
  }

  @override
  String get billingUnknownCatalogBadge =>
      'कैटलॉग का सुझाव · दुकान का डेटा नहीं';

  @override
  String billingUnknownBrand(String brand) {
    return 'ब्रांड: $brand';
  }

  @override
  String billingUnknownSource(String source) {
    return 'स्रोत: $source';
  }

  @override
  String billingUnknownConfidence(String level) {
    return 'भरोसा: $level';
  }

  @override
  String get billingConfidenceHigh => 'ज़्यादा';

  @override
  String get billingConfidenceMedium => 'मध्यम';

  @override
  String get billingConfidenceLow => 'कम';

  @override
  String billingUnknownVerified(String date) {
    return 'जाँचा गया: $date';
  }

  @override
  String get billingUnknownNotLinked =>
      'यह बारकोड आपके कैटलॉग के किसी प्रोडक्ट से जुड़ा नहीं है।';

  @override
  String billingUnknownAddSuggested(String name) {
    return '“$name” जोड़ें';
  }

  @override
  String get billingUnknownCreateProduct => 'नया प्रोडक्ट बनाएँ';

  @override
  String get billingUnknownAssignProduct => 'मौजूदा प्रोडक्ट से जोड़ें';

  @override
  String get billingUnknownAskOwnerMessage =>
      'कृपया दुकान के मालिक से कहें कि यह प्रोडक्ट इन्वेंटरी में जोड़ दें।';

  @override
  String get billingUnknownAskOwner => 'मालिक से प्रोडक्ट जोड़ने को कहें';

  @override
  String get billingUnknownSearchItem => 'आइटम खोजें';

  @override
  String get billingUnknownScanAgain => 'फिर स्कैन करें';

  @override
  String get billingSyncNeedsAttention => 'ध्यान देना ज़रूरी है';

  @override
  String get billingSyncSavingLocally => 'फ़ोन में सेव हो रहा है';

  @override
  String get billingSyncOffline => 'ऑफ़लाइन';

  @override
  String get billingSyncWaiting => 'सिंक होने का इंतज़ार';

  @override
  String get billingSyncSynced => 'सिंक हो गया';

  @override
  String get billingSyncCheckoutHint =>
      'भुगतान से पहले इस बिल को सिंक करने के लिए इंटरनेट से जुड़ें';

  @override
  String get billingSyncReconnectHint =>
      'बदलाव जारी रखने के लिए दोबारा इंटरनेट से जुड़ें';

  @override
  String get billingSyncRetry => 'सिंक फिर आज़माएँ';

  @override
  String get billingQtyNoActiveOption =>
      'इस प्रोडक्ट का बेचने का कोई तरीक़ा चालू नहीं है';

  @override
  String billingQtyHeaderEditBill(int number) {
    return 'लाइन बदली जा रही है · बिल #$number';
  }

  @override
  String get billingQtyHeaderEdit => 'लाइन बदली जा रही है';

  @override
  String billingQtyHeaderAddBill(int number) {
    return 'बिल #$number में जोड़ रहे हैं';
  }

  @override
  String get billingQtyHeaderAdd => 'बिल में जोड़ रहे हैं';

  @override
  String billingQtyCurrentStock(String quantity) {
    return 'मौजूदा स्टॉक: $quantity';
  }

  @override
  String get billingQtySellingOption => 'बेचने का तरीक़ा';

  @override
  String billingQtyUnitPrice(String price) {
    return 'इकाई कीमत: $price';
  }

  @override
  String billingQtyOnlyAvailable(String quantity) {
    return 'सिर्फ़ $quantity उपलब्ध है';
  }

  @override
  String billingQtyUses(String quantity, String projected) {
    return 'मौजूदा स्टॉक से $quantity लगेगा · चेकआउट के बाद बचेगा: $projected';
  }

  @override
  String get billingQtyCalculatedTotal => 'इस लाइन का कुल:';

  @override
  String billingQtyUpdateLineTotal(String total) {
    return 'लाइन अपडेट करें · $total';
  }

  @override
  String get billingQtyUpdateLine => 'लाइन अपडेट करें';

  @override
  String billingQtyAddTotalToBillNumber(String total, int number) {
    return '$total बिल #$number में जोड़ें';
  }

  @override
  String billingQtyAddToBillNumber(int number) {
    return 'बिल #$number में जोड़ें';
  }

  @override
  String billingQtyAddTotalToBill(String total) {
    return '$total बिल में जोड़ें';
  }

  @override
  String get billingQtyAddToBill => 'बिल में जोड़ें';

  @override
  String get billingQtyCustom => 'अपनी मात्रा';

  @override
  String billingQtyInputLabel(String unit) {
    return 'मात्रा ($unit)';
  }

  @override
  String get billingQtyErrorPositive => 'शून्य से ज़्यादा मात्रा डालें';

  @override
  String get billingQtyErrorTooSmall => 'मात्रा सबसे छोटी इकाई से भी कम है';

  @override
  String billingCheckoutBillTitle(String bill, String name) {
    return '$bill • $name';
  }

  @override
  String billingCheckoutSummary(int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count आइटम',
    );
    return '$_temp0 • $total';
  }

  @override
  String get billingCheckoutNetworkUnavailable =>
      'नेटवर्क उपलब्ध नहीं है। कृपया फिर कोशिश करें।';

  @override
  String get billingPayCash => 'नकद';

  @override
  String get billingPayCashHint => 'नकद लें और सही बाक़ी रकम निकालें';

  @override
  String get billingPayUpi => 'UPI QR';

  @override
  String get billingPayUpiHint => 'ग्राहक के स्कैन के लिए QR कोड दिखाएँ';

  @override
  String get billingPayUpiSetupRequired => 'UPI सेट करना ज़रूरी है';

  @override
  String get billingPayUpiSetUp => 'सेट करें';

  @override
  String get billingPayUpiAskOwner => 'मालिक से सेट करने को कहें';

  @override
  String get billingPayCredit => 'उधार';

  @override
  String get billingPayCreditHint => 'ग्राहक के खाते में बकाया दर्ज करें';

  @override
  String get billingCashTotalDue => 'बिल की कुल रकम:';

  @override
  String get billingCashReceivedLabel => 'मिली नकद रकम (₹)';

  @override
  String get billingCashTooLow => 'रकम बिल के कुल से कम नहीं हो सकती';

  @override
  String billingCashExact(String amount) {
    return 'ठीक $amount';
  }

  @override
  String get billingCashChangeToReturn => 'वापस देने की रकम:';

  @override
  String get billingCashShortfall => 'कम पड़ रही रकम:';

  @override
  String get billingCashChange => 'बाक़ी रकम:';

  @override
  String billingCashExactChange(String amount) {
    return '$amount (बिल्कुल सही)';
  }

  @override
  String get billingProcessing => 'प्रोसेस हो रहा है…';

  @override
  String get billingCompleteCashPayment => 'नकद भुगतान पूरा करें';

  @override
  String get billingUpiAmountDue => 'देय रकम';

  @override
  String get billingUpiQrSemantic => 'ग्राहक के भुगतान के लिए UPI QR कोड';

  @override
  String billingUpiReference(String reference) {
    return 'रेफ़रेंस: $reference';
  }

  @override
  String get billingUpiWaiting => 'ग्राहक के भुगतान का इंतज़ार है…';

  @override
  String get billingUpiVerify =>
      'पक्का करने से पहले अपने UPI ऐप या साउंडबॉक्स में पैसे आने की सूचना देख लें।';

  @override
  String get billingUpiConfirming => 'पक्का किया जा रहा है…';

  @override
  String billingUpiReceived(String amount) {
    return 'मुझे $amount मिल गए';
  }

  @override
  String get billingCreditAmount => 'उधार की रकम:';

  @override
  String get billingCreditPhoneLabel => 'ग्राहक का मोबाइल नंबर';

  @override
  String get billingCreditPhoneHint => '10 अंकों का मोबाइल नंबर';

  @override
  String billingCreditExistingCustomer(String name) {
    return 'पुराना ग्राहक: $name';
  }

  @override
  String get billingCreditNameLabel => 'ग्राहक का नाम';

  @override
  String get billingCreditNameHint => 'ग्राहक का नाम लिखें';

  @override
  String get billingCreditDueLabel => 'भुगतान की संभावित तारीख़ (वैकल्पिक)';

  @override
  String get billingCreditDueSelect => 'तारीख़ चुनें';

  @override
  String get billingCreditNoteLabel => 'नोट (वैकल्पिक)';

  @override
  String get billingCreditNoteHint => 'जैसे तनख़्वाह के दिन देने का वादा किया';

  @override
  String get billingSaving => 'सेव हो रहा है…';

  @override
  String billingSaveAsCredit(String amount) {
    return '$amount उधार में सेव करें';
  }

  @override
  String get billingSuccessCreditRecorded => 'उधार दर्ज हो गया';

  @override
  String billingSuccessCreditDetail(String amount, String name) {
    return '$name पर $amount बाकी';
  }

  @override
  String get billingSuccessPaymentReceived => 'भुगतान मिल गया';

  @override
  String billingSuccessUpiDetail(String amount) {
    return 'UPI से $amount मिले';
  }

  @override
  String billingSuccessReturn(String amount) {
    return '$amount वापस दें';
  }

  @override
  String billingSuccessCashDetail(String total, String cash) {
    return '$total का बिल, $cash नकद दिए गए';
  }

  @override
  String get billingSuccessExactCash => 'ठीक नकद रकम मिली';

  @override
  String billingSuccessPaidInFull(String amount) {
    return '$amount पूरे चुका दिए गए';
  }

  @override
  String get billingSuccessPaymentSuccessful => 'भुगतान हो गया';

  @override
  String billingSuccessSettled(String amount) {
    return '$amount का हिसाब चुकता';
  }

  @override
  String billingSuccessBillSummary(String bill, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count आइटम',
    );
    return '$bill • $_temp0';
  }

  @override
  String get billingSuccessDoneNext => 'हो गया — अगला बिल';

  @override
  String get billingClose => 'बंद करें';

  @override
  String get billingUpiSetupTitle => 'दुकान का UPI सेटअप';

  @override
  String get billingUpiSetupIntro =>
      'ग्राहकों के भुगतान के लिए QR कोड बनाने हेतु अपनी दुकान की UPI ID और नाम डालें।';

  @override
  String get billingUpiIdLabel => 'UPI ID (VPA)';

  @override
  String get billingUpiIdHint => 'जैसे store@icici या mobile@upi';

  @override
  String get billingUpiPayeeLabel => 'दुकान / पाने वाले का नाम';

  @override
  String get billingUpiPayeeHint => 'जैसे शर्मा सुपरमार्केट';

  @override
  String get billingUpiSave => 'UPI सेटिंग्स सेव करें';

  @override
  String get billingUpiIdRequired => 'UPI ID डालना ज़रूरी है';

  @override
  String get billingUpiPayeeRequired => 'पाने वाले का नाम डालना ज़रूरी है';

  @override
  String get billingUpiProfileReloaded =>
      'भुगतान की जानकारी किसी और जगह बदली गई थी। नई जानकारी लोड कर दी गई है।';

  @override
  String get billingUpiProfileConflict =>
      'जानकारी में टकराव हुआ। कृपया फिर कोशिश करें।';

  @override
  String get billingStatusDraftBadge => 'अधूरा';

  @override
  String get billingStatusCompletedBadge => 'पूरा हुआ';

  @override
  String get billingStatusCancelledBadge => 'रद्द';

  @override
  String get billingMethodCash => 'नकद';

  @override
  String get billingMethodUpi => 'UPI';

  @override
  String get billingMethodCredit => 'उधार';

  @override
  String billingHistoryOutstanding(String amount) {
    return '$amount बाकी';
  }

  @override
  String get billingHistorySearchHint => 'बिल नंबर, नाम या फ़ोन';

  @override
  String get billingHistoryFilters => 'फ़िल्टर';

  @override
  String billingHistoryStatusChip(String status) {
    return 'स्थिति: $status';
  }

  @override
  String billingHistoryMethodChip(String method) {
    return 'तरीक़ा: $method';
  }

  @override
  String billingHistoryDatesChip(String range) {
    return 'तारीख़ें: $range';
  }

  @override
  String get billingHistoryClear => 'हटाएँ';

  @override
  String get billingTryAgain => 'फिर कोशिश करें';

  @override
  String get billingLoadOlderBills => 'पुराने बिल दिखाएँ';

  @override
  String get billingHistoryEmptyFilteredTitle => 'कोई मेल खाता बिल नहीं';

  @override
  String get billingHistoryEmptyTitle => 'अभी कोई बिल नहीं';

  @override
  String get billingHistoryEmptyFilteredBody =>
      'कोई दूसरा बिल नंबर, नाम, फ़ोन नंबर या तारीख़ की सीमा आज़माएँ, या सभी बिल देखने के लिए फ़िल्टर हटा दें।';

  @override
  String get billingHistoryEmptyBody =>
      'काउंटर पर आप जो बिल पूरे करेंगे वे यहाँ दिखेंगे, सबसे नया सबसे ऊपर।';

  @override
  String get billingHistoryClearFilters => 'फ़िल्टर हटाएँ';

  @override
  String get billingHistoryBillStatus => 'बिल की स्थिति';

  @override
  String get billingHistoryAll => 'सभी';

  @override
  String get billingHistoryPaymentMethod => 'भुगतान का तरीक़ा';

  @override
  String get billingHistoryDateRange => 'तारीख़ की सीमा';

  @override
  String get billingHistoryClearDates => 'तारीख़ें हटाएँ';

  @override
  String get billingHistoryDone => 'हो गया';

  @override
  String get billingHistoryAnyDate => 'कोई भी तारीख़';

  @override
  String billingHistoryRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String billingHistoryFrom(String date) {
    return '$date से';
  }

  @override
  String billingHistoryUntil(String date) {
    return '$date तक';
  }

  @override
  String get billingDetailsTitle => 'बिल';

  @override
  String get billingDetailsNotFound => 'यह बिल नहीं मिला।';

  @override
  String get billingDetailsLoadFailed => 'यह बिल लोड नहीं हो सका।';

  @override
  String get billingDetailsCustomer => 'ग्राहक';

  @override
  String get billingDetailsName => 'नाम';

  @override
  String get billingDetailsPhone => 'फ़ोन';

  @override
  String get billingDetailsTotalDue => 'कुल देय';

  @override
  String get billingDetailsCreated => 'बनाया गया';

  @override
  String get billingDetailsCompleted => 'पूरा हुआ';

  @override
  String get billingDetailsMethod => 'तरीक़ा';

  @override
  String get billingDetailsTendered => 'दी गई नकद रकम';

  @override
  String get billingDetailsChange => 'लौटाई गई रकम';

  @override
  String get billingDetailsReference => 'रेफ़रेंस';

  @override
  String get billingDetailsDueDate => 'देय तारीख़';

  @override
  String get billingDetailsNote => 'नोट';

  @override
  String get billingDetailsPayment => 'भुगतान';

  @override
  String get billingDetailsItems => 'आइटम';

  @override
  String billingDetailsItemsCount(int count) {
    return 'आइटम ($count)';
  }

  @override
  String get billingDetailsNoItems => 'इस बिल में कोई आइटम नहीं है।';

  @override
  String get billingSettlementPaid => 'चुका दिया';

  @override
  String get billingSettlementOutstanding => 'बाकी';

  @override
  String networkActionFailedApprove(String name) {
    return '$name को मंज़ूर नहीं किया जा सका। अपना कनेक्शन जाँचें और रिफ़्रेश करके देखें कि यह हो गया या नहीं।';
  }

  @override
  String networkActionFailedReject(String name) {
    return '$name को अस्वीकार नहीं किया जा सका। अपना कनेक्शन जाँचें और रिफ़्रेश करके देखें कि यह हो गया या नहीं।';
  }

  @override
  String networkActionFailedUpdateRoles(String name) {
    return '$name की भूमिकाएँ बदली नहीं जा सकीं। अपना कनेक्शन जाँचें और रिफ़्रेश करके देखें कि यह हो गया या नहीं।';
  }

  @override
  String networkActionFailedSuspend(String name) {
    return '$name को निलंबित नहीं किया जा सका। अपना कनेक्शन जाँचें और रिफ़्रेश करके देखें कि यह हो गया या नहीं।';
  }

  @override
  String networkActionFailedReactivate(String name) {
    return '$name को फिर से चालू नहीं किया जा सका। अपना कनेक्शन जाँचें और रिफ़्रेश करके देखें कि यह हो गया या नहीं।';
  }

  @override
  String get inactiveProductsLoadFailed =>
      'निष्क्रिय प्रोडक्ट लोड नहीं हो सके। अपना कनेक्शन जाँचें और फिर कोशिश करें।';

  @override
  String get tryAgain => 'फिर कोशिश करें';

  @override
  String get inactiveProductsEmpty =>
      'कोई निष्क्रिय प्रोडक्ट नहीं है। जिन प्रोडक्ट को आप निष्क्रिय करेंगे, वे यहाँ दिखेंगे ताकि आप उन्हें दोबारा चालू कर सकें।';

  @override
  String get errNetworkUnavailable =>
      'सर्वर से जुड़ नहीं पा रहे। अपना इंटरनेट कनेक्शन जाँचें और फिर कोशिश करें।';

  @override
  String get errServerUnavailable =>
      'सर्वर अभी उपलब्ध नहीं है। कुछ मिनट बाद फिर कोशिश करें।';

  @override
  String get errUnexpectedServer =>
      'हमारी तरफ़ से कुछ गड़बड़ हो गई। कुछ मिनट बाद फिर कोशिश करें।';

  @override
  String get errAuthRequired =>
      'आपका सेशन समाप्त हो गया है। जारी रखने के लिए फिर से साइन इन करें।';

  @override
  String get errStoreAccessDenied => 'आपको इस दुकान का एक्सेस नहीं है।';

  @override
  String get errPermissionDenied =>
      'आपको यह करने की अनुमति नहीं है। दुकान के मालिक से पूछें।';

  @override
  String get errInvalidJoinCode =>
      'इस जॉइन कोड से कोई दुकान नहीं मिली। कोड दुकान के मालिक से जाँच लें।';

  @override
  String get errAlreadyStoreMember => 'आप पहले से इस दुकान के सदस्य हैं।';

  @override
  String get errAccessRequestPending =>
      'इस दुकान से जुड़ने का आपका अनुरोध पहले से मालिक के पास लंबित है।';

  @override
  String get errAccessRequestDecided =>
      'इस अनुरोध को पहले ही मंज़ूर या अस्वीकार किया जा चुका है। नवीनतम स्थिति देखने के लिए रिफ़्रेश करें।';

  @override
  String get errOwnerMembershipImmutable =>
      'दुकान के मालिक को बदला या निलंबित नहीं किया जा सकता।';

  @override
  String get errDisplayNameRequired =>
      'प्रोफ़ाइल पूरी करने के लिए अपना नाम डालें।';

  @override
  String get errRoleRequired => 'कम से कम एक भूमिका चुनें।';

  @override
  String get errInvalidRole =>
      'यह भूमिका सही नहीं है। सूची में से कोई भूमिका चुनें।';

  @override
  String get errPhoneNumberConflict => 'यह फ़ोन नंबर किसी दूसरे खाते का है।';

  @override
  String get errVersionConflict =>
      'इसे किसी और ने बदल दिया है। नवीनतम देखने के लिए रिफ़्रेश करें, फिर कोशिश करें।';

  @override
  String get errIdempotencyConflict =>
      'यह काम पहले से चल रहा है या हो चुका है। देखने के लिए रिफ़्रेश करें।';

  @override
  String get errEmptyBill => 'चेकआउट से पहले कम से कम एक आइटम जोड़ें।';

  @override
  String get errCashTooLow => 'मिली नकद राशि कुल देय राशि से कम है।';

  @override
  String get errUpiNotConfigured =>
      'UPI से भुगतान लेने से पहले दुकान की UPI जानकारी सेट करें।';

  @override
  String get errBillNotDraft => 'यह बिल पूरा हो चुका है और बदला नहीं जा सकता।';

  @override
  String get errCustomerPhoneConflict =>
      'यह फ़ोन नंबर किसी दूसरे ग्राहक के पास पहले से है।';

  @override
  String get errInvalidCreditDueDate =>
      'भुगतान की तारीख़ आज या उसके बाद की चुनें।';

  @override
  String get errCustomerNotFound => 'यह ग्राहक नहीं मिला।';

  @override
  String get errInvalidFixedQuantity =>
      'यह आइटम सिर्फ़ पूरे पैक में बिकता है। पूरी संख्या डालें।';

  @override
  String get errProductInactive =>
      'यह प्रोडक्ट निष्क्रिय है। बेचने के लिए इसे दोबारा चालू करें।';

  @override
  String get errSellingOptionInactive =>
      'बेचने का यह तरीक़ा निष्क्रिय है। दूसरा चुनें या इसे दोबारा चालू करें।';

  @override
  String get errDuplicateBarcode =>
      'यह बारकोड किसी दूसरे प्रोडक्ट में पहले से लगा है।';

  @override
  String get errBaseUnitLocked =>
      'प्रोडक्ट का स्टॉक इतिहास बनने के बाद गिनती की इकाई नहीं बदली जा सकती।';

  @override
  String get errProductNotDeletable =>
      'इस प्रोडक्ट का इतिहास है, इसलिए इसे हटाया नहीं जा सकता। इसकी जगह इसे निष्क्रिय करें।';

  @override
  String get errDraftNotSynchronized =>
      'भुगतान लेने से पहले इस बिल को सिंक करने के लिए इंटरनेट से जुड़ें।';

  @override
  String get errDraftOtherDevice =>
      'इस बिल पर कोई दूसरा डिवाइस काम कर रहा है। भुगतान से पहले इसे इस डिवाइस पर ले लें।';

  @override
  String get errDraftOtherUser => 'इस बिल पर कोई और व्यक्ति काम कर रहा है।';

  @override
  String get errUnknown => 'कुछ गड़बड़ हो गई। फिर कोशिश करें।';

  @override
  String get languageTitle => 'भाषा';

  @override
  String get languageDeviceDefault => 'फ़ोन की भाषा';

  @override
  String get languageComingSoon => 'जल्द आ रहा है';

  @override
  String get languageChangeTooltip => 'भाषा बदलें';

  @override
  String get customersCreditAll => 'सभी';

  @override
  String get customersCreditHasCredit => 'उधार बाकी है';

  @override
  String get customersCreditOverdue => 'समय सीमा पार';

  @override
  String get customersSortHighestCredit => 'सबसे ज़्यादा उधार';

  @override
  String get customersSortRecentPurchase => 'हाल की खरीद';

  @override
  String get customersSortNewest => 'सबसे नया ग्राहक';

  @override
  String get customersSortNameAsc => 'नाम (A–Z)';

  @override
  String get customersSearchHint => 'नाम या फ़ोन नंबर';

  @override
  String get customersSortTooltip => 'ग्राहक क्रम से लगाएँ';

  @override
  String get customersClearFilter => 'हटाएँ';

  @override
  String get customersTryAgain => 'फिर कोशिश करें';

  @override
  String get customersLoadMore => 'और ग्राहक दिखाएँ';

  @override
  String get customersEmptyFilteredTitle => 'कोई मेल खाता ग्राहक नहीं';

  @override
  String get customersEmptyTitle => 'अभी कोई ग्राहक नहीं';

  @override
  String get customersEmptyFilteredBody =>
      'कोई दूसरा नाम या फ़ोन नंबर आज़माएँ, या सभी ग्राहक देखने के लिए फ़िल्टर हटा दें।';

  @override
  String get customersEmptyBody =>
      'चेकआउट पर आप जिन ग्राहकों को दर्ज करेंगे वे यहाँ दिखेंगे, सबसे ज़्यादा उधार वाले सबसे ऊपर।';

  @override
  String get customersClearFilters => 'फ़िल्टर हटाएँ';

  @override
  String get customersOutstandingCredit => 'बाकी उधार';

  @override
  String get customersNoCreditDue => 'कोई उधार बाकी नहीं';

  @override
  String customersOpenBills(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count बकाया बिल',
    );
    return '$_temp0';
  }

  @override
  String get customersNoPurchasesYet => 'अभी तक कोई खरीद नहीं';

  @override
  String customersLastPurchase(String date) {
    return 'आख़िरी खरीद $date';
  }

  @override
  String customersCardOutstandingSemantic(String amount) {
    return '$amount बाकी';
  }

  @override
  String customersCardOverdueSemantic(String amount) {
    return '$amount की समय सीमा पार';
  }

  @override
  String customersOverdueBadge(String amount) {
    return 'समय सीमा पार $amount';
  }

  @override
  String customersOverdueBadgeBills(String amount, int count) {
    return 'समय सीमा पार $amount · $count बिल';
  }

  @override
  String get customersDetailsTitle => 'ग्राहक';

  @override
  String get customersNotFound => 'यह ग्राहक नहीं मिला।';

  @override
  String get customersBillHistory => 'बिल का इतिहास';

  @override
  String get customersLoadOlderBills => 'पुराने बिल दिखाएँ';

  @override
  String get customersTotalOutstanding => 'कुल बाकी उधार';

  @override
  String get customersUpcoming => 'आने वाले';

  @override
  String get customersNoOverdueBills => 'कोई बिल समय सीमा पार नहीं';

  @override
  String get customersNoUpcomingBills => 'कोई आने वाला बिल नहीं';

  @override
  String customersOverdueBillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count बिल की समय सीमा पार',
    );
    return '$_temp0';
  }

  @override
  String customersUpcomingBillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count आने वाले बिल',
    );
    return '$_temp0';
  }

  @override
  String get customersNoBillsTitle => 'अभी कोई बिल नहीं';

  @override
  String get customersNoBillsBody =>
      'इस ग्राहक के जो बिल आप पूरे करेंगे वे यहाँ दिखेंगे, सबसे नया सबसे ऊपर।';

  @override
  String get homeBillingTitle => 'बिलिंग';

  @override
  String get homeBillingDescription => 'आइटम स्कैन करें और बिल बनाएँ';

  @override
  String get homeBillsTitle => 'बिल';

  @override
  String get homeBillsDescription => 'पुराने बिल और भुगतान';

  @override
  String get homeCustomersTitle => 'ग्राहक';

  @override
  String get homeCustomersDescription => 'उधार बकाया और इतिहास';

  @override
  String get homeInventoryTitle => 'इन्वेंटरी';

  @override
  String get homeInventoryDescription => 'प्रोडक्ट और स्टॉक';

  @override
  String get homeStaffTitle => 'कर्मचारी';

  @override
  String get homeStaffDescription => 'दुकान की पहुँच सँभालें';

  @override
  String get homeOpenProfile => 'प्रोफ़ाइल खोलें';

  @override
  String homeCardSemanticLabel(String description, String title) {
    return '$title। $description';
  }

  @override
  String get homeNoWorkspaces => 'कोई सेक्शन उपलब्ध नहीं है';

  @override
  String get homeNoWorkspacesHint =>
      'दुकान के मालिक से अपनी पहुँच बदलवाने को कहें।';

  @override
  String get scannerFailurePermissionTitle => 'कैमरे की अनुमति बंद है';

  @override
  String get scannerFailurePermissionMessage =>
      'बारकोड स्कैन करने के लिए सेटिंग्स में कैमरे की अनुमति दें।';

  @override
  String get scannerFailurePermissionAction => 'सेटिंग्स खोलें';

  @override
  String get scannerFailureRestartTitle => 'कैमरा दोबारा चालू नहीं हुआ';

  @override
  String get scannerFailureRestartMessage =>
      'कैमरा इस्तेमाल कर रहे दूसरे ऐप बंद करें, फिर कोशिश करें।';

  @override
  String get scannerFailureUnavailableTitle => 'कैमरा उपलब्ध नहीं है';

  @override
  String get scannerFailureUnavailableMessage =>
      'देखें कि कैमरा किसी और काम में तो नहीं लगा है, फिर कोशिश करें।';

  @override
  String get scannerTryAgain => 'फिर कोशिश करें';

  @override
  String get scannerRequestingPermission => 'कैमरे की अनुमति माँगी जा रही है…';

  @override
  String get scannerStartingCamera => 'कैमरा चालू हो रहा है…';

  @override
  String get scannerPermissionDeniedTitle => 'कैमरे की अनुमति नहीं दी गई';

  @override
  String get scannerPermissionDeniedMessage =>
      'फ़ोन की सेटिंग्स में कैमरे की अनुमति दें, फिर वापस आकर कोशिश करें।';

  @override
  String get scannerUnavailableTitle => 'कैमरा उपलब्ध नहीं';

  @override
  String get scannerUnavailableMessage =>
      'देखें कि कोई दूसरा ऐप कैमरा इस्तेमाल तो नहीं कर रहा, फिर कोशिश करें।';

  @override
  String get scannerDisclosureTitle => 'कैमरे की अनुमति';

  @override
  String get scannerDisclosureCopy =>
      'यह ऐप आपके कैमरे से बारकोड और प्रोडक्ट के लेबल स्कैन करता है। बारकोड स्कैन आपके फ़ोन पर ही होता है। जब आप “सुझाएँ” दबाते हैं और फ़ोन पर मिलान उपलब्ध नहीं होता, तो मिलान ढूँढने के लिए प्रोडक्ट की कटी हुई फ़ोटो सुरक्षित तरीके से आपकी दुकान के सर्वर को भेजी जा सकती है। वह फ़ोटो आपके प्रोडक्ट कैटलॉग में नहीं जोड़ी जाती।';

  @override
  String get scannerDisclosureDeclinedTitle => 'कैमरा बंद है';

  @override
  String get scannerDisclosureDeclinedMessage =>
      'जब भी स्कैन करना चाहें, आप कैमरा चालू कर सकते हैं।';

  @override
  String get scannerDisclosureNotNow => 'अभी नहीं';

  @override
  String get scannerDisclosureAllow => 'कैमरा चालू करने दें';

  @override
  String get scannerDisclosureTurnOn => 'कैमरा चालू करें';
}
