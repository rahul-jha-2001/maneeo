// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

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
}
