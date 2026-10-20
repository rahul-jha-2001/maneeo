// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Oriya (`or`).
class AppLocalizationsOr extends AppLocalizations {
  AppLocalizationsOr([String locale = 'or']) : super(locale);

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
}
