// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appConnecting => 'दुकान से जुड़ रहे हैं...';

  @override
  String get appRetry => 'दोबारा कोशिश करें';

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
  String get appStaffTitle => 'स्टाफ़';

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
  String get authRetry => 'दोबारा कोशिश करें';

  @override
  String get authRoleOwner => 'मालिक';

  @override
  String get authRoleInventory => 'इन्वेंटरी';

  @override
  String get authRoleCashier => 'कैशियर';

  @override
  String get authRoleStaff => 'स्टाफ़';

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
  String get authBadgeStaff => 'स्टाफ़';

  @override
  String get authStoreTypeKirana => 'किराना / ग्रॉसरी';

  @override
  String get authStoreTypePharmacy => 'मेडिकल / फ़ार्मेसी';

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
  String get authStoreNameDialogHint => 'जैसे मेरी जनरल स्टोर';

  @override
  String get authCreate => 'बनाएँ';

  @override
  String get authPendingTitle => 'मंज़ूरी का इंतज़ार';

  @override
  String get authPendingHeading => 'एक्सेस की मंज़ूरी बाकी है';

  @override
  String get authPendingBody =>
      'जुड़ने का आपका अनुरोध दुकान के मालिक को भेज दिया गया है। मंज़ूरी मिलते ही आप दुकान का इस्तेमाल कर पाएँगे।';

  @override
  String authPendingStatusLine(String status, String date) {
    return 'स्थिति: $status • अनुरोध का समय: $date';
  }

  @override
  String get authStatusPending => 'लंबित';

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
  String get authProfileBody => 'यह नाम आपके दुकान मालिक और टीम को दिखेगा।';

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
  String get authSelectRolesToAssign => 'दी जाने वाली स्टाफ़ भूमिकाएँ चुनें:';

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
      'चालू स्टाफ़ की कम से कम एक भूमिका होनी चाहिए';

  @override
  String get authSaveRoles => 'भूमिकाएँ सेव करें';

  @override
  String authRolesUpdated(String name) {
    return '$name की भूमिकाएँ बदल दी गईं';
  }

  @override
  String get authSuspendTitle => 'क्या स्टाफ़ सदस्य को निलंबित करना है?';

  @override
  String authSuspendBody(String name) {
    return 'क्या आप सच में $name को निलंबित करना चाहते हैं? दोबारा चालू किए जाने तक उनका दुकान का एक्सेस तुरंत बंद हो जाएगा।';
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
      'अपने स्टाफ़ को यह 6 अक्षर का कोड दें ताकि वे इस दुकान का एक्सेस माँग सकें।';

  @override
  String get authJoinCodeCopied => 'जॉइन कोड कॉपी हो गया!';

  @override
  String get authCopy => 'कॉपी करें';

  @override
  String get authPendingRequests => 'लंबित अनुरोध';

  @override
  String get authNoPendingRequests => 'कोई लंबित एक्सेस अनुरोध नहीं है।';

  @override
  String authRequestedLine(String phone, String date) {
    return '$phone • अनुरोध का समय: $date';
  }

  @override
  String get authActiveStaff => 'चालू स्टाफ़';

  @override
  String get authNoActiveStaff => 'अभी कोई चालू स्टाफ़ सदस्य नहीं है।';

  @override
  String get authEditRolesTooltip => 'भूमिकाएँ बदलें';

  @override
  String get authSuspendTooltip => 'स्टाफ़ को निलंबित करें';

  @override
  String get authSuspendedStaff => 'निलंबित स्टाफ़';

  @override
  String authPriorRolesLine(String phone, String roles) {
    return '$phone • पहले की भूमिकाएँ: $roles';
  }

  @override
  String get authReactivate => 'फिर से चालू करें';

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
  String get inventoryLoadMore => 'और प्रोडक्ट लोड करें';

  @override
  String get inventoryLoadFailed =>
      'इन्वेंटरी लोड नहीं हो सकी। अपना कनेक्शन जाँचें और फिर कोशिश करें।';

  @override
  String get inventoryRetry => 'दोबारा कोशिश करें';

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
  String get inventoryByItem => 'आइटम के हिसाब से';

  @override
  String get inventoryByWeight => 'वज़न के हिसाब से';

  @override
  String get inventoryByVolume => 'वॉल्यूम के हिसाब से';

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
  String get inventoryCostLabel => 'अनुमानित खरीद लागत (वैकल्पिक)';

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
  String get inventoryRetryUploadTooltip => 'अपलोड फिर से करें';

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
  String get inventoryTotalCostLabel => 'कुल खरीद लागत (वैकल्पिक) (₹)';

  @override
  String get inventoryReceiptSummary => 'प्राप्ति का सार';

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
  String get inventoryRestore => 'दोबारा चालू करें';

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
      'आपका खाता और उससे जुड़ा निजी डेटा: आपका नाम, आपका फ़ोन नंबर, आपके साइन-इन की जानकारी, हर दुकान में आपकी सदस्यता और आपके लंबित जुड़ने के अनुरोध।';

  @override
  String get legalWhatIsKeptTitle => 'क्या रखा जाता है';

  @override
  String get legalWhatIsKeptBody =>
      'बिल, भुगतान और स्टॉक रिकॉर्ड दुकान के पास रहते हैं, क्योंकि दूसरे स्टाफ़ इन पर निर्भर हैं और टैक्स व हिसाब-किताब के नियमों के अनुसार इन्हें रखना ज़रूरी है। ये रिकॉर्ड अब आपके व्यक्तिगत नाम से जुड़े नहीं रहते।';

  @override
  String get legalAccountBeingDeletedTitle => 'जो खाता हटाया जा रहा है';

  @override
  String get legalBeforeContinueTitle => 'आगे बढ़ने से पहले';

  @override
  String get legalBeforeContinueBody =>
      'अगर आप ऐसी दुकान के अकेले मालिक हैं जिसमें दूसरे स्टाफ़ हैं, तो पहले मालिकाना हक़ किसी और को दें या उन स्टाफ़ को हटा दें। नहीं तो उन स्टाफ़ के पास ऐसी दुकान रह जाएगी जिसे कोई संभाल नहीं सकता, इसलिए जब तक आप ऐसा नहीं करते, खाता हटाना मना रहेगा।';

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
      'आप ऐसी दुकान के अकेले मालिक हैं जिसमें अभी दूसरे स्टाफ़ हैं।';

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
  String get storesUpiIdRequired => 'UPI आईडी ज़रूरी है';

  @override
  String get storesPayeeNameRequired => 'पाने वाले का नाम ज़रूरी है';

  @override
  String get storesUpiSaved => 'UPI सेटिंग सेव हो गई';

  @override
  String get storesProfileReloaded =>
      'पेमेंट प्रोफ़ाइल किसी और जगह से बदली गई थी। नई जानकारी लोड कर दी गई है।';

  @override
  String get storesProfileConflict =>
      'प्रोफ़ाइल का वर्शन मेल नहीं खाया। कृपया फिर कोशिश करें।';

  @override
  String get storesQrReadFailed => 'क्यूआर से UPI की जानकारी पढ़ी नहीं जा सकी';

  @override
  String get storesInfoTitle => 'दुकान की जानकारी';

  @override
  String get storesStoreIdLabel => 'दुकान आईडी';

  @override
  String get storesPaymentTitle => 'भुगतान (UPI)';

  @override
  String get storesPaymentIntro =>
      'अपनी दुकान का UPI आईडी और पाने वाले का नाम डालें ताकि ग्राहक डायनामिक क्यूआर कोड से भुगतान कर सकें। आप अपने मौजूदा पेमेंट क्यूआर बॉक्स को स्कैन करके ये जानकारी अपने-आप भी भर सकते हैं।';

  @override
  String get storesUpiIdLabel => 'UPI आईडी (VPA)';

  @override
  String get storesUpiIdHint => 'जैसे store@icici या mobile@upi';

  @override
  String get storesPayeeNameLabel => 'दुकान / पाने वाले का नाम';

  @override
  String get storesPayeeNameHint => 'जैसे शर्मा सुपरमार्केट';

  @override
  String get storesScanQr => 'क्यूआर स्कैन करें';

  @override
  String get storesSaveUpi => 'UPI सेव करें';

  @override
  String get storesScanQrTitle => 'पेमेंट क्यूआर स्कैन करें';

  @override
  String get storesCloseTooltip => 'बंद करें';

  @override
  String get storesScanQrPurpose => 'पेमेंट क्यूआर कोड स्कैन करना';
}
