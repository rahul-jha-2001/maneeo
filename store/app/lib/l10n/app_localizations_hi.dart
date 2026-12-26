// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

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
  String get appConnecting => 'दुकान से जुड़ रहे हैं...';

  @override
  String get appRetry => 'फिर कोशिश करें';

  @override
  String get appSignOut => 'साइन आउट करें';

  @override
  String get appBillingTitle => 'बिलिंग';

  @override
  String get appBillsTitle => 'बिल';

  @override
  String get appCustomersTitle => 'ग्राहक';

  @override
  String get appInventoryTitle => 'इन्वेंटरी';

  @override
  String get appStaffTitle => 'कर्मचारी';

  @override
  String get appPrivacyPolicyTitle => 'गोपनीयता नीति';

  @override
  String get authWelcomeTitle => 'आपकी दुकान, व्यवस्थित।';

  @override
  String get authWelcomeBody =>
      'इन्वेंटरी, बिलिंग और दुकान का रोज़ का काम, सब एक ही जगह।';

  @override
  String get authWelcomeTagline =>
      'तेज़ी से बिल बनाएँ · अपना स्टॉक जानें · अपनी टीम संभालें';

  @override
  String get authWelcomeSetUp => 'मेरी दुकान सेट करें';

  @override
  String get authWelcomeHaveAccount => 'मेरा खाता पहले से है';

  @override
  String get authPrivacyPolicy => 'गोपनीयता नीति';

  @override
  String get authPhoneInvalid => 'सही 10 अंकों का मोबाइल नंबर डालें।';

  @override
  String get authOtpTooShort => 'कृपया एसएमएस से आया 6 अंकों का कोड डालें।';

  @override
  String get authOtpSessionExpired =>
      'सेशन समाप्त हो गया। कृपया नया कोड मँगवाएँ।';

  @override
  String get authEnterCodeTitle => '6 अंकों का कोड डालें';

  @override
  String get authEnterPhoneTitle => 'अपना मोबाइल नंबर डालें';

  @override
  String authCodeSentBody(String phone) {
    return 'हमने $phone पर एसएमएस से कोड भेजा है।';
  }

  @override
  String get authSmsNotice => 'हम एसएमएस से एक वेरिफ़िकेशन कोड भेजेंगे।';

  @override
  String get authMobileNumberLabel => 'मोबाइल नंबर';

  @override
  String get authSendCode => 'कोड भेजें';

  @override
  String get authVerifyContinue => 'जाँचें और आगे बढ़ें';

  @override
  String get authChangeNumber => 'नंबर बदलें';

  @override
  String get authResendNotice =>
      'मौजूदा एसएमएस की कोशिश पूरी होने के बाद आप दूसरा कोड मँगवा सकते हैं।';

  @override
  String get authOtpSemanticsLabel => '6 अंकों का ओटीपी';

  @override
  String get authOtpSemanticsHint => 'एसएमएस से आया वेरिफ़िकेशन कोड डालें';

  @override
  String get authCancel => 'रद्द करें';

  @override
  String get authSignOutAction => 'साइन आउट करें';

  @override
  String get authSignOutCaps => 'साइन आउट करें';

  @override
  String get authRetry => 'फिर कोशिश करें';

  @override
  String get authRoleOwner => 'मालिक';

  @override
  String get authRoleInventory => 'इन्वेंटरी';

  @override
  String get authRoleCashier => 'कैशियर';

  @override
  String get authRoleStaff => 'कर्मचारी';

  @override
  String get authRoleInventoryManager => 'इन्वेंटरी मैनेजर';

  @override
  String get authRoleInventoryManagerDesc =>
      'प्रोडक्ट की सूची बनाना और स्टॉक में सुधार करना';

  @override
  String get authRoleCashierDesc => 'बिलिंग, बिक्री और चेकआउट';

  @override
  String get authBadgeOwner => 'मालिक';

  @override
  String get authBadgeInventoryCashier => 'इन्वेंटरी + कैशियर';

  @override
  String get authBadgeInventory => 'इन्वेंटरी';

  @override
  String get authBadgeCashier => 'कैशियर';

  @override
  String get authBadgeStaff => 'कर्मचारी';

  @override
  String get authStoreTypeKirana => 'किराना / ग्रॉसरी';

  @override
  String get authStoreTypePharmacy => 'मेडिकल स्टोर';

  @override
  String get authStoreTypeStationery => 'स्टेशनरी';

  @override
  String get authStoreTypeHardware => 'हार्डवेयर';

  @override
  String get authStoreTypeClothing => 'कपड़े';

  @override
  String get authStoreTypeElectronics => 'इलेक्ट्रॉनिक्स / मोबाइल';

  @override
  String get authStoreTypeFood => 'खान-पान';

  @override
  String get authStoreTypeOther => 'अन्य खुदरा दुकान';

  @override
  String get authStoreTypeSheetTitle => 'यह किस तरह की दुकान है?';

  @override
  String get authStoreTypeSheetBody =>
      'इससे हमें आगे की डिफ़ॉल्ट सेटिंग बेहतर बनाने में मदद मिलती है। इससे आप जो बेच सकते हैं उस पर कोई रोक नहीं लगेगी।';

  @override
  String get authSelectStoreTitle => 'दुकान चुनें';

  @override
  String get authSwitchStoreFailed => 'दुकान नहीं बदल सकी। फिर से कोशिश करें।';

  @override
  String authRoleLine(String role) {
    return 'भूमिका: $role';
  }

  @override
  String get authJoinTitle => 'अपनी दुकान का कोड डालें';

  @override
  String get authJoinBody => 'दुकान के मालिक से उनका छह अक्षर का कोड माँगें।';

  @override
  String get authJoinCodeLabel => 'दुकान का कोड';

  @override
  String get authJoinCodeHelper => 'मालिक को आपका अनुरोध मंज़ूर करना होगा।';

  @override
  String get authJoinRequesting => 'अनुरोध भेजा जा रहा है…';

  @override
  String get authJoinRequestAccess => 'एक्सेस माँगें';

  @override
  String get authCreateTitle => 'हमें अपनी दुकान के बारे में बताएँ';

  @override
  String get authCreateSubtitle =>
      'काम से जुड़ी जानकारी आप बाद में बदल सकते हैं।';

  @override
  String get authStoreNameLabel => 'दुकान का नाम';

  @override
  String get authStoreNameHelper => 'यह नाम ऐप में और बिलों पर दिखेगा।';

  @override
  String get authChooseStoreType => 'दुकान का प्रकार चुनें';

  @override
  String get authCreating => 'बनाई जा रही है…';

  @override
  String get authCreateStoreButton => 'दुकान बनाएँ';

  @override
  String get authPathTitle => 'आप ऐप कैसे इस्तेमाल करेंगे?';

  @override
  String get authPathBody =>
      'वह विकल्प चुनें जो आपके आज के काम से मेल खाता हो।';

  @override
  String get authPathCreateTitle => 'मेरी दुकान बनाएँ';

  @override
  String get authPathCreateBody =>
      'मैं इस दुकान का मालिक हूँ या इसे चलाता हूँ।';

  @override
  String get authPathJoinTitle => 'किसी दुकान से जुड़ें';

  @override
  String get authPathJoinBody => 'मैं किसी मौजूदा दुकान में काम करता हूँ।';

  @override
  String get authBackTooltip => 'वापस';

  @override
  String get authCreateStoreDialogTitle => 'दुकान बनाएँ';

  @override
  String get authStoreNameDialogLabel => 'दुकान का नाम';

  @override
  String get authStoreNameDialogHint => 'जैसे मेरा जनरल स्टोर';

  @override
  String get authCreate => 'बनाएँ';

  @override
  String get authPendingTitle => 'मंज़ूरी का इंतज़ार';

  @override
  String get authPendingHeading => 'एक्सेस की मंज़ूरी का इंतज़ार';

  @override
  String get authPendingBody =>
      'जुड़ने का आपका अनुरोध दुकान के मालिक को भेज दिया गया है। मंज़ूरी मिलते ही आप दुकान का इस्तेमाल कर पाएँगे।';

  @override
  String authPendingStatusLine(String status, String date) {
    return 'स्थिति: $status • अनुरोध का समय: $date';
  }

  @override
  String get authStatusPending => 'इंतज़ार में';

  @override
  String get authStatusApproved => 'मंज़ूर';

  @override
  String get authStatusRejected => 'अस्वीकृत';

  @override
  String get authStatusCancelled => 'रद्द';

  @override
  String get authRefreshStatus => 'स्थिति रिफ़्रेश करें';

  @override
  String get authCreateOwnStore => 'या अपनी खुद की दुकान बनाएँ';

  @override
  String get authProfileTitle => 'हम आपको क्या कहकर बुलाएँ?';

  @override
  String get authProfileBody => 'यह नाम आपकी दुकान के मालिक और टीम को दिखेगा।';

  @override
  String get authNameRequired => 'आगे बढ़ने के लिए अपना नाम डालें।';

  @override
  String get authNameTooLong => '100 या उससे कम अक्षर रखें।';

  @override
  String get authMoreOptionsTooltip => 'और विकल्प';

  @override
  String get authNameLabel => 'आपका नाम';

  @override
  String get authNameHint => 'रमेश कुमार';

  @override
  String get authContinue => 'आगे बढ़ें';

  @override
  String authApproveTitle(String name) {
    return '$name को मंज़ूर करें';
  }

  @override
  String get authSelectRolesToAssign =>
      'कर्मचारी को देने के लिए भूमिकाएँ चुनें:';

  @override
  String get authRoleRequired => 'कम से कम एक भूमिका चुनना ज़रूरी है';

  @override
  String get authApprove => 'मंज़ूर करें';

  @override
  String authApproved(String name) {
    return '$name को मंज़ूर कर दिया गया';
  }

  @override
  String get authRejectTitle => 'क्या एक्सेस अनुरोध अस्वीकार करना है?';

  @override
  String authRejectBody(String name, String phone) {
    return 'क्या आप सच में $name ($phone) को अस्वीकार करना चाहते हैं?';
  }

  @override
  String get authReject => 'अस्वीकार करें';

  @override
  String authRejected(String name) {
    return '$name का अनुरोध अस्वीकार कर दिया गया';
  }

  @override
  String authEditRolesTitle(String name) {
    return '$name की भूमिकाएँ बदलें';
  }

  @override
  String get authSelectAssignedRoles => 'दी गई भूमिकाएँ चुनें:';

  @override
  String get authActiveStaffRoleRequired =>
      'चालू कर्मचारी की कम से कम एक भूमिका होनी चाहिए';

  @override
  String get authSaveRoles => 'भूमिकाएँ सेव करें';

  @override
  String authRolesUpdated(String name) {
    return '$name की भूमिकाएँ बदल दी गईं';
  }

  @override
  String get authSuspendTitle => 'क्या कर्मचारी को निलंबित करना है?';

  @override
  String authSuspendBody(String name) {
    return 'क्या आप सच में $name को निलंबित करना चाहते हैं? जब तक उन्हें फिर से चालू नहीं किया जाता, उनका इस दुकान का एक्सेस तुरंत बंद रहेगा।';
  }

  @override
  String get authSuspend => 'निलंबित करें';

  @override
  String authSuspended(String name) {
    return '$name को निलंबित कर दिया गया';
  }

  @override
  String authReactivated(String name) {
    return '$name को फिर से चालू कर दिया गया';
  }

  @override
  String get authJoinCodeCardTitle => 'दुकान का जॉइन कोड';

  @override
  String get authJoinCodeCardBody =>
      'अपने कर्मचारियों को यह 6 अक्षर का कोड दें ताकि वे इस दुकान का एक्सेस माँग सकें।';

  @override
  String get authJoinCodeCopied => 'जॉइन कोड कॉपी हो गया!';

  @override
  String get authCopy => 'कॉपी करें';

  @override
  String get authPendingRequests => 'इंतज़ार वाले अनुरोध';

  @override
  String get authNoPendingRequests => 'इंतज़ार में कोई एक्सेस अनुरोध नहीं है।';

  @override
  String authRequestedLine(String phone, String date) {
    return '$phone • अनुरोध का समय: $date';
  }

  @override
  String get authActiveStaff => 'चालू कर्मचारी';

  @override
  String get authNoActiveStaff => 'अभी कोई चालू कर्मचारी नहीं है।';

  @override
  String get authEditRolesTooltip => 'भूमिकाएँ बदलें';

  @override
  String get authSuspendTooltip => 'कर्मचारी को निलंबित करें';

  @override
  String get authSuspendedStaff => 'निलंबित कर्मचारी';

  @override
  String authPriorRolesLine(String phone, String roles) {
    return '$phone • पहले की भूमिकाएँ: $roles';
  }

  @override
  String get authReactivate => 'फिर से चालू करें';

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
  String get billingMenuSignOut => 'साइन आउट करें';

  @override
  String get billingLastAdded => 'आख़िरी जोड़ा गया: ';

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
      'यह प्रोडक्ट अभी निष्क्रिय है। इस आइटम को बदलने के लिए इसे इन्वेंटरी से दोबारा चालू करें।';

  @override
  String get billingBillNameLabel => 'बिल का नाम';

  @override
  String get billingBillNameHint => 'जैसे काउंटर 2, टेबल 5';

  @override
  String get billingCancel => 'रद्द करें';

  @override
  String get billingSave => 'सेव करें';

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
  String get billingRetry => 'फिर कोशिश करें';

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
  String get billingStatusReviewMode => 'स्कैनर रुका है · बिल देखने का मोड';

  @override
  String get billingStatusReviewAnnounce => 'स्कैनर रुका है। बिल देखने का मोड';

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
  String get ordersReservedWarning =>
      'इस सामान का कुछ हिस्सा ऑर्डर के लिए रखा है';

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
  String get billingSyncRetry => 'फिर से सिंक करें';

  @override
  String get billingQtyNoActiveOption =>
      'इस प्रोडक्ट का बेचने का कोई तरीक़ा चालू नहीं है';

  @override
  String billingQtyHeaderEditBill(int number) {
    return 'आइटम बदला जा रहा है · बिल #$number';
  }

  @override
  String get billingQtyHeaderEdit => 'आइटम बदला जा रहा है';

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
    return 'प्रति इकाई दाम: $price';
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
  String get billingQtyCalculatedTotal => 'इस आइटम का कुल:';

  @override
  String billingQtyUpdateLineTotal(String total) {
    return 'आइटम अपडेट करें · $total';
  }

  @override
  String get billingQtyUpdateLine => 'आइटम अपडेट करें';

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
  String get billingPayUpiNotAdded => 'UPI जोड़ा नहीं गया है';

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
  String get billingCashChange => 'वापसी की रकम:';

  @override
  String billingCashExactChange(String amount) {
    return '$amount (बिल्कुल सही)';
  }

  @override
  String get billingProcessing => 'प्रोसेस हो रहा है…';

  @override
  String get billingCompleteCashPayment => 'नकद भुगतान पूरा करें';

  @override
  String get billingUpiAmountDue => 'चुकाने की रकम';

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
    return '$name पर $amount बकाया';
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
    return '$amount पूरा चुकाया गया';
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
      'ग्राहक QR कोड से भुगतान कर सकें, इसके लिए अपनी दुकान की UPI ID और नाम डालें।';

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
      'भुगतान की जानकारी का वर्शन मेल नहीं खाया। कृपया फिर कोशिश करें।';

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
    return '$amount बकाया';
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
  String get billingDetailsTotalDue => 'कुल रकम';

  @override
  String get billingDetailsCreated => 'बनाया गया';

  @override
  String get billingDetailsCompleted => 'पूरा हुआ';

  @override
  String get billingDetailsMethod => 'तरीक़ा';

  @override
  String get billingDetailsTendered => 'मिली नकद रकम';

  @override
  String get billingDetailsChange => 'लौटाई गई रकम';

  @override
  String get billingDetailsReference => 'रेफ़रेंस';

  @override
  String get billingDetailsDueDate => 'भुगतान की तारीख़';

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
  String get billingSettlementOutstanding => 'बकाया';

  @override
  String get billingUpiSaveFailed =>
      'UPI सेटिंग्स सेव नहीं हो सकीं। अपना कनेक्शन जाँचें और फिर कोशिश करें।';

  @override
  String get billingSearchLoadFailed =>
      'प्रोडक्ट लोड नहीं हो सके। फिर कोशिश करें।';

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
      'आपका सेशन ख़त्म हो गया है। जारी रखने के लिए फिर से साइन इन करें।';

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
      'इस दुकान से जुड़ने का आपका अनुरोध मालिक की मंज़ूरी का इंतज़ार कर रहा है।';

  @override
  String get errAccessRequestDecided =>
      'इस अनुरोध को पहले ही मंज़ूर या अस्वीकार किया जा चुका है। ताज़ा स्थिति देखने के लिए रिफ़्रेश करें।';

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
      'इसे किसी और ने बदल दिया है। ताज़ा जानकारी देखने के लिए रिफ़्रेश करें, फिर कोशिश करें।';

  @override
  String get errIdempotencyConflict =>
      'यह काम पहले से चल रहा है या हो चुका है। देखने के लिए रिफ़्रेश करें।';

  @override
  String get errEmptyBill => 'चेकआउट से पहले कम से कम एक आइटम जोड़ें।';

  @override
  String get errCashTooLow => 'मिली नकद रकम कुल बिल से कम है।';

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
  String get customersCreditHasCredit => 'उधार बकाया है';

  @override
  String get customersCreditOverdue => 'तारीख़ निकली';

  @override
  String get customersSortHighestCredit => 'सबसे ज़्यादा उधार';

  @override
  String get customersSortRecentPurchase => 'हाल की ख़रीद';

  @override
  String get customersSortNewest => 'सबसे नया ग्राहक';

  @override
  String get customersSortNameAsc => 'नाम (A–Z)';

  @override
  String get customersSearchHint => 'नाम या फ़ोन नंबर';

  @override
  String get customersSortTooltip => 'ग्राहक छाँटें';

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
  String get customersOutstandingCredit => 'बकाया उधार';

  @override
  String get customersNoCreditDue => 'कोई उधार बकाया नहीं';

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
  String get customersNoPurchasesYet => 'अभी तक कोई ख़रीद नहीं';

  @override
  String customersLastPurchase(String date) {
    return 'आख़िरी ख़रीद $date';
  }

  @override
  String customersCardOutstandingSemantic(String amount) {
    return '$amount बकाया';
  }

  @override
  String customersCardOverdueSemantic(String amount) {
    return '$amount की तारीख़ निकल चुकी';
  }

  @override
  String customersOverdueBadge(String amount) {
    return '$amount की तारीख़ निकल चुकी';
  }

  @override
  String customersOverdueBadgeBills(String amount, int count) {
    return '$amount की तारीख़ निकल चुकी · $count बिल';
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
  String get customersTotalOutstanding => 'कुल बकाया उधार';

  @override
  String get customersUpcoming => 'आने वाले';

  @override
  String get customersNoOverdueBills => 'किसी बिल की तारीख़ नहीं निकली';

  @override
  String get customersNoUpcomingBills => 'कोई आने वाला बिल नहीं';

  @override
  String customersOverdueBillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count बिल की तारीख़ निकल चुकी',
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
  String get homeCustomersDescription => 'उधार का बकाया और इतिहास';

  @override
  String get homeInventoryTitle => 'इन्वेंटरी';

  @override
  String get homeInventoryDescription => 'प्रोडक्ट और स्टॉक';

  @override
  String get homeStaffTitle => 'कर्मचारी';

  @override
  String get homeStaffDescription => 'दुकान का एक्सेस संभालें';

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
      'दुकान के मालिक से अपना एक्सेस बदलवाने को कहें।';

  @override
  String get inventoryScanBarcodeTitle => 'बारकोड स्कैन करें';

  @override
  String get inventoryScanPackBarcodeTitle => 'पैक का बारकोड स्कैन करें';

  @override
  String get inventoryScanProduct => 'प्रोडक्ट स्कैन करें';

  @override
  String get inventoryScanPurpose => 'प्रोडक्ट का बारकोड स्कैन करना';

  @override
  String get inventoryPostSaveTitle => 'प्रोडक्ट सेव हो गया';

  @override
  String inventoryPostSaveBody(String name) {
    return 'जब तक आप आया हुआ माल दर्ज नहीं करते, $name का स्टॉक शून्य रहेगा।';
  }

  @override
  String get inventoryAddStockNow => 'अभी स्टॉक जोड़ें';

  @override
  String get inventoryDone => 'हो गया';

  @override
  String inventoryRestoredActive(String name) {
    return '\"$name\" फिर से चालू हो गया है';
  }

  @override
  String inventoryRestoreVersionConflict(String name) {
    return '\"$name\" को स्कैन करने के बाद बदल दिया गया है। नया वर्शन देखें और फिर कोशिश करें।';
  }

  @override
  String inventoryRestoreFailed(String error) {
    return 'प्रोडक्ट को दोबारा चालू नहीं किया जा सका: $error';
  }

  @override
  String get inventoryOfflineMutation =>
      'इन्वेंटरी बदलने के लिए इंटरनेट ज़रूरी है';

  @override
  String inventoryLastChecked(String time) {
    return 'पिछली जाँच $time';
  }

  @override
  String get inventoryDiscardTitle => 'बदलाव छोड़ दें?';

  @override
  String get inventoryDiscardBody =>
      'इस प्रोडक्ट में किए गए आपके बदलाव सेव नहीं हुए हैं।';

  @override
  String get inventoryKeepEditing => 'बदलाव करते रहें';

  @override
  String get inventoryDiscard => 'छोड़ दें';

  @override
  String get inventoryStopCarryingTitle => 'क्या प्रोडक्ट बेचना बंद करना है?';

  @override
  String inventoryStopCarryingBody(String name) {
    return '\"$name\" इन्वेंटरी और बिलिंग से छिप जाएगा। इसका स्टॉक, इतिहास और बारकोड सुरक्षित रहेंगे, और आप इसे बाद में दोबारा चालू कर सकते हैं।';
  }

  @override
  String get inventoryCancel => 'रद्द करें';

  @override
  String get inventoryMakeInactive => 'निष्क्रिय करें';

  @override
  String get inventoryRestoreTitle => 'प्रोडक्ट दोबारा चालू करें';

  @override
  String get inventoryRestoreBody =>
      'यह प्रोडक्ट निष्क्रिय है। क्या इसे दोबारा चालू करें?';

  @override
  String get inventoryChangedSinceOpened =>
      'आपके खोलने के बाद यह प्रोडक्ट बदल दिया गया है। इसे बंद करें, नया वर्शन देखें और फिर कोशिश करें।';

  @override
  String get inventoryChangeBarcodeTitle => 'बारकोड बदलें';

  @override
  String inventoryBarcodeCurrent(String code) {
    return 'मौजूदा: $code';
  }

  @override
  String get inventoryNewBarcodeLabel => 'नया बारकोड';

  @override
  String get inventoryScanBarcodeTooltip => 'बारकोड स्कैन करें';

  @override
  String inventoryChangeBarcodeWarning(String name) {
    return 'मौजूदा कोड \"$name\" की पहचान नहीं रहेगा और किसी दूसरे प्रोडक्ट को दिया जा सकेगा। पुराने बिल नहीं बदलेंगे। यह तुरंत सेव हो जाता है।';
  }

  @override
  String get inventoryRemoveBarcode => 'बारकोड हटाएँ';

  @override
  String get inventoryDeletePermanently => 'हमेशा के लिए हटाएँ';

  @override
  String get inventoryDeleteConfirmTitle => 'क्या हमेशा के लिए हटाना है?';

  @override
  String inventoryDeleteConfirmBody(String name) {
    return 'सिर्फ़ वही प्रोडक्ट हमेशा के लिए हटाए जा सकते हैं जिनका कभी स्टॉक नहीं हुआ और जो कभी बिल में नहीं आए।\n\nक्या आप सच में \"$name\" को हमेशा के लिए हटाना चाहते हैं? इसे वापस नहीं किया जा सकता।';
  }

  @override
  String get inventoryCannotDeleteTitle => 'प्रोडक्ट हटाया नहीं जा सकता';

  @override
  String inventoryCannotDeleteBody(String name) {
    return '\"$name\" को हमेशा के लिए नहीं हटाया जा सकता।';
  }

  @override
  String get inventoryCannotDeleteDefaultReason =>
      'इसमें स्टॉक है या इसका रिकॉर्ड किया हुआ इतिहास है।';

  @override
  String get inventoryCannotDeleteAdvice =>
      'इसकी जगह इसे निष्क्रिय करें, इससे यह इन्वेंटरी और बिलिंग से छिप जाएगा और इसका इतिहास बना रहेगा।';

  @override
  String get inventoryBlockerStock => 'इस प्रोडक्ट का अभी स्टॉक बाकी है।';

  @override
  String get inventoryBlockerLedger =>
      'स्टॉक की आवाजाही पहले ही दर्ज हो चुकी है।';

  @override
  String get inventoryBlockerBill => 'यह प्रोडक्ट किसी बिल में आया है।';

  @override
  String get inventoryBlockerOther =>
      'इस प्रोडक्ट का रिकॉर्ड किया हुआ इतिहास है।';

  @override
  String get inventoryLoadMoreFailed =>
      'और प्रोडक्ट लोड नहीं हो सके। फिर कोशिश करें।';

  @override
  String get inventoryAddProduct => 'प्रोडक्ट जोड़ें';

  @override
  String get inventorySearchHint => 'इन्वेंटरी में खोजें';

  @override
  String get inventoryInactiveProductsTooltip => 'निष्क्रिय प्रोडक्ट';

  @override
  String get inventoryLoadMore => 'और प्रोडक्ट दिखाएँ';

  @override
  String get inventoryLoadFailed =>
      'इन्वेंटरी लोड नहीं हो सकी। अपना कनेक्शन जाँचें और फिर कोशिश करें।';

  @override
  String get inventoryRetry => 'फिर कोशिश करें';

  @override
  String get inventoryPackUnavailable => 'यह पैक अब उपलब्ध नहीं है';

  @override
  String get inventoryPackNotSold => 'यह पैक अभी बेचा नहीं जा रहा';

  @override
  String inventoryNoMatch(String query) {
    return '\"$query\" से कोई प्रोडक्ट नहीं मिला';
  }

  @override
  String get inventoryCheckSpelling =>
      'वर्तनी जाँचें या कोई दूसरा नाम आज़माएँ।';

  @override
  String get inventoryNoProducts => 'अभी कोई प्रोडक्ट नहीं है';

  @override
  String get inventoryAddFirst => 'अपना पहला प्रोडक्ट जोड़ें';

  @override
  String get inventoryEmptyReadOnly =>
      'इस दुकान में जोड़े गए प्रोडक्ट यहाँ दिखेंगे।';

  @override
  String get inventoryLowStock => 'स्टॉक कम है';

  @override
  String get inventoryStockHistoryTooltip => 'स्टॉक का इतिहास';

  @override
  String get inventoryAddCorrectStockTooltip => 'स्टॉक जोड़ें या ठीक करें';

  @override
  String inventoryDeactivateFailed(String error) {
    return 'प्रोडक्ट को निष्क्रिय नहीं किया जा सका: $error';
  }

  @override
  String inventoryPhotoSelectFailed(String error) {
    return 'फ़ोटो चुनी नहीं जा सकी: $error';
  }

  @override
  String get inventoryProductSavedPhotosFailed =>
      'प्रोडक्ट सेव हो गया। कुछ फ़ोटो अपलोड नहीं हुईं — दोबारा कोशिश के लिए टैप करें या छोड़ने के लिए बाहर निकलें।';

  @override
  String get inventoryProductSavedSnack => 'प्रोडक्ट सेव हो गया';

  @override
  String get inventoryFormVersionConflict =>
      'किसी और ने इस प्रोडक्ट को बदल दिया है। नीचे सेव किया हुआ नया वर्शन देखें, फिर दोबारा सेव करें।';

  @override
  String inventorySaveFailed(String error) {
    return 'प्रोडक्ट सेव नहीं हो सका: $error';
  }

  @override
  String inventoryNowInactive(String name) {
    return '\"$name\" अब निष्क्रिय है';
  }

  @override
  String inventoryDeletedPermanently(String name) {
    return '\"$name\" हमेशा के लिए हटा दिया गया';
  }

  @override
  String inventoryDeleteFailed(String error) {
    return 'प्रोडक्ट हटाया नहीं जा सका: $error';
  }

  @override
  String get inventoryBarcodeRemoved => 'बारकोड हटा दिया गया';

  @override
  String get inventoryBarcodeChanged => 'बारकोड बदल दिया गया';

  @override
  String inventoryBarcodeChangeFailed(String error) {
    return 'बारकोड बदला नहीं जा सका: $error';
  }

  @override
  String inventoryStoppedSelling(String name) {
    return '$name बेचना बंद कर दिया गया';
  }

  @override
  String get inventoryThisOption => 'यह तरीक़ा';

  @override
  String get inventoryLatestSaved => 'सेव किया हुआ नया वर्शन';

  @override
  String inventoryLatestLine(String name, String price) {
    return '$name · $price';
  }

  @override
  String get inventoryKeepMyEdits => 'मेरे बदलाव रखें';

  @override
  String get inventoryLoadLatest => 'नया वर्शन लोड करें';

  @override
  String get inventoryBackToDetailsTooltip => 'प्रोडक्ट की जानकारी पर वापस';

  @override
  String get inventoryEditProduct => 'प्रोडक्ट बदलें';

  @override
  String get inventoryStopCarryingTooltip => 'प्रोडक्ट बेचना बंद करें';

  @override
  String get inventoryStepDetails => 'चरण 1 / 2 · प्रोडक्ट की जानकारी';

  @override
  String get inventoryStepSelling => 'चरण 2 / 2 · बेचने के तरीक़े';

  @override
  String get inventoryChange => 'बदलें';

  @override
  String get inventoryOk => 'ठीक है';

  @override
  String get inventoryAmountInvalid => '40 या 40.50 जैसी रकम डालें';

  @override
  String get inventoryPriceRequired => 'बेचने का दाम ज़रूरी है';

  @override
  String get inventoryQuantityRequired => 'मात्रा ज़रूरी है';

  @override
  String get inventoryQuantityInvalid => '0 से ज़्यादा सही मात्रा डालें';

  @override
  String get inventoryPackNameRequired => 'पैक का नाम ज़रूरी है';

  @override
  String get inventoryBarcodeInUse => 'यह बारकोड पहले से इस्तेमाल में है';

  @override
  String get inventoryUnitItem => 'आइटम';

  @override
  String get inventoryUnitItems => 'आइटम';

  @override
  String get inventoryUnitLitre => 'लीटर';

  @override
  String inventoryItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count आइटम',
      one: '1 आइटम',
    );
    return '$_temp0';
  }

  @override
  String inventoryCurrentStock(String stock) {
    return 'मौजूदा स्टॉक: $stock';
  }

  @override
  String inventoryCostPerItem(String price) {
    return '$price/आइटम';
  }

  @override
  String inventoryCostPerLitre(String price) {
    return '$price/लीटर';
  }

  @override
  String get inventoryRecountTitle => 'स्टॉक गिनने का तरीक़ा बदलें?';

  @override
  String get inventoryRecountBody =>
      'इस प्रोडक्ट के लिए आपके जोड़े गए पैक साइज़ और बेचने के दूसरे तरीक़े हटा दिए जाएँगे।';

  @override
  String get inventoryNameRequired => 'नाम ज़रूरी है';

  @override
  String get inventoryWhyLockedTitle => 'यह बदला क्यों नहीं जा सकता?';

  @override
  String get inventoryWhyLockedBody =>
      'पहले का स्टॉक और बिक्री इसी इकाई में दर्ज हैं। इसे बदलने से वे मात्राएँ ग़लत हो जाएँगी। अगर पहले की इकाई ग़लत थी, तो नया प्रोडक्ट बनाएँ।';

  @override
  String get inventoryProductNameLabel => 'प्रोडक्ट का नाम';

  @override
  String get inventoryBarcodeOptionalLabel => 'बारकोड (वैकल्पिक)';

  @override
  String get inventoryCategoryLabel => 'श्रेणी (वैकल्पिक)';

  @override
  String get inventoryAddPhoto => 'प्रोडक्ट की फ़ोटो जोड़ें';

  @override
  String get inventoryChangePhoto => 'प्रोडक्ट की फ़ोटो बदलें';

  @override
  String get inventoryHowCounted => 'स्टॉक कैसे गिना जाता है?';

  @override
  String get inventoryWhy => 'क्यों?';

  @override
  String get inventoryLockedBecauseSaved =>
      'यह लॉक है क्योंकि प्रोडक्ट पहले ही सेव हो चुका है।';

  @override
  String get inventoryByItem => 'आइटम';

  @override
  String get inventoryByWeight => 'वज़न';

  @override
  String get inventoryByVolume => 'वॉल्यूम';

  @override
  String get inventoryHintPiece => 'आइटम एक-एक करके गिने जाते हैं';

  @override
  String get inventoryHintGram => 'वज़न ग्राम में रखा जाता है';

  @override
  String get inventoryHintMillilitre => 'वॉल्यूम मिलीलीटर में रखा जाता है';

  @override
  String get inventoryNextSelling => 'आगे: बेचने के तरीक़े';

  @override
  String get inventoryHowSell => 'आप इसे कैसे बेचते हैं?';

  @override
  String get inventoryModeLoose => 'खुली मात्रा';

  @override
  String get inventoryModeLooseDesc => 'कोई भी मात्रा';

  @override
  String get inventoryModeLooseVolumeOff =>
      'खुले में वॉल्यूम से बिक्री अभी चालू नहीं है';

  @override
  String get inventoryModeFixed => 'सिर्फ़ तय पैक';

  @override
  String get inventoryModeFixedDesc => 'सिर्फ़ सीलबंद पैक';

  @override
  String inventoryModeSemantics(String title, String description) {
    return '$title। $description';
  }

  @override
  String get inventoryPriceLabelItem => 'प्रति आइटम बेचने का दाम';

  @override
  String get inventoryPriceBasisHeading => 'दाम का आधार';

  @override
  String get inventoryCustom => 'अपनी मात्रा';

  @override
  String get inventoryCustomBasisLabel => 'दाम के आधार की अपनी मात्रा';

  @override
  String inventoryPriceLabelBasis(String basis) {
    return '$basis का बेचने का दाम';
  }

  @override
  String get inventoryPackNameLabel => 'पैक का नाम';

  @override
  String get inventoryPackNameHint => 'जैसे 500 g का पाउच, 1 kg की थैली';

  @override
  String get inventoryPackContains => 'पैक में कितना है';

  @override
  String get inventoryPriceLabelPack => 'प्रति पैक बेचने का दाम';

  @override
  String get inventoryPackBarcodeLabel => 'पैक का बारकोड (वैकल्पिक)';

  @override
  String get inventoryCostLabel => 'अनुमानित ख़रीद लागत (वैकल्पिक)';

  @override
  String get inventoryCostHelperItem => '1 आइटम की लागत';

  @override
  String inventoryCostHelperBasis(String basis) {
    return '$basis की लागत';
  }

  @override
  String inventoryCostHelperPackNamed(String name) {
    return 'इस $name की लागत';
  }

  @override
  String get inventoryCostHelperPack => 'इस पैक की लागत';

  @override
  String get inventoryCostCleared =>
      'लागत का अनुमान हटा दिया गया क्योंकि उसकी मात्रा का आधार बदल गया।';

  @override
  String get inventoryLowStockLabel => 'कम स्टॉक अलर्ट की सीमा (वैकल्पिक)';

  @override
  String get inventorySavingProduct => 'प्रोडक्ट सेव हो रहा है';

  @override
  String get inventorySaveProduct => 'प्रोडक्ट सेव करें';

  @override
  String inventorySummaryItem(String price) {
    return 'ग्राहक 1 आइटम ख़रीदते हैं · $price प्रति आइटम · स्टॉक आइटम में रखा जाता है';
  }

  @override
  String inventoryPerQuantity(String quantity) {
    return 'प्रति $quantity';
  }

  @override
  String inventoryContainsItems(num count, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'इसमें $amount आइटम हैं',
      one: 'इसमें $amount आइटम है',
    );
    return '$_temp0';
  }

  @override
  String inventoryContainsUnit(String amount, String unit) {
    return 'इसमें $amount $unit है';
  }

  @override
  String get inventoryWaysToSell => 'बेचने के तरीक़े';

  @override
  String inventoryWaysOn(int on) {
    return '$on चालू';
  }

  @override
  String inventoryWaysOnOff(int on, int off) {
    return '$on चालू · $off बंद';
  }

  @override
  String get inventoryMustStayOn =>
      'बेचने का कम से कम एक तरीक़ा चालू रहना चाहिए';

  @override
  String get inventoryAddPackOption => 'पैक साइज़ या कोई और तरीक़ा जोड़ें';

  @override
  String get inventoryAddAnotherOption =>
      'एक और पैक साइज़ या बेचने का तरीक़ा जोड़ें';

  @override
  String inventoryEditNamedTooltip(String name) {
    return '$name बदलें';
  }

  @override
  String inventoryRemoveNamedTooltip(String name) {
    return '$name हटाएँ';
  }

  @override
  String inventorySellNamed(String name) {
    return '$name बेचें';
  }

  @override
  String inventoryPackDetail(String price, String contains) {
    return '$price · $contains';
  }

  @override
  String inventoryPackDetailNotSold(String price, String contains) {
    return '$price · $contains · बिक्री बंद';
  }

  @override
  String inventoryDefaultDetailLoose(String price, String basis) {
    return '$basis का $price';
  }

  @override
  String inventoryDefaultDetailEach(String price) {
    return '$price प्रति आइटम';
  }

  @override
  String get inventoryPackSheetAddTitle =>
      'पैक साइज़ या बेचने का तरीक़ा जोड़ें';

  @override
  String get inventoryPackSheetEditTitle => 'पैक साइज़ बदलें';

  @override
  String get inventoryOptionNameLabel => 'तरीक़े का नाम';

  @override
  String get inventoryOptionNameHint => 'जैसे 5 kg की थैली, 10 का पैकेट';

  @override
  String get inventoryPackExists => 'इस नाम का पैक पहले से मौजूद है';

  @override
  String get inventoryContainsAmountLabel => 'पैक में मात्रा';

  @override
  String get inventorySellingPriceLabel => 'बेचने का दाम';

  @override
  String get inventoryPackMinItems => 'पैक में कम से कम 2 आइटम होने चाहिए';

  @override
  String inventoryConsequenceItems(num count, String name, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '1 $name बिकने पर स्टॉक से $amount आइटम घटते हैं',
      one: '1 $name बिकने पर स्टॉक से $amount आइटम घटता है',
    );
    return '$_temp0';
  }

  @override
  String inventoryConsequenceUnit(String name, String amount, String unit) {
    return '1 $name बिकने पर स्टॉक से $amount $unit घटता है';
  }

  @override
  String get inventoryAddOption => 'तरीक़ा जोड़ें';

  @override
  String get inventorySaveOption => 'तरीक़ा सेव करें';

  @override
  String get inventoryTakePhoto => 'फ़ोटो खींचें';

  @override
  String get inventoryChooseGallery => 'गैलरी से चुनें';

  @override
  String get inventoryCameraUnavailable =>
      'कैमरा उपलब्ध नहीं है। इसकी जगह गैलरी से चुनें।';

  @override
  String get inventoryPhotosUnavailable =>
      'आपकी फ़ोटो खोली नहीं जा सकीं। फिर कोशिश करें।';

  @override
  String get inventoryPhotoAdvice =>
      'पैक के सामने की साफ़ और अच्छी रोशनी वाली फ़ोटो से यह प्रोडक्ट पहचानना आसान हो जाता है।';

  @override
  String get inventoryUseAnyway => 'फिर भी इस्तेमाल करें';

  @override
  String get inventoryRetake => 'दोबारा खींचें';

  @override
  String get inventoryChooseAnother => 'दूसरी चुनें';

  @override
  String get inventoryMainPhotoFailed =>
      'मुख्य फ़ोटो बदली नहीं जा सकी। फिर कोशिश करें।';

  @override
  String get inventoryDeletePhotoTitle => 'क्या यह फ़ोटो हटानी है?';

  @override
  String get inventoryDeletePhotoBody =>
      'यह फ़ोटो इस प्रोडक्ट से तुरंत हटा दी जाएगी।';

  @override
  String get inventoryDelete => 'हटाएँ';

  @override
  String get inventoryPhotos => 'फ़ोटो';

  @override
  String get inventoryPhotosHint =>
      'पैक का सामने का हिस्सा, पूरे फ़्रेम में, हो सके तो सादे बैकग्राउंड पर।';

  @override
  String get inventoryNoPhotos => 'अभी कोई फ़ोटो नहीं है।';

  @override
  String get inventoryAddPhotoSemantics => 'फ़ोटो जोड़ें';

  @override
  String get inventoryAddShort => 'जोड़ें';

  @override
  String get inventoryProductPhotoSemantics => 'प्रोडक्ट की फ़ोटो';

  @override
  String get inventoryRetryUploadTooltip => 'फिर से अपलोड करें';

  @override
  String get inventoryMakeMainTooltip => 'मुख्य फ़ोटो बनाएँ';

  @override
  String get inventoryDeletePhotoTooltip => 'फ़ोटो हटाएँ';

  @override
  String get inventoryNotUploaded => 'अपलोड नहीं हुई, फिर कोशिश करें';

  @override
  String get inventoryCostDecimals =>
      'लागत में 2 से ज़्यादा दशमलव अंक नहीं हो सकते';

  @override
  String get inventoryCostInvalid => 'सही रकम डालें (0 या उससे ज़्यादा)';

  @override
  String get inventoryAmountTooLarge => 'रकम बहुत बड़ी है';

  @override
  String get inventoryEnterQuantity => 'कृपया मात्रा डालें';

  @override
  String inventoryStockReceived(String quantity, String total) {
    return 'स्टॉक मिल गया: $quantity (कुल: $total)';
  }

  @override
  String inventoryStockReceivedUpdated(String total) {
    return 'स्टॉक मिल गया: अपडेट हो गया (कुल: $total)';
  }

  @override
  String inventoryReceiveFailed(String error) {
    return 'स्टॉक दर्ज नहीं हो सका: $error';
  }

  @override
  String inventoryReceiveQuantity(String quantity) {
    return '$quantity दर्ज करें';
  }

  @override
  String get inventoryReceiveStock => 'स्टॉक दर्ज करें';

  @override
  String get inventoryReceivedAs => 'किस रूप में मिला';

  @override
  String get inventoryCustomAmount => 'अपनी मात्रा';

  @override
  String get inventoryNumberOfPacks => 'पैक की संख्या';

  @override
  String get inventoryQuantityLabel => 'मात्रा';

  @override
  String get inventoryUnitLabel => 'इकाई';

  @override
  String get inventoryTotalCostLabel => 'कुल ख़रीद लागत (₹)';

  @override
  String get inventoryTotalCostRequired => 'कुल ख़रीद लागत ज़रूरी है';

  @override
  String inventoryReceiptSellingPriceLabel(String option) {
    return '$option का बेचने का दाम';
  }

  @override
  String inventoryReceiptSellingPriceHistory(String price, String basis) {
    return 'बेचने का दाम: $basis के लिए $price';
  }

  @override
  String get inventoryReceiptSummary => 'माल आने का ब्योरा';

  @override
  String inventoryAddsToStock(String quantity) {
    return 'स्टॉक में $quantity जुड़ेगा';
  }

  @override
  String inventoryTotalCost(String cost) {
    return 'कुल लागत: $cost';
  }

  @override
  String inventoryUnitCost(String cost) {
    return 'प्रति इकाई लागत: $cost';
  }

  @override
  String get inventoryCorrectInstead => 'इसकी जगह स्टॉक ठीक करें';

  @override
  String get inventoryCorrectStock => 'स्टॉक ठीक करें';

  @override
  String get inventoryCloseTooltip => 'बंद करें';

  @override
  String get inventoryIncrease => 'बढ़ाएँ';

  @override
  String get inventoryDecrease => 'घटाएँ';

  @override
  String get inventoryCorrectionAmountLabel => 'सुधार की मात्रा';

  @override
  String get inventoryCorrectionReasonLabel => 'सुधार का कारण *';

  @override
  String get inventoryCorrectionReasonHint =>
      'जैसे गिनती में फ़र्क़, माल गिरना, पैक ख़राब';

  @override
  String inventoryCorrectionSummaryIncrease(String amount, String unit) {
    return 'स्टॉक $amount $unit बढ़ाएँ';
  }

  @override
  String inventoryCorrectionSummaryDecrease(String amount, String unit) {
    return 'स्टॉक $amount $unit घटाएँ';
  }

  @override
  String get inventoryReasonRequired => 'कारण बताना ज़रूरी है';

  @override
  String get inventoryEnterValidQuantity => 'सही मात्रा डालें';

  @override
  String inventoryCorrectFailed(String error) {
    return 'स्टॉक ठीक नहीं हो सका: $error';
  }

  @override
  String get inventorySaveCorrection => 'सुधार सेव करें';

  @override
  String get inventoryRefreshLedgerTooltip => 'स्टॉक का इतिहास रिफ़्रेश करें';

  @override
  String get inventoryNoMovements =>
      'अभी तक स्टॉक की कोई आवाजाही दर्ज नहीं हुई';

  @override
  String get inventoryTxOpening => 'शुरुआती';

  @override
  String get inventoryTxAddition => 'जोड़ा गया';

  @override
  String get inventoryTxCorrection => 'सुधार';

  @override
  String get inventoryTxSale => 'बिक्री';

  @override
  String get inventoryInactiveTitle => 'निष्क्रिय प्रोडक्ट';

  @override
  String get inventoryRestore => 'चालू करें';

  @override
  String get inventoryLedgerLoadFailed =>
      'स्टॉक का इतिहास लोड नहीं हो सका। फिर कोशिश करें।';

  @override
  String inventorySuggestionVerified(
    String source,
    String confidence,
    String date,
  ) {
    return '$source से सुझाया गया · भरोसा $confidence। जाँच की तारीख़ $date। सेव करने से पहले हर जानकारी जाँच लें।';
  }

  @override
  String inventorySuggestionUnverified(String source, String confidence) {
    return '$source से सुझाया गया · भरोसा $confidence। जाँच की तारीख़ उपलब्ध नहीं है। सेव करने से पहले हर जानकारी जाँच लें।';
  }

  @override
  String get inventoryConfidenceHigh => 'ज़्यादा';

  @override
  String get inventoryConfidenceMedium => 'मध्यम';

  @override
  String get inventoryConfidenceLow => 'कम';

  @override
  String inventoryCountedBy(String method, String unit) {
    return '$method के हिसाब से गिना जाता है · $unit में रखा जाता है';
  }

  @override
  String get inventoryMethodItem => 'आइटम';

  @override
  String get inventoryMethodWeight => 'वज़न';

  @override
  String get inventoryMethodVolume => 'वॉल्यूम';

  @override
  String get inventoryStoredPieces => 'नग';

  @override
  String get inventoryStoredGrams => 'ग्राम';

  @override
  String get inventoryStoredMillilitres => 'मिलीलीटर';

  @override
  String inventoryStockByHeader(String name, String method) {
    return '$name · स्टॉक $method के हिसाब से';
  }

  @override
  String inventorySummaryLoose(
    String unit,
    String price,
    String basis,
    String stockUnit,
  ) {
    return 'ग्राहक मात्रा $unit में डालते हैं · $basis का $price · स्टॉक $stockUnit में रखा जाता है';
  }

  @override
  String inventorySummaryPack(String pack, String price, String stockUnit) {
    return 'ग्राहक $pack ख़रीदते हैं · $pack का $price · स्टॉक $stockUnit में रखा जाता है';
  }

  @override
  String inventoryPhotoLooks(String problems) {
    return 'फ़ोटो $problems लग रही है';
  }

  @override
  String get inventoryIssueBlurry => 'धुंधली';

  @override
  String get inventoryIssueDark => 'अंधेरी';

  @override
  String get inventoryIssueBright => 'बहुत चमकीली';

  @override
  String inventoryIssueJoin(String first, String second) {
    return '$first और $second';
  }

  @override
  String inventoryLedgerCurrentStock(String quantity, String unit) {
    return 'मौजूदा स्टॉक: $quantity $unit';
  }

  @override
  String inventoryInactiveStockKept(String quantity, String unit) {
    return 'निष्क्रिय · $quantity $unit स्टॉक में रखा है';
  }

  @override
  String get inventoryBaseUnitPiece => 'नग';

  @override
  String get inventoryBaseUnitGram => 'ग्राम';

  @override
  String get inventoryBaseUnitMillilitre => 'मिलीलीटर';

  @override
  String get legalLoadFailedTitle => 'यह दस्तावेज़ खोला नहीं जा सका।';

  @override
  String get legalLoadFailedBody =>
      'कृपया ऐप अपडेट करें, या यह बार-बार हो तो सपोर्ट से संपर्क करें।';

  @override
  String get legalPrivacyPolicyTitle => 'गोपनीयता नीति';

  @override
  String get legalDeleteConfirmTitle => 'क्या यह खाता हटाना है?';

  @override
  String legalDeleteConfirmBody(String phoneNumber) {
    return '$phoneNumber वाला आपका खाता बंद कर दिया जाएगा, आपका निजी डेटा हटा दिया जाएगा और आप साइन आउट हो जाएँगे। ऊपर बताए अनुसार दुकान के बिल और स्टॉक रिकॉर्ड रखे जाते हैं। इसे वापस नहीं किया जा सकता।';
  }

  @override
  String get legalKeepAccount => 'मेरा खाता रखें';

  @override
  String get legalDeleteAccountButton => 'खाता हटाएँ';

  @override
  String get legalDeleteSucceeded => 'आपका खाता और निजी डेटा हटा दिया गया है।';

  @override
  String legalDeleteBlockedShops(String message, String shops) {
    return '$message दुकानें: $shops।';
  }

  @override
  String get legalWhatIsDeletedTitle => 'क्या हटाया जाता है';

  @override
  String get legalWhatIsDeletedBody =>
      'आपका खाता और उससे जुड़ा निजी डेटा: आपका नाम, आपका फ़ोन नंबर, आपके साइन-इन की जानकारी, हर दुकान में आपकी सदस्यता और इंतज़ार में चल रहे आपके जुड़ने के अनुरोध।';

  @override
  String get legalWhatIsKeptTitle => 'क्या रखा जाता है';

  @override
  String get legalWhatIsKeptBody =>
      'बिल, भुगतान और स्टॉक रिकॉर्ड दुकान के पास रहते हैं, क्योंकि दूसरे कर्मचारी इन पर निर्भर हैं और टैक्स व हिसाब-किताब के नियमों के अनुसार इन्हें रखना ज़रूरी है। ये रिकॉर्ड अब आपके व्यक्तिगत नाम से जुड़े नहीं रहते।';

  @override
  String get legalAccountBeingDeletedTitle => 'जो खाता हटाया जा रहा है';

  @override
  String get legalBeforeContinueTitle => 'आगे बढ़ने से पहले';

  @override
  String get legalBeforeContinueBody =>
      'अगर आप ऐसी दुकान के अकेले मालिक हैं जिसमें दूसरे कर्मचारी हैं, तो पहले मालिकाना हक़ किसी और को दें या उन कर्मचारियों को हटा दें। नहीं तो उन कर्मचारियों के पास ऐसी दुकान रह जाएगी जिसे कोई संभाल नहीं सकता, इसलिए जब तक आप ऐसा नहीं करते, खाता नहीं हटाया जा सकेगा।';

  @override
  String legalPrivacyContact(String email) {
    return 'गोपनीयता संपर्क: $email';
  }

  @override
  String get legalReadPrivacyPolicy => 'गोपनीयता नीति पढ़ें';

  @override
  String get legalDeleteMyAccount => 'मेरा खाता हटाएँ';

  @override
  String get legalSoleOwnerBlocked =>
      'आप ऐसी दुकान के अकेले मालिक हैं जिसमें अभी दूसरे कर्मचारी हैं।';

  @override
  String get profileYourAccount => 'आपका खाता';

  @override
  String get profileTitle => 'प्रोफ़ाइल';

  @override
  String get profileCurrentShop => 'मौजूदा दुकान';

  @override
  String get profileSwitchStore => 'दुकान बदलें';

  @override
  String get profilePrivacyPolicy => 'गोपनीयता नीति';

  @override
  String get profileSignOut => 'साइन आउट करें';

  @override
  String get profileDeleteAccount => 'खाता हटाएँ';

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
      'यह ऐप आपके कैमरे से बारकोड और प्रोडक्ट के लेबल स्कैन करता है। बारकोड स्कैन आपके फ़ोन पर ही होता है। जब आप “सुझाएँ” दबाते हैं और फ़ोन पर मिलान उपलब्ध नहीं होता, तो मिलान ढूँढने के लिए प्रोडक्ट की क्रॉप की हुई फ़ोटो सुरक्षित तरीक़े से आपकी दुकान के सर्वर को भेजी जा सकती है। वह फ़ोटो आपके प्रोडक्ट कैटलॉग में नहीं जोड़ी जाती।';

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

  @override
  String get storesUpiIdRequired => 'UPI ID डालना ज़रूरी है';

  @override
  String get storesPayeeNameRequired => 'पाने वाले का नाम डालना ज़रूरी है';

  @override
  String get storesUpiSaved => 'UPI सेटिंग्स सेव हो गईं';

  @override
  String get storesProfileReloaded =>
      'भुगतान की जानकारी किसी और जगह बदली गई थी। नई जानकारी लोड कर दी गई है।';

  @override
  String get storesProfileConflict =>
      'भुगतान की जानकारी का वर्शन मेल नहीं खाया। कृपया फिर कोशिश करें।';

  @override
  String get storesQrReadFailed => 'QR से UPI की जानकारी पढ़ी नहीं जा सकी';

  @override
  String get storesInfoTitle => 'दुकान की जानकारी';

  @override
  String get storesStoreIdLabel => 'दुकान ID';

  @override
  String get storesPaymentTitle => 'भुगतान (UPI)';

  @override
  String get storesPaymentIntro =>
      'अपनी दुकान की UPI ID और पाने वाले का नाम डालें ताकि ग्राहक डायनामिक QR कोड से भुगतान कर सकें। आप अपने मौजूदा भुगतान QR बॉक्स को स्कैन करके ये जानकारी अपने-आप भी भर सकते हैं।';

  @override
  String get storesUpiIdLabel => 'UPI ID (VPA)';

  @override
  String get storesUpiIdHint => 'जैसे store@icici या mobile@upi';

  @override
  String get storesPayeeNameLabel => 'दुकान / पाने वाले का नाम';

  @override
  String get storesPayeeNameHint => 'जैसे शर्मा सुपरमार्केट';

  @override
  String get storesScanQr => 'QR स्कैन करें';

  @override
  String get storesSaveUpi => 'UPI सेव करें';

  @override
  String get storesScanQrTitle => 'भुगतान QR स्कैन करें';

  @override
  String get storesCloseTooltip => 'बंद करें';

  @override
  String get storesScanQrPurpose => 'भुगतान QR कोड स्कैन करना';

  @override
  String get storesStockPolicyTitle => 'जब दर्ज स्टॉक खत्म हो जाए';

  @override
  String get storesStockPolicyAllow => 'बिना पूछे बेचें';

  @override
  String get storesStockPolicyWarn => 'कैशियर को चेतावनी दें';

  @override
  String get storesStockPolicyBlock => 'बिक्री न होने दें';

  @override
  String get storesStockPolicySaved => 'स्टॉक सेटिंग्स सेव हो गईं';

  @override
  String get ordersTitle => 'ऑर्डर';

  @override
  String get ordersHomeTitle => 'ऑर्डर';

  @override
  String get ordersHomeDescription => 'पैक करें और सौंपें';

  @override
  String get ordersTabWaiting => 'इंतज़ार में';

  @override
  String get ordersTabDone => 'पूरे';

  @override
  String get ordersEmptyWaiting => 'अभी कोई ऑर्डर नहीं';

  @override
  String get ordersEmptyDone => 'कोई पुराना ऑर्डर नहीं';

  @override
  String get ordersLoadFailed => 'ऑर्डर लोड नहीं हो सके';

  @override
  String ordersNumber(int number) {
    return '#$number';
  }

  @override
  String get ordersStatusPlaced => 'नया';

  @override
  String get ordersStatusAccepted => 'स्वीकार किया';

  @override
  String get ordersStatusDeclined => 'मना किया';

  @override
  String get ordersStatusCancelled => 'रद्द';

  @override
  String get ordersStatusPacked => 'पैक हो गया';

  @override
  String get ordersStatusOutForDelivery => 'डिलीवरी पर निकला';

  @override
  String get ordersStatusReadyForPickup => 'लेने के लिए तैयार';

  @override
  String get ordersStatusCompleted => 'पूरा हुआ';

  @override
  String get ordersStatusReturned => 'वापस आया';

  @override
  String get ordersFulfilmentPickup => 'दुकान से लेना';

  @override
  String get ordersFulfilmentDelivery => 'डिलीवरी';

  @override
  String get ordersAgeNow => 'अभी';

  @override
  String ordersAgeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count मिनट पहले',
    );
    return '$_temp0';
  }

  @override
  String ordersAgeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count घंटे पहले',
    );
    return '$_temp0';
  }

  @override
  String ordersAgeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count दिन पहले',
    );
    return '$_temp0';
  }

  @override
  String get ordersChangedReload => 'ऑर्डर बदल गया, दोबारा देखिए';

  @override
  String get ordersAcceptShortConfirm =>
      'स्टॉक की गिनती इस ऑर्डर से कम है। आप फिर भी इसे स्वीकार कर सकते हैं; पैक करने पर गिनती शून्य से नीचे जाएगी।';

  @override
  String get ordersActionAccept => 'स्वीकार करें';

  @override
  String get ordersActionDecline => 'मना करें';

  @override
  String get ordersActionCancel => 'ऑर्डर रद्द करें';

  @override
  String get ordersActionPack => 'पैक करें';

  @override
  String get ordersActionPay => 'भुगतान मिला';

  @override
  String get ordersActionReturned => 'वापस आया';

  @override
  String get ordersOutForDelivery => 'डिलीवरी के लिए निकला';

  @override
  String get ordersReadyForPickup => 'पिकअप के लिए तैयार';

  @override
  String get ordersReasonTitle => 'कारण';

  @override
  String get ordersReasonHint => 'क्यों?';

  @override
  String get ordersReasonSave => 'सेव करें';

  @override
  String get ordersDialogCancel => 'वापस';

  @override
  String get ordersConfirmYes => 'हाँ';

  @override
  String get ordersActionFailed => 'पूरा नहीं हो सका। फिर कोशिश करें।';

  @override
  String get ordersCustomer => 'ग्राहक';

  @override
  String get ordersAddress => 'पता';

  @override
  String get ordersItems => 'सामान';

  @override
  String get ordersTotal => 'कुल';

  @override
  String get ordersShortages => 'स्टॉक कम है';

  @override
  String ordersShortageLine(String product, String available, String required) {
    return '$product: $required में से $available उपलब्ध';
  }

  @override
  String ordersLineQuantity(String quantity, String option) {
    return '$quantity × $option';
  }

  @override
  String ordersLinePacked(String quantity) {
    return 'पैक किया: $quantity';
  }

  @override
  String get ordersHistory => 'इतिहास';

  @override
  String get ordersPackTitle => 'ऑर्डर पैक करें';

  @override
  String get ordersPackScan => 'स्कैन';

  @override
  String get ordersPackPhoto => 'फोटो';

  @override
  String get ordersPackConfirm => 'पक्का करें';

  @override
  String get ordersPackUnavailable => 'उपलब्ध नहीं';

  @override
  String get ordersPackNoMatch => 'यह सामान इस ऑर्डर में नहीं है';

  @override
  String get ordersPackDone => 'पैक पूरा करें';

  @override
  String ordersPackProgress(int checked, int total) {
    return 'कुल $total में से $checked जाँचे';
  }

  @override
  String get ordersPackChecked => 'जाँचा गया';

  @override
  String get ordersPackChange => 'बदलें';

  @override
  String get ordersPackChangeWeight => 'पैक किया वज़न बदलें';

  @override
  String get ordersPackPending => 'पैक करना है';

  @override
  String get ordersPackUnavailableChip => 'उपलब्ध नहीं';

  @override
  String ordersPackOrdered(String quantity) {
    return 'ऑर्डर: $quantity';
  }

  @override
  String get ordersPackWeightTitle => 'पैक किया वज़न';

  @override
  String ordersPackWeightHint(String unit) {
    return 'मात्रा ($unit में)';
  }

  @override
  String get ordersPackWeightSave => 'सेव करें';

  @override
  String get ordersPackFailed => 'फोटो नहीं ली जा सकी';

  @override
  String get ordersPackNothingToPack =>
      'पैक करने को कुछ नहीं है। इसके बजाय ऑर्डर कैंसिल करें।';

  @override
  String get ordersPackNothingPacked =>
      'कुछ भी पैक नहीं हुआ। इसके बजाय ऑर्डर कैंसिल करें।';

  @override
  String get ordersPackInvalidQuantity =>
      'पैक की गई मात्रा स्टॉक या ऑर्डर से ज़्यादा है।';

  @override
  String get ordersPayTitle => 'भुगतान लें';

  @override
  String get ordersPayInFull => 'पूरा भुगतान';

  @override
  String get ordersRecordPayment => 'भुगतान दर्ज करें';

  @override
  String ordersCashReceived(String amount) {
    return '$amount मिल गए';
  }

  @override
  String get ordersCashConfirmHint => 'नकद मिलने की पुष्टि करें।';

  @override
  String get ordersPayCreditAction => 'उधार में सेव करें';

  @override
  String get ordersPayCash => 'नकद';

  @override
  String get ordersPayUpi => 'UPI';

  @override
  String get ordersPayReference => 'UPI संदर्भ';

  @override
  String ordersNewOrderSnack(String number) {
    return 'नया ऑर्डर #$number';
  }

  @override
  String get ordersNewOrderOpen => 'खोलें';

  @override
  String ordersWaitingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count इंतज़ार में',
    );
    return '$_temp0';
  }

  @override
  String ordersWaitingMany(int count) {
    return '$count+ इंतज़ार में';
  }

  @override
  String ordersNewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count नए',
    );
    return '$_temp0';
  }

  @override
  String ordersTabWaitingCount(String count) {
    return 'इंतज़ार में ($count)';
  }

  @override
  String get ordersEmptyWaitingHint => 'WhatsApp से आए नए ऑर्डर यहाँ दिखेंगे।';

  @override
  String get billingPayShortageTitle => 'स्टॉक की गिनती इस बिल से कम है';

  @override
  String billingPayShortageLine(
    String product,
    String required,
    String available,
  ) {
    return '$product: बेच रहे $required, गिनती में $available';
  }

  @override
  String get billingPayShortageContinue => 'बेचें और पैसे लें';

  @override
  String get billingPayShortageFix => 'मात्रा बदलें';

  @override
  String get billingPayShortageContinueBlock => 'स्टॉक जाँचें और पैसे लें';

  @override
  String get billingPayShortageNoteBlock =>
      'यह दुकान शून्य से नीचे नहीं बेचती। पैसे तभी लिए जाएँगे जब ताज़ा स्टॉक गिनती इस बिल के लिए काफ़ी हो।';

  @override
  String get billingPayShortageNoteWarn =>
      'बेचने से गिनती शून्य से नीचे जाएगी। इसे बाद में इन्वेंटरी → शून्य से नीचे में ठीक कर सकते हैं।';

  @override
  String get inventoryBelowZeroTooltip => 'शून्य से नीचे';

  @override
  String get inventoryBelowZeroTitle => 'शून्य से नीचे';

  @override
  String get belowZeroProductsEmpty =>
      'कोई प्रोडक्ट शून्य से नीचे नहीं है। शून्य से कम स्टॉक वाले प्रोडक्ट यहाँ दिखेंगे ताकि आप स्टॉक दर्ज कर सकें।';

  @override
  String get belowZeroProductsLoadFailed =>
      'शून्य से नीचे के प्रोडक्ट लोड नहीं हो सके। अपना कनेक्शन जाँचें और फिर कोशिश करें।';

  @override
  String billingQtyStockShowsCanAdd(String quantity) {
    return 'स्टॉक में $quantity दिख रहा है; आप फिर भी इसे जोड़ सकते हैं';
  }

  @override
  String billingQtyProjectedAfterLine(String projected) {
    return 'इस आइटम के बाद अनुमानित स्टॉक: $projected';
  }
}
