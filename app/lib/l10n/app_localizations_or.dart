// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Oriya (`or`).
class AppLocalizationsOr extends AppLocalizations {
  AppLocalizationsOr([String locale = 'or']) : super(locale);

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
  String get appConnecting => 'ଦୋକାନ ସହ ସଂଯୋଗ ହେଉଛି...';

  @override
  String get appRetry => 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get appSignOut => 'ସାଇନ୍ ଆଉଟ୍ କରନ୍ତୁ';

  @override
  String get appBillingTitle => 'ବିଲିଂ';

  @override
  String get appBillsTitle => 'ବିଲ୍';

  @override
  String get appCustomersTitle => 'ଗ୍ରାହକ';

  @override
  String get appInventoryTitle => 'ଇନଭେଣ୍ଟୋରୀ';

  @override
  String get appStaffTitle => 'କର୍ମଚାରୀ';

  @override
  String get appPrivacyPolicyTitle => 'ଗୋପନୀୟତା ନୀତି';

  @override
  String get authWelcomeTitle => 'ଆପଣଙ୍କ ଦୋକାନ, ଠିକ୍ ଭାବେ ସଜାଡ଼ା।';

  @override
  String get authWelcomeBody =>
      'ଇନଭେଣ୍ଟୋରୀ, ବିଲିଂ ଏବଂ ଦୋକାନର ଦୈନିକ କାମ, ସବୁ ଗୋଟିଏ ସ୍ଥାନରେ।';

  @override
  String get authWelcomeTagline =>
      'ଶୀଘ୍ର ବିଲ୍ କରନ୍ତୁ · ଆପଣଙ୍କ ଷ୍ଟକ୍ ଜାଣନ୍ତୁ · ଆପଣଙ୍କ ଟିମ୍ ସମ୍ଭାଳନ୍ତୁ';

  @override
  String get authWelcomeSetUp => 'ମୋ ଦୋକାନ ସେଟ୍ କରନ୍ତୁ';

  @override
  String get authWelcomeHaveAccount => 'ମୋର ଖାତା ଆଗରୁ ଅଛି';

  @override
  String get authPrivacyPolicy => 'ଗୋପନୀୟତା ନୀତି';

  @override
  String get authPhoneInvalid => 'ସଠିକ୍ 10 ଅଙ୍କର ମୋବାଇଲ୍ ନମ୍ବର ଲେଖନ୍ତୁ।';

  @override
  String get authOtpTooShort =>
      'ଦୟାକରି ଏସଏମଏସ୍‌ରେ ଆସିଥିବା 6 ଅଙ୍କର କୋଡ୍ ଲେଖନ୍ତୁ।';

  @override
  String get authOtpSessionExpired =>
      'ସେସନ୍ ଶେଷ ହୋଇଗଲା। ଦୟାକରି ନୂଆ କୋଡ୍ ମଗାନ୍ତୁ।';

  @override
  String get authEnterCodeTitle => '6 ଅଙ୍କର କୋଡ୍ ଲେଖନ୍ତୁ';

  @override
  String get authEnterPhoneTitle => 'ଆପଣଙ୍କ ମୋବାଇଲ୍ ନମ୍ବର ଲେଖନ୍ତୁ';

  @override
  String authCodeSentBody(String phone) {
    return 'ଆମେ $phone ନମ୍ବରକୁ ଏସଏମଏସ୍‌ରେ କୋଡ୍ ପଠାଇଛୁ।';
  }

  @override
  String get authSmsNotice => 'ଆମେ ଏସଏମଏସ୍‌ରେ ଏକ ଭେରିଫିକେସନ୍ କୋଡ୍ ପଠାଇବୁ।';

  @override
  String get authMobileNumberLabel => 'ମୋବାଇଲ୍ ନମ୍ବର';

  @override
  String get authSendCode => 'କୋଡ୍ ପଠାନ୍ତୁ';

  @override
  String get authVerifyContinue => 'ଯାଞ୍ଚ କରି ଆଗକୁ ବଢ଼ନ୍ତୁ';

  @override
  String get authChangeNumber => 'ନମ୍ବର ବଦଳାନ୍ତୁ';

  @override
  String get authResendNotice =>
      'ବର୍ତ୍ତମାନର ଏସଏମଏସ୍ ଚେଷ୍ଟା ଶେଷ ହେବା ପରେ ଆପଣ ଅନ୍ୟ ଏକ କୋଡ୍ ମଗାଇପାରିବେ।';

  @override
  String get authOtpSemanticsLabel => '6 ଅଙ୍କର ଓଟିପି';

  @override
  String get authOtpSemanticsHint =>
      'ଏସଏମଏସ୍‌ରେ ଆସିଥିବା ଭେରିଫିକେସନ୍ କୋଡ୍ ଲେଖନ୍ତୁ';

  @override
  String get authCancel => 'ବାତିଲ୍ କରନ୍ତୁ';

  @override
  String get authSignOutAction => 'ସାଇନ୍ ଆଉଟ୍ କରନ୍ତୁ';

  @override
  String get authSignOutCaps => 'ସାଇନ୍ ଆଉଟ୍ କରନ୍ତୁ';

  @override
  String get authRetry => 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get authRoleOwner => 'ମାଲିକ';

  @override
  String get authRoleInventory => 'ଇନଭେଣ୍ଟୋରୀ';

  @override
  String get authRoleCashier => 'କ୍ୟାସିଅର୍';

  @override
  String get authRoleStaff => 'କର୍ମଚାରୀ';

  @override
  String get authRoleInventoryManager => 'ଇନଭେଣ୍ଟୋରୀ ମ୍ୟାନେଜର୍';

  @override
  String get authRoleInventoryManagerDesc => 'ପ୍ରଡକ୍ଟ ତାଲିକା ଏବଂ ଷ୍ଟକ୍ ସଂଶୋଧନ';

  @override
  String get authRoleCashierDesc => 'ବିଲିଂ, ବିକ୍ରି ଏବଂ ଚେକ୍‌ଆଉଟ୍';

  @override
  String get authBadgeOwner => 'ମାଲିକ';

  @override
  String get authBadgeInventoryCashier => 'ଇନଭେଣ୍ଟୋରୀ + କ୍ୟାସିଅର୍';

  @override
  String get authBadgeInventory => 'ଇନଭେଣ୍ଟୋରୀ';

  @override
  String get authBadgeCashier => 'କ୍ୟାସିଅର୍';

  @override
  String get authBadgeStaff => 'କର୍ମଚାରୀ';

  @override
  String get authStoreTypeKirana => 'କିରାଣା / ଗ୍ରୋସରୀ';

  @override
  String get authStoreTypePharmacy => 'ମେଡିକାଲ୍ / ଫାର୍ମାସୀ';

  @override
  String get authStoreTypeStationery => 'ଷ୍ଟେସନରୀ';

  @override
  String get authStoreTypeHardware => 'ହାର୍ଡୱେର୍';

  @override
  String get authStoreTypeClothing => 'ପୋଷାକ';

  @override
  String get authStoreTypeElectronics => 'ଇଲେକ୍ଟ୍ରୋନିକ୍ସ / ମୋବାଇଲ୍';

  @override
  String get authStoreTypeFood => 'ଖାଦ୍ୟ ଓ ପାନୀୟ';

  @override
  String get authStoreTypeOther => 'ଅନ୍ୟ ଖୁଚୁରା ଦୋକାନ';

  @override
  String get authStoreTypeSheetTitle => 'ଏହା କେଉଁ ପ୍ରକାରର ଦୋକାନ?';

  @override
  String get authStoreTypeSheetBody =>
      'ଏହା ଆମକୁ ଭବିଷ୍ୟତରେ ଆପ୍‌କୁ ଆହୁରି ଭଲ କରିବାରେ ସାହାଯ୍ୟ କରେ। ଆପଣ କ’ଣ ବିକ୍ରି କରିପାରିବେ ତାହା ଏଥିରେ ସୀମିତ ହେବ ନାହିଁ।';

  @override
  String get authSelectStoreTitle => 'ଦୋକାନ ବାଛନ୍ତୁ';

  @override
  String get authSwitchStoreFailed =>
      'ଦୋକାନ ବଦଳାଯାଇପାରିଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String authRoleLine(String role) {
    return 'ଭୂମିକା: $role';
  }

  @override
  String get authJoinTitle => 'ଆପଣଙ୍କ ଦୋକାନ କୋଡ୍ ଲେଖନ୍ତୁ';

  @override
  String get authJoinBody => 'ଦୋକାନ ମାଲିକଙ୍କଠାରୁ ଛଅ ଅକ୍ଷରର କୋଡ୍ ମାଗନ୍ତୁ।';

  @override
  String get authJoinCodeLabel => 'ଦୋକାନ କୋଡ୍';

  @override
  String get authJoinCodeHelper =>
      'ମାଲିକଙ୍କୁ ଆପଣଙ୍କ ଅନୁରୋଧ ଅନୁମୋଦନ କରିବାକୁ ହେବ।';

  @override
  String get authJoinRequesting => 'ଅନୁରୋଧ ପଠାଯାଉଛି…';

  @override
  String get authJoinRequestAccess => 'ପ୍ରବେଶ ଅନୁରୋଧ କରନ୍ତୁ';

  @override
  String get authCreateTitle => 'ଆପଣଙ୍କ ଦୋକାନ ବିଷୟରେ ଆମକୁ କୁହନ୍ତୁ';

  @override
  String get authCreateSubtitle => 'କାମ ସମ୍ବନ୍ଧୀୟ ବିବରଣୀ ଆପଣ ପରେ ବଦଳାଇପାରିବେ।';

  @override
  String get authStoreNameLabel => 'ଦୋକାନର ନାମ';

  @override
  String get authStoreNameHelper => 'ଏହି ନାମ ଆପ୍‌ରେ ଏବଂ ବିଲ୍‌ରେ ଦେଖାଯିବ।';

  @override
  String get authChooseStoreType => 'ଦୋକାନର ପ୍ରକାର ବାଛନ୍ତୁ';

  @override
  String get authCreating => 'ତିଆରି ହେଉଛି…';

  @override
  String get authCreateStoreButton => 'ଦୋକାନ ତିଆରି କରନ୍ତୁ';

  @override
  String get authPathTitle => 'ଆପଣ ଆପ୍ କିପରି ବ୍ୟବହାର କରିବେ?';

  @override
  String get authPathBody => 'ଆଜି ଆପଣଙ୍କ କାମ ସହ ମେଳ ଖାଉଥିବା ବିକଳ୍ପ ବାଛନ୍ତୁ।';

  @override
  String get authPathCreateTitle => 'ମୋ ଦୋକାନ ତିଆରି କରନ୍ତୁ';

  @override
  String get authPathCreateBody =>
      'ମୁଁ ଏହି ଦୋକାନର ମାଲିକ କିମ୍ବା ଏହାକୁ ସମ୍ଭାଳୁଛି।';

  @override
  String get authPathJoinTitle => 'ଗୋଟିଏ ଦୋକାନରେ ଯୋଗ ଦିଅନ୍ତୁ';

  @override
  String get authPathJoinBody => 'ମୁଁ ଏକ ବିଦ୍ୟମାନ ଦୋକାନରେ କାମ କରେ।';

  @override
  String get authBackTooltip => 'ପଛକୁ';

  @override
  String get authCreateStoreDialogTitle => 'ଦୋକାନ ତିଆରି କରନ୍ତୁ';

  @override
  String get authStoreNameDialogLabel => 'ଦୋକାନର ନାମ';

  @override
  String get authStoreNameDialogHint => 'ଯେପରି ମୋ ଜେନେରାଲ୍ ଷ୍ଟୋର୍';

  @override
  String get authCreate => 'ତିଆରି କରନ୍ତୁ';

  @override
  String get authPendingTitle => 'ଅନୁମୋଦନର ଅପେକ୍ଷା';

  @override
  String get authPendingHeading => 'ପ୍ରବେଶର ଅନୁମୋଦନ ବାକି ଅଛି';

  @override
  String get authPendingBody =>
      'ଯୋଗ ଦେବା ପାଇଁ ଆପଣଙ୍କ ଅନୁରୋଧ ଦୋକାନ ମାଲିକଙ୍କୁ ପଠାଯାଇଛି। ଅନୁମୋଦନ ମିଳିଲେ ଆପଣ ଦୋକାନ ବ୍ୟବହାର କରିପାରିବେ।';

  @override
  String authPendingStatusLine(String status, String date) {
    return 'ସ୍ଥିତି: $status • ଅନୁରୋଧ ସମୟ: $date';
  }

  @override
  String get authStatusPending => 'ଅପେକ୍ଷାରତ';

  @override
  String get authStatusApproved => 'ଅନୁମୋଦିତ';

  @override
  String get authStatusRejected => 'ଅସ୍ୱୀକୃତ';

  @override
  String get authStatusCancelled => 'ବାତିଲ୍';

  @override
  String get authRefreshStatus => 'ସ୍ଥିତି ରିଫ୍ରେସ୍ କରନ୍ତୁ';

  @override
  String get authCreateOwnStore => 'କିମ୍ବା ନିଜର ଦୋକାନ ତିଆରି କରନ୍ତୁ';

  @override
  String get authProfileTitle => 'ଆମେ ଆପଣଙ୍କୁ କ’ଣ ବୋଲି ଡାକିବୁ?';

  @override
  String get authProfileBody =>
      'ଏହି ନାମ ଆପଣଙ୍କ ଦୋକାନ ମାଲିକ ଏବଂ ଟିମ୍‌କୁ ଦେଖାଯିବ।';

  @override
  String get authNameRequired => 'ଆଗକୁ ବଢ଼ିବା ପାଇଁ ଆପଣଙ୍କ ନାମ ଲେଖନ୍ତୁ।';

  @override
  String get authNameTooLong => '100 କିମ୍ବା ତା’ଠାରୁ କମ୍ ଅକ୍ଷର ବ୍ୟବହାର କରନ୍ତୁ।';

  @override
  String get authMoreOptionsTooltip => 'ଅଧିକ ବିକଳ୍ପ';

  @override
  String get authNameLabel => 'ଆପଣଙ୍କ ନାମ';

  @override
  String get authNameHint => 'ରମେଶ କୁମାର';

  @override
  String get authContinue => 'ଆଗକୁ ବଢ଼ନ୍ତୁ';

  @override
  String authApproveTitle(String name) {
    return 'ଅନୁମୋଦନ କରନ୍ତୁ: $name';
  }

  @override
  String get authSelectRolesToAssign => 'କର୍ମଚାରୀଙ୍କ ପାଇଁ ଭୂମିକା ବାଛନ୍ତୁ:';

  @override
  String get authRoleRequired => 'ଅତି କମରେ ଗୋଟିଏ ଭୂମିକା ବାଛିବା ଆବଶ୍ୟକ';

  @override
  String get authApprove => 'ଅନୁମୋଦନ କରନ୍ତୁ';

  @override
  String authApproved(String name) {
    return 'ଅନୁମୋଦିତ: $name';
  }

  @override
  String get authRejectTitle => 'ପ୍ରବେଶ ଅନୁରୋଧ ଅସ୍ୱୀକାର କରିବେ କି?';

  @override
  String authRejectBody(String name, String phone) {
    return 'ଆପଣ ନିଶ୍ଚିତ କି ଏହି ଅନୁରୋଧ ଅସ୍ୱୀକାର କରିବେ: $name ($phone)?';
  }

  @override
  String get authReject => 'ଅସ୍ୱୀକାର କରନ୍ତୁ';

  @override
  String authRejected(String name) {
    return 'ଅନୁରୋଧ ଅସ୍ୱୀକାର କରାଗଲା: $name';
  }

  @override
  String authEditRolesTitle(String name) {
    return '$name ପାଇଁ ଭୂମିକା ବଦଳାନ୍ତୁ';
  }

  @override
  String get authSelectAssignedRoles => 'ଦିଆଯାଇଥିବା ଭୂମିକା ବାଛନ୍ତୁ:';

  @override
  String get authActiveStaffRoleRequired =>
      'ସକ୍ରିୟ କର୍ମଚାରୀଙ୍କର ଅତି କମରେ ଗୋଟିଏ ଭୂମିକା ଥିବା ଆବଶ୍ୟକ';

  @override
  String get authSaveRoles => 'ଭୂମିକା ସେଭ୍ କରନ୍ତୁ';

  @override
  String authRolesUpdated(String name) {
    return '$name ପାଇଁ ଭୂମିକା ବଦଳାଗଲା';
  }

  @override
  String get authSuspendTitle => 'କର୍ମଚାରୀଙ୍କୁ ନିଲମ୍ବିତ କରିବେ କି?';

  @override
  String authSuspendBody(String name) {
    return 'ଆପଣ ନିଶ୍ଚିତ କି ଏହି କର୍ମଚାରୀଙ୍କୁ ($name) ନିଲମ୍ବିତ କରିବେ? ପୁଣି ସକ୍ରିୟ ନକରିବା ପର୍ଯ୍ୟନ୍ତ ସେମାନେ ଦୋକାନରେ ପ୍ରବେଶ କରିପାରିବେ ନାହିଁ।';
  }

  @override
  String get authSuspend => 'ନିଲମ୍ବିତ କରନ୍ତୁ';

  @override
  String authSuspended(String name) {
    return 'ନିଲମ୍ବିତ: $name';
  }

  @override
  String authReactivated(String name) {
    return 'ପୁଣି ସକ୍ରିୟ ହେଲା: $name';
  }

  @override
  String get authJoinCodeCardTitle => 'ଦୋକାନ ଜଏନ୍ କୋଡ୍';

  @override
  String get authJoinCodeCardBody =>
      'ଆପଣଙ୍କ କର୍ମଚାରୀଙ୍କୁ ଏହି 6 ଅକ୍ଷରର କୋଡ୍ ଦିଅନ୍ତୁ, ଯେପରି ସେମାନେ ଏହି ଦୋକାନରେ ପ୍ରବେଶ ପାଇଁ ଅନୁରୋଧ କରିପାରିବେ।';

  @override
  String get authJoinCodeCopied => 'ଜଏନ୍ କୋଡ୍ କପି ହୋଇଗଲା!';

  @override
  String get authCopy => 'କପି କରନ୍ତୁ';

  @override
  String get authPendingRequests => 'ଅପେକ୍ଷାରତ ଅନୁରୋଧ';

  @override
  String get authNoPendingRequests => 'କୌଣସି ଅପେକ୍ଷାରତ ପ୍ରବେଶ ଅନୁରୋଧ ନାହିଁ।';

  @override
  String authRequestedLine(String phone, String date) {
    return '$phone • ଅନୁରୋଧ ସମୟ: $date';
  }

  @override
  String get authActiveStaff => 'ସକ୍ରିୟ କର୍ମଚାରୀ';

  @override
  String get authNoActiveStaff => 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ସକ୍ରିୟ କର୍ମଚାରୀ ନାହାଁନ୍ତି।';

  @override
  String get authEditRolesTooltip => 'ଭୂମିକା ବଦଳାନ୍ତୁ';

  @override
  String get authSuspendTooltip => 'କର୍ମଚାରୀଙ୍କୁ ନିଲମ୍ବିତ କରନ୍ତୁ';

  @override
  String get authSuspendedStaff => 'ନିଲମ୍ବିତ କର୍ମଚାରୀ';

  @override
  String authPriorRolesLine(String phone, String roles) {
    return '$phone • ପୂର୍ବ ଭୂମିକା: $roles';
  }

  @override
  String get authReactivate => 'ପୁଣି ସକ୍ରିୟ କରନ୍ତୁ';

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
  String get billingMenuSignOut => 'ସାଇନ୍ ଆଉଟ୍ କରନ୍ତୁ';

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
    return 'ଚାଲୁ ବିଲ୍ ($count)';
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
  String get ordersReservedWarning => 'Some of this stock is held for orders';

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
  String get billingQtyCustom => 'ନିଜ ପରିମାଣ';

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
  String get billingPayUpi => 'UPI କ୍ୟୁଆର୍';

  @override
  String get billingPayUpiHint => 'ଗ୍ରାହକଙ୍କ ସ୍କାନ୍ ପାଇଁ କ୍ୟୁଆର୍ କୋଡ୍ ଦେଖାନ୍ତୁ';

  @override
  String get billingPayUpiSetupRequired => 'UPI ସେଟଅପ୍ କରିବା ଦରକାର';

  @override
  String get billingPayUpiSetUp => 'ସେଟଅପ୍ କରନ୍ତୁ';

  @override
  String get billingPayUpiAskOwner => 'ମାଲିକଙ୍କୁ ସେଟଅପ୍ କରିବାକୁ କୁହନ୍ତୁ';

  @override
  String get billingPayUpiNotAdded => 'UPI has not been added';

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
  String get billingUpiQrSemantic => 'ଗ୍ରାହକଙ୍କ ଦେୟ ପାଇଁ UPI କ୍ୟୁଆର୍ କୋଡ୍';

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
    return 'ଆଗରୁ ଥିବା ଗ୍ରାହକ: $name';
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
    return '$name ପାଇଁ $amount ବାକି';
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
    return '$amount ହିସାବ ସରିଲା';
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
      'କ୍ୟୁଆର୍ କୋଡ୍ ତିଆରି କରିବାକୁ ଆପଣଙ୍କ ଦୋକାନର UPI ଆଇଡି ଏବଂ ନାମ ଲେଖନ୍ତୁ।';

  @override
  String get billingUpiIdLabel => 'UPI ଆଇଡି (VPA)';

  @override
  String get billingUpiIdHint => 'ଯେପରି store@icici ବା mobile@upi';

  @override
  String get billingUpiPayeeLabel => 'ଦୋକାନ / ପ୍ରାପକଙ୍କ ନାମ';

  @override
  String get billingUpiPayeeHint => 'ଯେପରି ଶର୍ମା ସୁପରମାର୍କେଟ୍';

  @override
  String get billingUpiSave => 'UPI ସେଟିଂସ୍ ସେଭ୍ କରନ୍ତୁ';

  @override
  String get billingUpiIdRequired => 'UPI ଆଇଡି ଲେଖିବା ଆବଶ୍ୟକ';

  @override
  String get billingUpiPayeeRequired => 'ପ୍ରାପକଙ୍କ ନାମ ଲେଖିବା ଆବଶ୍ୟକ';

  @override
  String get billingUpiProfileReloaded =>
      'ଦେୟ ବିବରଣୀ ଅନ୍ୟ ଜାଗାରୁ ବଦଳାଯାଇଥିଲା। ନୂଆ ବିବରଣୀ ଲୋଡ୍ ହୋଇଗଲା।';

  @override
  String get billingUpiProfileConflict =>
      'ବିବରଣୀ ବଦଳିଯାଇଛି। ଦୟାକରି ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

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
  String get billingUpiSaveFailed =>
      'UPI ସେଟିଂସ୍ ସେଭ୍ ହୋଇପାରିଲା ନାହିଁ। ଆପଣଙ୍କ କନେକ୍ସନ୍ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get billingSearchLoadFailed =>
      'ପ୍ରଡକ୍ଟ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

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
    return '$name ପାଇଁ ପୁଣି ସକ୍ରିୟ କରାଯାଇପାରିଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ରିଫ୍ରେସ୍ କରି ଦେଖନ୍ତୁ ଏହା ହୋଇଛି କି ନାହିଁ।';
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
  String get errStoreAccessDenied => 'ଏହି ଦୋକାନରେ ଆପଣଙ୍କର ପ୍ରବେଶ ଅନୁମତି ନାହିଁ।';

  @override
  String get errPermissionDenied =>
      'ଏହା କରିବାକୁ ଆପଣଙ୍କର ଅନୁମତି ନାହିଁ। ଦୋକାନ ମାଲିକଙ୍କୁ ପଚାରନ୍ତୁ।';

  @override
  String get errInvalidJoinCode =>
      'ଏହି ଜଏନ୍ କୋଡ୍ ସହ କୌଣସି ଦୋକାନ ମେଳ ଖାଉନାହିଁ। ଦୋକାନ ମାଲିକଙ୍କଠାରୁ ପଚାରି କୋଡ୍ ଯାଞ୍ଚ କରନ୍ତୁ।';

  @override
  String get errAlreadyStoreMember => 'ଆପଣ ଆଗରୁ ଏହି ଦୋକାନର ସଦସ୍ୟ ଅଟନ୍ତି।';

  @override
  String get errAccessRequestPending =>
      'ଏହି ଦୋକାନରେ ଯୋଗ ଦେବା ପାଇଁ ଆପଣଙ୍କ ଅନୁରୋଧ ଆଗରୁ ମାଲିକଙ୍କ ଅପେକ୍ଷାରେ ଅଛି।';

  @override
  String get errAccessRequestDecided =>
      'ଏହି ଅନୁରୋଧ ଆଗରୁ ଅନୁମୋଦିତ କିମ୍ବା ଅସ୍ୱୀକୃତ ହୋଇସାରିଛି। ନୂଆ ସ୍ଥିତି ଦେଖିବାକୁ ରିଫ୍ରେସ୍ କରନ୍ତୁ।';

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
      'ଏହାକୁ ଅନ୍ୟ କେହି ବଦଳାଇ ଦେଇଛନ୍ତି। ନୂଆ ବିବରଣୀ ଦେଖିବାକୁ ରିଫ୍ରେସ୍ କରନ୍ତୁ, ତା’ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get errIdempotencyConflict =>
      'ଏହି କାମ ଆଗରୁ ଚାଲିଛି କିମ୍ବା ସରିଛି। ଯାଞ୍ଚ କରିବାକୁ ରିଫ୍ରେସ୍ କରନ୍ତୁ।';

  @override
  String get errEmptyBill => 'ଚେକ୍‌ଆଉଟ୍ ପୂର୍ବରୁ ଅତି କମରେ ଗୋଟିଏ ଆଇଟମ୍ ଯୋଡ଼ନ୍ତୁ।';

  @override
  String get errCashTooLow => 'ପାଇଥିବା ନଗଦ ରାଶି ମୋଟ ଦେୟ ରାଶିଠାରୁ କମ୍।';

  @override
  String get errUpiNotConfigured =>
      'UPI ଦ୍ୱାରା ଦେୟ ନେବା ପୂର୍ବରୁ ଦୋକାନର UPI ବିବରଣୀ ସେଟଅପ୍ କରନ୍ତୁ।';

  @override
  String get errBillNotDraft => 'ଏହି ବିଲ୍ ସରିସାରିଛି ଏବଂ ବଦଳାଯାଇପାରିବ ନାହିଁ।';

  @override
  String get errCustomerPhoneConflict =>
      'ଏହି ଫୋନ୍ ନମ୍ବର ଅନ୍ୟ ଜଣେ ଗ୍ରାହକଙ୍କ ପାଖରେ ଆଗରୁ ଅଛି।';

  @override
  String get errInvalidCreditDueDate => 'ଆଜି ବା ଆଗାମୀ ଦିନର ଦେୟ ତାରିଖ ବାଛନ୍ତୁ।';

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
  String get customersSortRecentPurchase => 'ସାମ୍ପ୍ରତିକ କିଣା';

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
  String get customersNoPurchasesYet => 'ଏପର୍ଯ୍ୟନ୍ତ କିଛି କିଣି ନାହାଁନ୍ତି';

  @override
  String customersLastPurchase(String date) {
    return 'ଶେଷ ଥର କିଣିଥିଲେ: $date';
  }

  @override
  String customersCardOutstandingSemantic(String amount) {
    return '$amount ବାକି';
  }

  @override
  String customersCardOverdueSemantic(String amount) {
    return '$amount ସମୟସୀମା ପାର';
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
  String get homeBillsDescription => 'ପୁରୁଣା ବିଲ୍ ଏବଂ ଦେୟ';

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
  String get homeStaffDescription => 'ଦୋକାନର ପ୍ରବେଶ ସମ୍ଭାଳନ୍ତୁ';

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
      'ଆପଣଙ୍କ ପ୍ରବେଶ ଅନୁମତି ବଦଳାଇବାକୁ ଦୋକାନ ମାଲିକଙ୍କୁ କୁହନ୍ତୁ।';

  @override
  String get inventoryScanBarcodeTitle => 'ବାରକୋଡ୍ ସ୍କାନ୍ କରନ୍ତୁ';

  @override
  String get inventoryScanPackBarcodeTitle => 'ପ୍ୟାକ୍ ବାରକୋଡ୍ ସ୍କାନ୍ କରନ୍ତୁ';

  @override
  String get inventoryScanProduct => 'ପ୍ରଡକ୍ଟ ସ୍କାନ୍ କରନ୍ତୁ';

  @override
  String get inventoryScanPurpose => 'ପ୍ରଡକ୍ଟର ବାରକୋଡ୍ ସ୍କାନ୍ କରିବା';

  @override
  String get inventoryPostSaveTitle => 'ପ୍ରଡକ୍ଟ ସେଭ୍ ହୋଇଗଲା';

  @override
  String inventoryPostSaveBody(String name) {
    return '$name ପାଇଁ ଷ୍ଟକ୍ ଶୂନ୍ୟ ରହିବ, ଯେପର୍ଯ୍ୟନ୍ତ ଆପଣ ଆସିଥିବା ମାଲ ରେକର୍ଡ ନକରିଛନ୍ତି।';
  }

  @override
  String get inventoryAddStockNow => 'ଏବେ ଷ୍ଟକ୍ ଯୋଗ କରନ୍ତୁ';

  @override
  String get inventoryDone => 'ହୋଇଗଲା';

  @override
  String inventoryRestoredActive(String name) {
    return '“$name” ପୁଣି ସକ୍ରିୟ ହୋଇଗଲା';
  }

  @override
  String inventoryRestoreVersionConflict(String name) {
    return '“$name” ସ୍କାନ୍ କରିବା ପରେ ବଦଳାଯାଇଛି। ନୂଆ ବିବରଣୀ ଦେଖନ୍ତୁ ଏବଂ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';
  }

  @override
  String inventoryRestoreFailed(String error) {
    return 'ପ୍ରଡକ୍ଟକୁ ପୁଣି ସକ୍ରିୟ କରାଯାଇପାରିଲା ନାହିଁ: $error';
  }

  @override
  String get inventoryOfflineMutation =>
      'ଇନଭେଣ୍ଟୋରୀ ବଦଳାଇବା ପାଇଁ ଇଣ୍ଟରନେଟ୍ ଆବଶ୍ୟକ';

  @override
  String inventoryLastChecked(String time) {
    return 'ଶେଷ ଯାଞ୍ଚ $time';
  }

  @override
  String get inventoryDiscardTitle => 'ପରିବର୍ତ୍ତନ ଛାଡ଼ିଦେବେ କି?';

  @override
  String get inventoryDiscardBody =>
      'ଏହି ପ୍ରଡକ୍ଟରେ ଆପଣ କରିଥିବା ପରିବର୍ତ୍ତନ ସେଭ୍ ହୋଇନାହିଁ।';

  @override
  String get inventoryKeepEditing => 'ସମ୍ପାଦନା ଜାରି ରଖନ୍ତୁ';

  @override
  String get inventoryDiscard => 'ଛାଡ଼ିଦିଅନ୍ତୁ';

  @override
  String get inventoryStopCarryingTitle => 'ପ୍ରଡକ୍ଟ ବିକ୍ରି ବନ୍ଦ କରିବେ କି?';

  @override
  String inventoryStopCarryingBody(String name) {
    return '“$name” ଇନଭେଣ୍ଟୋରୀ ଓ ବିଲିଂରୁ ଲୁଚିଯିବ। ଏହାର ଷ୍ଟକ୍, ଇତିହାସ ଓ ବାରକୋଡ୍ ରହିବ, ଏବଂ ଆପଣ ଏହାକୁ ପରେ ପୁଣି ସକ୍ରିୟ କରିପାରିବେ।';
  }

  @override
  String get inventoryCancel => 'ବାତିଲ୍ କରନ୍ତୁ';

  @override
  String get inventoryMakeInactive => 'ନିଷ୍କ୍ରିୟ କରନ୍ତୁ';

  @override
  String get inventoryRestoreTitle => 'ପ୍ରଡକ୍ଟ ପୁଣି ସକ୍ରିୟ କରନ୍ତୁ';

  @override
  String get inventoryRestoreBody =>
      'ଏହି ପ୍ରଡକ୍ଟ ନିଷ୍କ୍ରିୟ ଅଛି। ଏହାକୁ ପୁଣି ସକ୍ରିୟ କରିବେ କି?';

  @override
  String get inventoryChangedSinceOpened =>
      'ଆପଣ ଖୋଲିବା ପରେ ଏହି ପ୍ରଡକ୍ଟ ବଦଳାଯାଇଛି। ଏହାକୁ ବନ୍ଦ କରନ୍ତୁ, ନୂଆ ବିବରଣୀ ଦେଖନ୍ତୁ ଏବଂ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get inventoryChangeBarcodeTitle => 'ବାରକୋଡ୍ ବଦଳାନ୍ତୁ';

  @override
  String inventoryBarcodeCurrent(String code) {
    return 'ବର୍ତ୍ତମାନର: $code';
  }

  @override
  String get inventoryNewBarcodeLabel => 'ନୂଆ ବାରକୋଡ୍';

  @override
  String get inventoryScanBarcodeTooltip => 'ବାରକୋଡ୍ ସ୍କାନ୍ କରନ୍ତୁ';

  @override
  String inventoryChangeBarcodeWarning(String name) {
    return 'ବର୍ତ୍ତମାନର କୋଡ୍ ଆଉ “$name” କୁ ଚିହ୍ନାଇବ ନାହିଁ ଏବଂ ଅନ୍ୟ ପ୍ରଡକ୍ଟକୁ ଦିଆଯାଇପାରିବ। ପୁରୁଣା ବିଲ୍ ବଦଳିବ ନାହିଁ। ଏହା ତୁରନ୍ତ ସେଭ୍ ହୁଏ।';
  }

  @override
  String get inventoryRemoveBarcode => 'ବାରକୋଡ୍ ହଟାନ୍ତୁ';

  @override
  String get inventoryDeletePermanently => 'ସବୁଦିନ ପାଇଁ ହଟାନ୍ତୁ';

  @override
  String get inventoryDeleteConfirmTitle => 'ସବୁଦିନ ପାଇଁ ହଟାଇବେ କି?';

  @override
  String inventoryDeleteConfirmBody(String name) {
    return 'କେବଳ ସେହି ପ୍ରଡକ୍ଟ ସବୁଦିନ ପାଇଁ ହଟାଯାଇପାରିବ ଯାହାର କେବେ ଷ୍ଟକ୍ ହୋଇନାହିଁ ଏବଂ ଯାହା କେବେ ବିଲ୍‌ରେ ଆସିନାହିଁ।\n\nଆପଣ ନିଶ୍ଚିତ କି “$name” ସବୁଦିନ ପାଇଁ ହଟାଇବେ? ଏହାକୁ ଫେରାଇ ହେବ ନାହିଁ।';
  }

  @override
  String get inventoryCannotDeleteTitle => 'ପ୍ରଡକ୍ଟ ହଟାଯାଇପାରିବ ନାହିଁ';

  @override
  String inventoryCannotDeleteBody(String name) {
    return '“$name” ସବୁଦିନ ପାଇଁ ହଟାଯାଇପାରିବ ନାହିଁ।';
  }

  @override
  String get inventoryCannotDeleteDefaultReason =>
      'ଏଥିରେ ଷ୍ଟକ୍ ଅଛି କିମ୍ବା ରେକର୍ଡ ହୋଇଥିବା ଇତିହାସ ଅଛି।';

  @override
  String get inventoryCannotDeleteAdvice =>
      'ଏହା ବଦଳରେ ଏହାକୁ ନିଷ୍କ୍ରିୟ କରନ୍ତୁ, ଏହା ଇନଭେଣ୍ଟୋରୀ ଓ ବିଲିଂରୁ ଲୁଚିଯିବ ଏବଂ ଏହାର ଇତିହାସ ରହିବ।';

  @override
  String get inventoryBlockerStock => 'ଏହି ପ୍ରଡକ୍ଟର ଏବେ ବି ଷ୍ଟକ୍ ଅଛି।';

  @override
  String get inventoryBlockerLedger =>
      'ଷ୍ଟକ୍ ଆସିବା-ଯିବା ଆଗରୁ ରେକର୍ଡ ହୋଇସାରିଛି।';

  @override
  String get inventoryBlockerBill => 'ଏହି ପ୍ରଡକ୍ଟ କୌଣସି ବିଲ୍‌ରେ ଅଛି।';

  @override
  String get inventoryBlockerOther => 'ଏହି ପ୍ରଡକ୍ଟର ରେକର୍ଡ ହୋଇଥିବା ଇତିହାସ ଅଛି।';

  @override
  String get inventoryLoadMoreFailed =>
      'ଅଧିକ ପ୍ରଡକ୍ଟ ଲୋଡ୍ ହେଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get inventoryAddProduct => 'ପ୍ରଡକ୍ଟ ଯୋଗ କରନ୍ତୁ';

  @override
  String get inventorySearchHint => 'ଇନଭେଣ୍ଟୋରୀରେ ଖୋଜନ୍ତୁ';

  @override
  String get inventoryInactiveProductsTooltip => 'ନିଷ୍କ୍ରିୟ ପ୍ରଡକ୍ଟ';

  @override
  String get inventoryLoadMore => 'ଅଧିକ ପ୍ରଡକ୍ଟ ଦେଖାନ୍ତୁ';

  @override
  String get inventoryLoadFailed =>
      'ଇନଭେଣ୍ଟୋରୀ ଲୋଡ୍ ହେଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get inventoryRetry => 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get inventoryPackUnavailable => 'ଏହି ପ୍ୟାକ୍ ଆଉ ଉପଲବ୍ଧ ନାହିଁ';

  @override
  String get inventoryPackNotSold => 'ଏହି ପ୍ୟାକ୍ ବର୍ତ୍ତମାନ ବିକ୍ରି ହେଉନାହିଁ';

  @override
  String inventoryNoMatch(String query) {
    return '\"$query\" ସହ କୌଣସି ପ୍ରଡକ୍ଟ ମେଳ ଖାଉନାହିଁ';
  }

  @override
  String get inventoryCheckSpelling =>
      'ବନାନ ଯାଞ୍ଚ କରନ୍ତୁ କିମ୍ବା ଅନ୍ୟ ନାମ ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get inventoryNoProducts => 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ପ୍ରଡକ୍ଟ ନାହିଁ';

  @override
  String get inventoryAddFirst => 'ଆପଣଙ୍କ ପ୍ରଥମ ପ୍ରଡକ୍ଟ ଯୋଗ କରନ୍ତୁ';

  @override
  String get inventoryEmptyReadOnly =>
      'ଏହି ଦୋକାନରେ ଯୋଗ ହୋଇଥିବା ପ୍ରଡକ୍ଟ ଏଠାରେ ଦେଖାଯିବ।';

  @override
  String get inventoryLowStock => 'ଷ୍ଟକ୍ କମ୍ ଅଛି';

  @override
  String get inventoryStockHistoryTooltip => 'ଷ୍ଟକ୍ ଇତିହାସ';

  @override
  String get inventoryAddCorrectStockTooltip =>
      'ଷ୍ଟକ୍ ଯୋଗ କରନ୍ତୁ କିମ୍ବା ସଂଶୋଧନ କରନ୍ତୁ';

  @override
  String inventoryDeactivateFailed(String error) {
    return 'ପ୍ରଡକ୍ଟକୁ ନିଷ୍କ୍ରିୟ କରାଯାଇପାରିଲା ନାହିଁ: $error';
  }

  @override
  String inventoryPhotoSelectFailed(String error) {
    return 'ଫଟୋ ବାଛିହେଲା ନାହିଁ: $error';
  }

  @override
  String get inventoryProductSavedPhotosFailed =>
      'ପ୍ରଡକ୍ଟ ସେଭ୍ ହୋଇଗଲା। କିଛି ଫଟୋ ଅପଲୋଡ୍ ହେଲା ନାହିଁ — ପୁଣି ଚେଷ୍ଟା ଦବାନ୍ତୁ କିମ୍ବା ସେଗୁଡ଼ିକ ବାଦ୍ ଦେବାକୁ ବାହାରି ଯାଆନ୍ତୁ।';

  @override
  String get inventoryProductSavedSnack => 'ପ୍ରଡକ୍ଟ ସେଭ୍ ହୋଇଗଲା';

  @override
  String get inventoryFormVersionConflict =>
      'ଅନ୍ୟ କେହି ଏହି ପ୍ରଡକ୍ଟ ବଦଳାଇ ଦେଇଛନ୍ତି। ତଳେ ସେଭ୍ ହୋଇଥିବା ନୂଆ ବିବରଣୀ ଦେଖନ୍ତୁ, ତା’ପରେ ପୁଣି ସେଭ୍ କରନ୍ତୁ।';

  @override
  String inventorySaveFailed(String error) {
    return 'ପ୍ରଡକ୍ଟ ସେଭ୍ ହେଲା ନାହିଁ: $error';
  }

  @override
  String inventoryNowInactive(String name) {
    return '“$name” ଏବେ ନିଷ୍କ୍ରିୟ ହୋଇଗଲା';
  }

  @override
  String inventoryDeletedPermanently(String name) {
    return '“$name” ସବୁଦିନ ପାଇଁ ହଟାଗଲା';
  }

  @override
  String inventoryDeleteFailed(String error) {
    return 'ପ୍ରଡକ୍ଟ ହଟାଯାଇପାରିଲା ନାହିଁ: $error';
  }

  @override
  String get inventoryBarcodeRemoved => 'ବାରକୋଡ୍ ହଟାଗଲା';

  @override
  String get inventoryBarcodeChanged => 'ବାରକୋଡ୍ ବଦଳାଗଲା';

  @override
  String inventoryBarcodeChangeFailed(String error) {
    return 'ବାରକୋଡ୍ ବଦଳାଯାଇପାରିଲା ନାହିଁ: $error';
  }

  @override
  String inventoryStoppedSelling(String name) {
    return '$name ବିକ୍ରି ବନ୍ଦ କରାଗଲା';
  }

  @override
  String get inventoryThisOption => 'ଏହି ଉପାୟ';

  @override
  String get inventoryLatestSaved => 'ସେଭ୍ ହୋଇଥିବା ନୂଆ ବିବରଣୀ';

  @override
  String inventoryLatestLine(String name, String price) {
    return '$name · $price';
  }

  @override
  String get inventoryKeepMyEdits => 'ମୋ ପରିବର୍ତ୍ତନ ରଖନ୍ତୁ';

  @override
  String get inventoryLoadLatest => 'ନୂଆ ବିବରଣୀ ଲୋଡ୍ କରନ୍ତୁ';

  @override
  String get inventoryBackToDetailsTooltip => 'ପ୍ରଡକ୍ଟ ବିବରଣୀକୁ ଫେରନ୍ତୁ';

  @override
  String get inventoryEditProduct => 'ପ୍ରଡକ୍ଟ ସମ୍ପାଦନା କରନ୍ତୁ';

  @override
  String get inventoryStopCarryingTooltip => 'ପ୍ରଡକ୍ଟ ବିକ୍ରି ବନ୍ଦ କରନ୍ତୁ';

  @override
  String get inventoryStepDetails => 'ପର୍ଯ୍ୟାୟ 1 / 2 · ପ୍ରଡକ୍ଟ ବିବରଣୀ';

  @override
  String get inventoryStepSelling => 'ପର୍ଯ୍ୟାୟ 2 / 2 · ବିକ୍ରି ଉପାୟ';

  @override
  String get inventoryChange => 'ବଦଳାନ୍ତୁ';

  @override
  String get inventoryOk => 'ଠିକ୍ ଅଛି';

  @override
  String get inventoryAmountInvalid => '40 କିମ୍ବା 40.50 ପରି ରାଶି ଲେଖନ୍ତୁ';

  @override
  String get inventoryPriceRequired => 'ବିକ୍ରି ଦାମ ଆବଶ୍ୟକ';

  @override
  String get inventoryQuantityRequired => 'ପରିମାଣ ଆବଶ୍ୟକ';

  @override
  String get inventoryQuantityInvalid => '0 ଠାରୁ ଅଧିକ ସଠିକ୍ ପରିମାଣ ଲେଖନ୍ତୁ';

  @override
  String get inventoryPackNameRequired => 'ପ୍ୟାକ୍ ନାମ ଆବଶ୍ୟକ';

  @override
  String get inventoryBarcodeInUse => 'ଏହି ବାରକୋଡ୍ ଆଗରୁ ବ୍ୟବହାରରେ ଅଛି';

  @override
  String get inventoryUnitItem => 'ଆଇଟମ୍';

  @override
  String get inventoryUnitItems => 'ଆଇଟମ୍';

  @override
  String get inventoryUnitLitre => 'ଲିଟର';

  @override
  String inventoryItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ଆଇଟମ୍',
      one: '1 ଆଇଟମ୍',
    );
    return '$_temp0';
  }

  @override
  String inventoryCurrentStock(String stock) {
    return 'ବର୍ତ୍ତମାନର ଷ୍ଟକ୍: $stock';
  }

  @override
  String inventoryCostPerItem(String price) {
    return '$price/ଆଇଟମ୍';
  }

  @override
  String inventoryCostPerLitre(String price) {
    return '$price/ଲିଟର';
  }

  @override
  String get inventoryRecountTitle => 'ଷ୍ଟକ୍ ଗଣିବା ଉପାୟ ବଦଳାଇବେ କି?';

  @override
  String get inventoryRecountBody =>
      'ଏହି ପ୍ରଡକ୍ଟ ପାଇଁ ଆପଣ ଯୋଡ଼ିଥିବା ପ୍ୟାକ୍ ସାଇଜ୍ ଏବଂ ବିକ୍ରିର ଅନ୍ୟ ଉପାୟ ହଟାଯିବ।';

  @override
  String get inventoryNameRequired => 'ନାମ ଆବଶ୍ୟକ';

  @override
  String get inventoryWhyLockedTitle => 'ଏହା କାହିଁକି ବଦଳାଯାଇପାରିବ ନାହିଁ?';

  @override
  String get inventoryWhyLockedBody =>
      'ପୂର୍ବ ଷ୍ଟକ୍ ଏବଂ ବିକ୍ରି ଏହି ଏକକରେ ରେକର୍ଡ ହୋଇଛି। ଏହାକୁ ବଦଳାଇଲେ ସେହି ପରିମାଣ ଭୁଲ ହୋଇଯିବ। ଯଦି ପୂର୍ବ ଏକକ ଭୁଲ ଥିଲା, ତେବେ ନୂଆ ପ୍ରଡକ୍ଟ ତିଆରି କରନ୍ତୁ।';

  @override
  String get inventoryProductNameLabel => 'ପ୍ରଡକ୍ଟର ନାମ';

  @override
  String get inventoryBarcodeOptionalLabel => 'ବାରକୋଡ୍ (ଇଚ୍ଛାଧୀନ)';

  @override
  String get inventoryCategoryLabel => 'ବର୍ଗ (ଇଚ୍ଛାଧୀନ)';

  @override
  String get inventoryAddPhoto => 'ପ୍ରଡକ୍ଟର ଫଟୋ ଯୋଡ଼ନ୍ତୁ';

  @override
  String get inventoryChangePhoto => 'ପ୍ରଡକ୍ଟର ଫଟୋ ବଦଳାନ୍ତୁ';

  @override
  String get inventoryHowCounted => 'ଷ୍ଟକ୍ କିପରି ଗଣାଯାଏ?';

  @override
  String get inventoryWhy => 'କାହିଁକି?';

  @override
  String get inventoryLockedBecauseSaved =>
      'ଏହା ଲକ୍ ଅଛି କାରଣ ପ୍ରଡକ୍ଟ ଆଗରୁ ସେଭ୍ ହୋଇସାରିଛି।';

  @override
  String get inventoryByItem => 'ଆଇଟମ୍ ଅନୁସାରେ';

  @override
  String get inventoryByWeight => 'ଓଜନ ଅନୁସାରେ';

  @override
  String get inventoryByVolume => 'ଆୟତନ ଅନୁସାରେ';

  @override
  String get inventoryHintPiece => 'ଆଇଟମ୍ ଗୋଟି ଗୋଟି କରି ଗଣାଯାଏ';

  @override
  String get inventoryHintGram => 'ଓଜନ ଗ୍ରାମ୍‌ରେ ରଖାଯାଏ';

  @override
  String get inventoryHintMillilitre => 'ଆୟତନ ମିଲିଲିଟରରେ ରଖାଯାଏ';

  @override
  String get inventoryNextSelling => 'ପରବର୍ତ୍ତୀ: ବିକ୍ରି ଉପାୟ';

  @override
  String get inventoryHowSell => 'ଆପଣ ଏହାକୁ କିପରି ବିକ୍ରି କରନ୍ତି?';

  @override
  String get inventoryModeLoose => 'ଖୋଲା ପରିମାଣ';

  @override
  String get inventoryModeLooseDesc => 'ଯେକୌଣସି ପରିମାଣ';

  @override
  String get inventoryModeLooseVolumeOff =>
      'ଖୋଲାରେ ଆୟତନ ଅନୁସାରେ ବିକ୍ରି ଏପର୍ଯ୍ୟନ୍ତ ଚାଲୁ ହୋଇନାହିଁ';

  @override
  String get inventoryModeFixed => 'କେବଳ ନିର୍ଦ୍ଦିଷ୍ଟ ପ୍ୟାକ୍';

  @override
  String get inventoryModeFixedDesc => 'କେବଳ ସିଲ୍ ହୋଇଥିବା ପ୍ୟାକ୍';

  @override
  String inventoryModeSemantics(String title, String description) {
    return '$title। $description';
  }

  @override
  String get inventoryPriceLabelItem => 'ପ୍ରତି ଆଇଟମ୍ ବିକ୍ରି ଦାମ';

  @override
  String get inventoryPriceBasisHeading => 'ଦାମର ଆଧାର';

  @override
  String get inventoryCustom => 'ନିଜ ପରିମାଣ';

  @override
  String get inventoryCustomBasisLabel => 'ଦାମର ଆଧାର ପାଇଁ ନିଜ ପରିମାଣ';

  @override
  String inventoryPriceLabelBasis(String basis) {
    return '$basis ପାଇଁ ବିକ୍ରି ଦାମ';
  }

  @override
  String get inventoryPackNameLabel => 'ପ୍ୟାକ୍ ନାମ';

  @override
  String get inventoryPackNameHint => 'ଯେପରି 500 g ପାଉଚ୍, 1 kg ବ୍ୟାଗ୍';

  @override
  String get inventoryPackContains => 'ପ୍ୟାକ୍‌ରେ କେତେ ଅଛି';

  @override
  String get inventoryPriceLabelPack => 'ପ୍ରତି ପ୍ୟାକ୍ ବିକ୍ରି ଦାମ';

  @override
  String get inventoryPackBarcodeLabel => 'ପ୍ୟାକ୍ ବାରକୋଡ୍ (ଇଚ୍ଛାଧୀନ)';

  @override
  String get inventoryCostLabel => 'ଅନୁମାନିତ କିଣା ଦାମ (ଇଚ୍ଛାଧୀନ)';

  @override
  String get inventoryCostHelperItem => '1 ଆଇଟମ୍ ପାଇଁ କିଣା ଦାମ';

  @override
  String inventoryCostHelperBasis(String basis) {
    return '$basis ପାଇଁ କିଣା ଦାମ';
  }

  @override
  String inventoryCostHelperPackNamed(String name) {
    return 'ଏହି $name ପାଇଁ କିଣା ଦାମ';
  }

  @override
  String get inventoryCostHelperPack => 'ଏହି ପ୍ୟାକ୍ ପାଇଁ କିଣା ଦାମ';

  @override
  String get inventoryCostCleared =>
      'କିଣା ଦାମର ଅନୁମାନ ହଟାଗଲା କାରଣ ଏହାର ପରିମାଣ ଆଧାର ବଦଳିଗଲା।';

  @override
  String get inventoryLowStockLabel => 'କମ୍ ଷ୍ଟକ୍ ଆଲର୍ଟ ସୀମା (ଇଚ୍ଛାଧୀନ)';

  @override
  String get inventorySavingProduct => 'ପ୍ରଡକ୍ଟ ସେଭ୍ ହେଉଛି';

  @override
  String get inventorySaveProduct => 'ପ୍ରଡକ୍ଟ ସେଭ୍ କରନ୍ତୁ';

  @override
  String inventorySummaryItem(String price) {
    return 'ଗ୍ରାହକ 1 ଆଇଟମ୍ କିଣନ୍ତି · ପ୍ରତି ଆଇଟମ୍ $price · ଆଇଟମ୍ ହିସାବରେ ଷ୍ଟକ୍ ରଖାଯାଏ';
  }

  @override
  String inventoryPerQuantity(String quantity) {
    return 'ପ୍ରତି $quantity';
  }

  @override
  String inventoryContainsItems(num count, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ଏଥିରେ $amount ଆଇଟମ୍ ଅଛି',
      one: 'ଏଥିରେ $amount ଆଇଟମ୍ ଅଛି',
    );
    return '$_temp0';
  }

  @override
  String inventoryContainsUnit(String amount, String unit) {
    return 'ଏଥିରେ $amount $unit ଅଛି';
  }

  @override
  String get inventoryWaysToSell => 'ବିକ୍ରି ଉପାୟ';

  @override
  String inventoryWaysOn(int on) {
    return '$on ଚାଲୁ';
  }

  @override
  String inventoryWaysOnOff(int on, int off) {
    return '$on ଚାଲୁ · $off ବନ୍ଦ';
  }

  @override
  String get inventoryMustStayOn =>
      'ବିକ୍ରିର ଅତି କମରେ ଗୋଟିଏ ଉପାୟ ଚାଲୁ ରହିବା ଜରୁରୀ';

  @override
  String get inventoryAddPackOption => 'ପ୍ୟାକ୍ ସାଇଜ୍ କିମ୍ବା ଅନ୍ୟ ଉପାୟ ଯୋଡ଼ନ୍ତୁ';

  @override
  String get inventoryAddAnotherOption =>
      'ଆଉ ଗୋଟିଏ ପ୍ୟାକ୍ ସାଇଜ୍ କିମ୍ବା ବିକ୍ରି ଉପାୟ ଯୋଡ଼ନ୍ତୁ';

  @override
  String inventoryEditNamedTooltip(String name) {
    return '$name ସମ୍ପାଦନା କରନ୍ତୁ';
  }

  @override
  String inventoryRemoveNamedTooltip(String name) {
    return '$name ହଟାନ୍ତୁ';
  }

  @override
  String inventorySellNamed(String name) {
    return '$name ବିକ୍ରି କରନ୍ତୁ';
  }

  @override
  String inventoryPackDetail(String price, String contains) {
    return '$price · $contains';
  }

  @override
  String inventoryPackDetailNotSold(String price, String contains) {
    return '$price · $contains · ବିକ୍ରି ବନ୍ଦ';
  }

  @override
  String inventoryDefaultDetailLoose(String price, String basis) {
    return '$basis ପାଇଁ $price';
  }

  @override
  String inventoryDefaultDetailEach(String price) {
    return 'ପ୍ରତି ଆଇଟମ୍ $price';
  }

  @override
  String get inventoryPackSheetAddTitle =>
      'ପ୍ୟାକ୍ ସାଇଜ୍ କିମ୍ବା ବିକ୍ରି ଉପାୟ ଯୋଡ଼ନ୍ତୁ';

  @override
  String get inventoryPackSheetEditTitle => 'ପ୍ୟାକ୍ ସାଇଜ୍ ସମ୍ପାଦନା କରନ୍ତୁ';

  @override
  String get inventoryOptionNameLabel => 'ଉପାୟର ନାମ';

  @override
  String get inventoryOptionNameHint => 'ଯେପରି 5 kg ବ୍ୟାଗ୍, 10 ର ପ୍ୟାକେଟ୍';

  @override
  String get inventoryPackExists => 'ଏହି ନାମର ପ୍ୟାକ୍ ଆଗରୁ ଅଛି';

  @override
  String get inventoryContainsAmountLabel => 'ପ୍ୟାକ୍‌ରେ ପରିମାଣ';

  @override
  String get inventorySellingPriceLabel => 'ବିକ୍ରି ଦାମ';

  @override
  String get inventoryPackMinItems => 'ପ୍ୟାକ୍‌ରେ ଅତି କମରେ 2 ଆଇଟମ୍ ଥିବା ଜରୁରୀ';

  @override
  String inventoryConsequenceItems(num count, String name, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '1 $name ବିକ୍ରି ହେଲେ ଷ୍ଟକ୍‌ରୁ $amount ଆଇଟମ୍ କମେ',
      one: '1 $name ବିକ୍ରି ହେଲେ ଷ୍ଟକ୍‌ରୁ $amount ଆଇଟମ୍ କମେ',
    );
    return '$_temp0';
  }

  @override
  String inventoryConsequenceUnit(String name, String amount, String unit) {
    return '1 $name ବିକ୍ରି ହେଲେ ଷ୍ଟକ୍‌ରୁ $amount $unit କମେ';
  }

  @override
  String get inventoryAddOption => 'ଉପାୟ ଯୋଡ଼ନ୍ତୁ';

  @override
  String get inventorySaveOption => 'ଉପାୟ ସେଭ୍ କରନ୍ତୁ';

  @override
  String get inventoryTakePhoto => 'ଫଟୋ ଉଠାନ୍ତୁ';

  @override
  String get inventoryChooseGallery => 'ଗ୍ୟାଲେରୀରୁ ବାଛନ୍ତୁ';

  @override
  String get inventoryCameraUnavailable =>
      'କ୍ୟାମେରା ଉପଲବ୍ଧ ନାହିଁ। ଏହା ବଦଳରେ ଗ୍ୟାଲେରୀରୁ ବାଛନ୍ତୁ।';

  @override
  String get inventoryPhotosUnavailable =>
      'ଆପଣଙ୍କ ଫଟୋ ଖୋଲାଯାଇପାରିଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get inventoryPhotoAdvice =>
      'ପ୍ୟାକ୍‌ର ସାମ୍ନା ଭାଗର ସ୍ପଷ୍ଟ ଓ ଭଲ ଆଲୁଅର ଫଟୋ ଏହି ପ୍ରଡକ୍ଟକୁ ଚିହ୍ନିବା ସହଜ କରେ।';

  @override
  String get inventoryUseAnyway => 'ତଥାପି ବ୍ୟବହାର କରନ୍ତୁ';

  @override
  String get inventoryRetake => 'ପୁଣି ଉଠାନ୍ତୁ';

  @override
  String get inventoryChooseAnother => 'ଅନ୍ୟଟି ବାଛନ୍ତୁ';

  @override
  String get inventoryMainPhotoFailed =>
      'ମୁଖ୍ୟ ଫଟୋ ବଦଳାଯାଇପାରିଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get inventoryDeletePhotoTitle => 'ଏହି ଫଟୋ ହଟାଇବେ କି?';

  @override
  String get inventoryDeletePhotoBody => 'ଏହି ଫଟୋ ଏହି ପ୍ରଡକ୍ଟରୁ ତୁରନ୍ତ ହଟାଯିବ।';

  @override
  String get inventoryDelete => 'ହଟାନ୍ତୁ';

  @override
  String get inventoryPhotos => 'ଫଟୋ';

  @override
  String get inventoryPhotosHint =>
      'ପ୍ୟାକ୍‌ର ସାମ୍ନା ଭାଗ, ପୂରା ଫ୍ରେମ୍‌ରେ, ସମ୍ଭବ ହେଲେ ସରଳ ପଛପଟରେ।';

  @override
  String get inventoryNoPhotos => 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ଫଟୋ ନାହିଁ।';

  @override
  String get inventoryAddPhotoSemantics => 'ଫଟୋ ଯୋଡ଼ନ୍ତୁ';

  @override
  String get inventoryAddShort => 'ଯୋଡ଼ନ୍ତୁ';

  @override
  String get inventoryProductPhotoSemantics => 'ପ୍ରଡକ୍ଟର ଫଟୋ';

  @override
  String get inventoryRetryUploadTooltip => 'ଅପଲୋଡ୍ ପୁଣି କରନ୍ତୁ';

  @override
  String get inventoryMakeMainTooltip => 'ମୁଖ୍ୟ ଫଟୋ କରନ୍ତୁ';

  @override
  String get inventoryDeletePhotoTooltip => 'ଫଟୋ ହଟାନ୍ତୁ';

  @override
  String get inventoryNotUploaded => 'ଅପଲୋଡ୍ ହେଲା ନାହିଁ, ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ';

  @override
  String get inventoryCostDecimals =>
      'କିଣା ଦାମରେ 2 ରୁ ଅଧିକ ଦଶମିକ ଅଙ୍କ ରହିପାରିବ ନାହିଁ';

  @override
  String get inventoryCostInvalid =>
      'ସଠିକ୍ ରାଶି ଲେଖନ୍ତୁ (0 କିମ୍ବା ତା’ଠାରୁ ଅଧିକ)';

  @override
  String get inventoryAmountTooLarge => 'ରାଶି ବହୁତ ଅଧିକ';

  @override
  String get inventoryEnterQuantity => 'ଦୟାକରି ପରିମାଣ ଲେଖନ୍ତୁ';

  @override
  String inventoryStockReceived(String quantity, String total) {
    return 'ଷ୍ଟକ୍ ଗ୍ରହଣ ହେଲା: $quantity (ମୋଟ: $total)';
  }

  @override
  String inventoryStockReceivedUpdated(String total) {
    return 'ଷ୍ଟକ୍ ଗ୍ରହଣ ହେଲା: ଅପଡେଟ୍ ହୋଇଗଲା (ମୋଟ: $total)';
  }

  @override
  String inventoryReceiveFailed(String error) {
    return 'ଷ୍ଟକ୍ ଗ୍ରହଣ ହେଲା ନାହିଁ: $error';
  }

  @override
  String inventoryReceiveQuantity(String quantity) {
    return '$quantity ଗ୍ରହଣ କରନ୍ତୁ';
  }

  @override
  String get inventoryReceiveStock => 'ଷ୍ଟକ୍ ଗ୍ରହଣ କରନ୍ତୁ';

  @override
  String get inventoryReceivedAs => 'କେଉଁ ରୂପରେ ଗ୍ରହଣ ହେଲା';

  @override
  String get inventoryCustomAmount => 'ନିଜ ପରିମାଣ';

  @override
  String get inventoryNumberOfPacks => 'ପ୍ୟାକ୍ ସଂଖ୍ୟା';

  @override
  String get inventoryQuantityLabel => 'ପରିମାଣ';

  @override
  String get inventoryUnitLabel => 'ଏକକ';

  @override
  String get inventoryTotalCostLabel => 'ମୋଟ କିଣା ଦାମ (₹)';

  @override
  String get inventoryTotalCostRequired => 'ମୋଟ କିଣା ଦାମ ଆବଶ୍ୟକ';

  @override
  String inventoryReceiptSellingPriceLabel(String option) {
    return '$option ପାଇଁ ବିକ୍ରି ଦାମ';
  }

  @override
  String inventoryReceiptSellingPriceHistory(String price, String basis) {
    return 'ବିକ୍ରି ଦାମ: $basis ପାଇଁ $price';
  }

  @override
  String get inventoryReceiptSummary => 'ପ୍ରାପ୍ତିର ସାରାଂଶ';

  @override
  String inventoryAddsToStock(String quantity) {
    return 'ଷ୍ଟକ୍‌ରେ $quantity ଯୋଡ଼ିବ';
  }

  @override
  String inventoryTotalCost(String cost) {
    return 'ମୋଟ କିଣା ଦାମ: $cost';
  }

  @override
  String inventoryUnitCost(String cost) {
    return 'ପ୍ରତି ଏକକ କିଣା ଦାମ: $cost';
  }

  @override
  String get inventoryCorrectInstead => 'ଏହା ବଦଳରେ ଷ୍ଟକ୍ ସଂଶୋଧନ କରନ୍ତୁ';

  @override
  String get inventoryCorrectStock => 'ଷ୍ଟକ୍ ସଂଶୋଧନ କରନ୍ତୁ';

  @override
  String get inventoryCloseTooltip => 'ବନ୍ଦ କରନ୍ତୁ';

  @override
  String get inventoryIncrease => 'ବଢ଼ାନ୍ତୁ';

  @override
  String get inventoryDecrease => 'କମାନ୍ତୁ';

  @override
  String get inventoryCorrectionAmountLabel => 'ସଂଶୋଧନ ପରିମାଣ';

  @override
  String get inventoryCorrectionReasonLabel => 'ସଂଶୋଧନର କାରଣ *';

  @override
  String get inventoryCorrectionReasonHint =>
      'ଯେପରି ଗଣନାରେ ଫରକ, ଢଳିପଡ଼ିବା, ପ୍ୟାକ୍ ଖରାପ';

  @override
  String inventoryCorrectionSummaryIncrease(String amount, String unit) {
    return 'ଷ୍ଟକ୍ $amount $unit ବଢ଼ାନ୍ତୁ';
  }

  @override
  String inventoryCorrectionSummaryDecrease(String amount, String unit) {
    return 'ଷ୍ଟକ୍ $amount $unit କମାନ୍ତୁ';
  }

  @override
  String get inventoryReasonRequired => 'କାରଣ ଦେବା ଆବଶ୍ୟକ';

  @override
  String get inventoryEnterValidQuantity => 'ସଠିକ୍ ପରିମାଣ ଲେଖନ୍ତୁ';

  @override
  String inventoryCorrectFailed(String error) {
    return 'ଷ୍ଟକ୍ ସଂଶୋଧନ ହେଲା ନାହିଁ: $error';
  }

  @override
  String get inventorySaveCorrection => 'ସଂଶୋଧନ ସେଭ୍ କରନ୍ତୁ';

  @override
  String get inventoryRefreshLedgerTooltip => 'ଷ୍ଟକ୍ ଇତିହାସ ରିଫ୍ରେସ୍ କରନ୍ତୁ';

  @override
  String get inventoryNoMovements =>
      'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ଷ୍ଟକ୍ ଆସିବା-ଯିବା ରେକର୍ଡ ହୋଇନାହିଁ';

  @override
  String get inventoryTxOpening => 'ପ୍ରାରମ୍ଭିକ';

  @override
  String get inventoryTxAddition => 'ଯୋଡ଼ାଗଲା';

  @override
  String get inventoryTxCorrection => 'ସଂଶୋଧନ';

  @override
  String get inventoryTxSale => 'ବିକ୍ରି';

  @override
  String get inventoryInactiveTitle => 'ନିଷ୍କ୍ରିୟ ପ୍ରଡକ୍ଟ';

  @override
  String get inventoryRestore => 'ପୁଣି ସକ୍ରିୟ କରନ୍ତୁ';

  @override
  String get inventoryLedgerLoadFailed =>
      'ଷ୍ଟକ୍ ଇତିହାସ ଲୋଡ୍ ହେଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String inventorySuggestionVerified(
    String source,
    String confidence,
    String date,
  ) {
    return 'ସୁପାରିଶ · ଉତ୍ସ: $source · ଭରସା: $confidence। ଯାଞ୍ଚ ତାରିଖ: $date। ସେଭ୍ କରିବା ପୂର୍ବରୁ ପ୍ରତ୍ୟେକ ସୂଚନା ଯାଞ୍ଚ କରନ୍ତୁ।';
  }

  @override
  String inventorySuggestionUnverified(String source, String confidence) {
    return 'ସୁପାରିଶ · ଉତ୍ସ: $source · ଭରସା: $confidence। ଯାଞ୍ଚ ତାରିଖ ଉପଲବ୍ଧ ନାହିଁ। ସେଭ୍ କରିବା ପୂର୍ବରୁ ପ୍ରତ୍ୟେକ ସୂଚନା ଯାଞ୍ଚ କରନ୍ତୁ।';
  }

  @override
  String get inventoryConfidenceHigh => 'ଅଧିକ';

  @override
  String get inventoryConfidenceMedium => 'ମଧ୍ୟମ';

  @override
  String get inventoryConfidenceLow => 'କମ୍';

  @override
  String inventoryCountedBy(String method, String unit) {
    return '$method ଅନୁସାରେ ଗଣାଯାଏ · $unit ହିସାବରେ ରଖାଯାଏ';
  }

  @override
  String get inventoryMethodItem => 'ଆଇଟମ୍';

  @override
  String get inventoryMethodWeight => 'ଓଜନ';

  @override
  String get inventoryMethodVolume => 'ଆୟତନ';

  @override
  String get inventoryStoredPieces => 'ଗୋଟି';

  @override
  String get inventoryStoredGrams => 'ଗ୍ରାମ୍';

  @override
  String get inventoryStoredMillilitres => 'ମିଲିଲିଟର';

  @override
  String inventoryStockByHeader(String name, String method) {
    return '$name · ଷ୍ଟକ୍ $method ଅନୁସାରେ';
  }

  @override
  String inventorySummaryLoose(
    String unit,
    String price,
    String basis,
    String stockUnit,
  ) {
    return 'ଗ୍ରାହକ $unit ହିସାବରେ ପରିମାଣ ଦିଅନ୍ତି · $basis ପାଇଁ $price · $stockUnit ହିସାବରେ ଷ୍ଟକ୍ ରଖାଯାଏ';
  }

  @override
  String inventorySummaryPack(String pack, String price, String stockUnit) {
    return 'ଗ୍ରାହକ $pack କିଣନ୍ତି · $pack ପାଇଁ $price · $stockUnit ହିସାବରେ ଷ୍ଟକ୍ ରଖାଯାଏ';
  }

  @override
  String inventoryPhotoLooks(String problems) {
    return 'ଫଟୋ $problems ଲାଗୁଛି';
  }

  @override
  String get inventoryIssueBlurry => 'ଝାପ୍‌ସା';

  @override
  String get inventoryIssueDark => 'ଅନ୍ଧାରିଆ';

  @override
  String get inventoryIssueBright => 'ବହୁତ ଉଜ୍ଜ୍ୱଳ';

  @override
  String inventoryIssueJoin(String first, String second) {
    return '$first ଏବଂ $second';
  }

  @override
  String inventoryLedgerCurrentStock(String quantity, String unit) {
    return 'ବର୍ତ୍ତମାନର ଷ୍ଟକ୍: $quantity $unit';
  }

  @override
  String inventoryInactiveStockKept(String quantity, String unit) {
    return 'ନିଷ୍କ୍ରିୟ · $quantity $unit ଷ୍ଟକ୍‌ରେ ରଖାଯାଇଛି';
  }

  @override
  String get inventoryBaseUnitPiece => 'ଗୋଟି';

  @override
  String get inventoryBaseUnitGram => 'ଗ୍ରାମ୍';

  @override
  String get inventoryBaseUnitMillilitre => 'ମିଲିଲିଟର';

  @override
  String get legalLoadFailedTitle => 'ଏହି ଡକ୍ୟୁମେଣ୍ଟ ଖୋଲାଯାଇପାରିଲା ନାହିଁ।';

  @override
  String get legalLoadFailedBody =>
      'ଦୟାକରି ଆପ୍ ଅପଡେଟ୍ କରନ୍ତୁ, ଯଦି ଏହା ଜାରି ରହେ ତେବେ ସପୋର୍ଟ ସହ ଯୋଗାଯୋଗ କରନ୍ତୁ।';

  @override
  String get legalPrivacyPolicyTitle => 'ଗୋପନୀୟତା ନୀତି';

  @override
  String get legalDeleteConfirmTitle => 'ଏହି ଖାତା ହଟାଇବେ କି?';

  @override
  String legalDeleteConfirmBody(String phoneNumber) {
    return '$phoneNumber ନମ୍ବରର ଖାତା ବନ୍ଦ କରାଯିବ, ଆପଣଙ୍କ ବ୍ୟକ୍ତିଗତ ଡାଟା ହଟାଯିବ ଏବଂ ଆପଣ ସାଇନ୍ ଆଉଟ୍ ହୋଇଯିବେ। ଉପରେ କୁହାଯାଇଥିବା ପରି ଦୋକାନର ବିଲ୍ ଏବଂ ଷ୍ଟକ୍ ରେକର୍ଡ ରହିବ। ଏହାକୁ ପୁଣି ଫେରାଇ ଆଣିହେବ ନାହିଁ।';
  }

  @override
  String get legalKeepAccount => 'ମୋ ଖାତା ରଖନ୍ତୁ';

  @override
  String get legalDeleteAccountButton => 'ଖାତା ହଟାନ୍ତୁ';

  @override
  String get legalDeleteSucceeded => 'ଆପଣଙ୍କ ଖାତା ଏବଂ ବ୍ୟକ୍ତିଗତ ଡାଟା ହଟାଯାଇଛି।';

  @override
  String legalDeleteBlockedShops(String message, String shops) {
    return '$message ଦୋକାନଗୁଡ଼ିକ: $shops।';
  }

  @override
  String get legalWhatIsDeletedTitle => 'କ’ଣ ହଟାଯାଏ';

  @override
  String get legalWhatIsDeletedBody =>
      'ଆପଣଙ୍କ ଖାତା ଏବଂ ଏହା ସହ ଜଡ଼ିତ ବ୍ୟକ୍ତିଗତ ଡାଟା: ଆପଣଙ୍କ ନାମ, ଆପଣଙ୍କ ଫୋନ୍ ନମ୍ବର, ଆପଣଙ୍କ ସାଇନ୍-ଇନ୍ ବିବରଣୀ, ପ୍ରତ୍ୟେକ ଦୋକାନରେ ଆପଣଙ୍କ ସଦସ୍ୟତା ଏବଂ ଆପଣଙ୍କର ଅପେକ୍ଷାରତ ଯୋଗ ଦେବା ଅନୁରୋଧଗୁଡ଼ିକ।';

  @override
  String get legalWhatIsKeptTitle => 'କ’ଣ ରଖାଯାଏ';

  @override
  String get legalWhatIsKeptBody =>
      'ବିଲ୍, ଦେୟ ଏବଂ ଷ୍ଟକ୍ ରେକର୍ଡ ଦୋକାନ ପାଖରେ ରହେ, କାରଣ ଅନ୍ୟ କର୍ମଚାରୀ ସେଗୁଡ଼ିକ ଉପରେ ନିର୍ଭର କରନ୍ତି ଏବଂ ଟିକସ ଓ ହିସାବ ନିୟମ ଅନୁସାରେ ସେଗୁଡ଼ିକୁ ରଖିବା ଆବଶ୍ୟକ। ଏହି ରେକର୍ଡଗୁଡ଼ିକ ଆଉ ଆପଣଙ୍କ ବ୍ୟକ୍ତିଗତ ପରିଚୟ ସହ ଜଡ଼ିତ ନୁହେଁ।';

  @override
  String get legalAccountBeingDeletedTitle => 'ଯେଉଁ ଖାତା ହଟାଯାଉଛି';

  @override
  String get legalBeforeContinueTitle => 'ଆଗକୁ ବଢ଼ିବା ପୂର୍ବରୁ';

  @override
  String get legalBeforeContinueBody =>
      'ଯଦି ଆପଣ ଅନ୍ୟ କର୍ମଚାରୀ ଥିବା ଏକ ଦୋକାନର ଏକମାତ୍ର ମାଲିକ, ତେବେ ପ୍ରଥମେ ମାଲିକାନା ଅନ୍ୟକୁ ଦିଅନ୍ତୁ କିମ୍ବା ସେହି କର୍ମଚାରୀଙ୍କୁ ହଟାନ୍ତୁ। ନଚେତ୍ ସେହି କର୍ମଚାରୀଙ୍କ ପାଖରେ ଏପରି ଏକ ଦୋକାନ ରହିଯିବ ଯାହାକୁ କେହି ସମ୍ଭାଳିପାରିବେ ନାହିଁ, ତେଣୁ ଆପଣ ଏହା ନକରିବା ପର୍ଯ୍ୟନ୍ତ ଖାତା ହଟାଇବା ମନା ହେବ।';

  @override
  String legalPrivacyContact(String email) {
    return 'ଗୋପନୀୟତା ଯୋଗାଯୋଗ: $email';
  }

  @override
  String get legalReadPrivacyPolicy => 'ଗୋପନୀୟତା ନୀତି ପଢ଼ନ୍ତୁ';

  @override
  String get legalDeleteMyAccount => 'ମୋ ଖାତା ହଟାନ୍ତୁ';

  @override
  String get legalSoleOwnerBlocked =>
      'ଆପଣ ଏପରି ଏକ ଦୋକାନର ଏକମାତ୍ର ମାଲିକ ଯେଉଁଠି ଏବେ ବି ଅନ୍ୟ କର୍ମଚାରୀ ଅଛନ୍ତି।';

  @override
  String get profileYourAccount => 'ଆପଣଙ୍କ ଖାତା';

  @override
  String get profileTitle => 'ପ୍ରୋଫାଇଲ୍';

  @override
  String get profileCurrentShop => 'ବର୍ତ୍ତମାନର ଦୋକାନ';

  @override
  String get profileSwitchStore => 'ଦୋକାନ ବଦଳାନ୍ତୁ';

  @override
  String get profilePrivacyPolicy => 'ଗୋପନୀୟତା ନୀତି';

  @override
  String get profileSignOut => 'ସାଇନ୍ ଆଉଟ୍ କରନ୍ତୁ';

  @override
  String get profileDeleteAccount => 'ଖାତା ହଟାନ୍ତୁ';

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
  String get scannerDisclosureTitle => 'କ୍ୟାମେରା ବ୍ୟବହାର';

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

  @override
  String get storesUpiIdRequired => 'UPI ଆଇଡି ଆବଶ୍ୟକ';

  @override
  String get storesPayeeNameRequired => 'ପ୍ରାପକଙ୍କ ନାମ ଆବଶ୍ୟକ';

  @override
  String get storesUpiSaved => 'UPI ସେଟିଂସ୍ ସେଭ୍ ହେଲା';

  @override
  String get storesProfileReloaded =>
      'ଦେୟ ବିବରଣୀ ଅନ୍ୟ ଜାଗାରୁ ବଦଳାଯାଇଥିଲା। ନୂଆ ବିବରଣୀ ଲୋଡ୍ କରାଯାଇଛି।';

  @override
  String get storesProfileConflict =>
      'ପ୍ରୋଫାଇଲ୍ ବଦଳିଯାଇଛି। ଦୟାକରି ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String get storesQrReadFailed => 'କ୍ୟୁଆର୍‌ରୁ UPI ବିବରଣୀ ପଢ଼ାଯାଇପାରିଲା ନାହିଁ';

  @override
  String get storesInfoTitle => 'ଦୋକାନର ସୂଚନା';

  @override
  String get storesStoreIdLabel => 'ଦୋକାନ ଆଇଡି';

  @override
  String get storesPaymentTitle => 'ଦେୟ (UPI)';

  @override
  String get storesPaymentIntro =>
      'ଆପଣଙ୍କ ଦୋକାନର UPI ଆଇଡି ଏବଂ ପ୍ରାପକଙ୍କ ନାମ ଦିଅନ୍ତୁ, ଯାହାଫଳରେ ଗ୍ରାହକମାନେ ଡାଇନାମିକ୍ କ୍ୟୁଆର୍ କୋଡ୍ ମାଧ୍ୟମରେ ଦେୟ ଦେଇପାରିବେ। ଆପଣ ନିଜର ବିଦ୍ୟମାନ ଦେୟ କ୍ୟୁଆର୍ ବକ୍ସ ସ୍କାନ୍ କରି ଏହି ବିବରଣୀ ନିଜେ ନିଜେ ଭରିପାରିବେ।';

  @override
  String get storesUpiIdLabel => 'UPI ଆଇଡି (VPA)';

  @override
  String get storesUpiIdHint => 'ଯେପରି store@icici କିମ୍ବା mobile@upi';

  @override
  String get storesPayeeNameLabel => 'ଦୋକାନ / ପ୍ରାପକଙ୍କ ନାମ';

  @override
  String get storesPayeeNameHint => 'ଯେପରି ଶର୍ମା ସୁପରମାର୍କେଟ୍';

  @override
  String get storesScanQr => 'କ୍ୟୁଆର୍ ସ୍କାନ୍ କରନ୍ତୁ';

  @override
  String get storesSaveUpi => 'UPI ସେଭ୍ କରନ୍ତୁ';

  @override
  String get storesScanQrTitle => 'ଦେୟ କ୍ୟୁଆର୍ ସ୍କାନ୍ କରନ୍ତୁ';

  @override
  String get storesCloseTooltip => 'ବନ୍ଦ କରନ୍ତୁ';

  @override
  String get storesScanQrPurpose => 'ଦେୟ କ୍ୟୁଆର୍ କୋଡ୍ ସ୍କାନ୍ କରିବା';

  @override
  String get storesStockPolicyTitle => 'ଯେତେବେଳେ ଲେଖାଥିବା ଷ୍ଟକ୍ ସରିଯାଏ';

  @override
  String get storesStockPolicyAllow => 'ନ ପଚାରି ବିକ୍ରି କରନ୍ତୁ';

  @override
  String get storesStockPolicyWarn => 'କ୍ୟାସିଅର୍‌ଙ୍କୁ ସତର୍କ କରନ୍ତୁ';

  @override
  String get storesStockPolicyBlock => 'ବିକ୍ରି ଅନୁମତି ଦିଅନ୍ତୁ ନାହିଁ';

  @override
  String get storesStockPolicySaved => 'ଷ୍ଟକ୍ ସେଟିଂସ୍ ସେଭ୍ ହେଲା';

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
      'ଷ୍ଟକ୍ ଗଣତି ଏହି ଅର୍ଡରଠାରୁ କମ୍ ଅଛି। ଆପଣ ତଥାପି ଏହାକୁ ଗ୍ରହଣ କରିପାରିବେ; ପ୍ୟାକ୍ କଲେ ଗଣତି ଶୂନ୍ୟରୁ କମ୍ ହେବ।';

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
    return '$amount ମିଳିଲା';
  }

  @override
  String get ordersCashConfirmHint => 'ନଗଦ ମିଳିଥିବା ନିଶ୍ଚିତ କରନ୍ତୁ।';

  @override
  String get ordersPayCreditAction => 'ଉଧାର ଭାବେ ସେଭ୍ କରନ୍ତୁ';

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
  String get billingPayShortageTitle => 'ଷ୍ଟକ୍ ଗଣତି ଏହି ବିଲ୍‌ଠାରୁ କମ୍ ଅଛି';

  @override
  String billingPayShortageLine(
    String product,
    String required,
    String available,
  ) {
    return '$product: ବିକ୍ରି $required, ଗଣତିରେ $available';
  }

  @override
  String get billingPayShortageContinue => 'ବିକ୍ରି କରି ଟଙ୍କା ନିଅନ୍ତୁ';

  @override
  String get billingPayShortageFix => 'ପରିମାଣ ବଦଳାନ୍ତୁ';

  @override
  String get billingPayShortageContinueBlock => 'ଷ୍ଟକ୍ ଯାଞ୍ଚ କରି ଟଙ୍କା ନିଅନ୍ତୁ';

  @override
  String get billingPayShortageNoteBlock =>
      'ଏହି ଦୋକାନ ଶୂନ୍ୟରୁ କମ୍‌ରେ ବିକ୍ରି କରେ ନାହିଁ। ସର୍ବଶେଷ ଷ୍ଟକ୍ ଗଣତି ଏହି ବିଲ୍ ପାଇଁ ଯଥେଷ୍ଟ ହେଲେ ହିଁ ଟଙ୍କା ନିଆଯିବ।';

  @override
  String get billingPayShortageNoteWarn =>
      'ବିକ୍ରି କଲେ ଗଣତି ଶୂନ୍ୟରୁ କମ୍ ହେବ। ପରେ ଇନଭେଣ୍ଟୋରୀ → ଶୂନ୍ୟରୁ କମ୍‌ରେ ଏହାକୁ ଠିକ୍ କରିପାରିବେ।';

  @override
  String get inventoryBelowZeroTooltip => 'ଶୂନ୍ୟରୁ କମ୍';

  @override
  String get inventoryBelowZeroTitle => 'ଶୂନ୍ୟରୁ କମ୍';

  @override
  String get belowZeroProductsEmpty =>
      'କୌଣସି ପ୍ରଡକ୍ଟ ଶୂନ୍ୟରୁ କମ୍ ନାହିଁ। ଶୂନ୍ୟରୁ କମ୍ ଷ୍ଟକ୍ ଥିବା ପ୍ରଡକ୍ଟ ଏଠାରେ ଦେଖାଯିବ, ଯାହାଦ୍ୱାରା ଆପଣ ଷ୍ଟକ୍ ରେକର୍ଡ କରିପାରିବେ।';

  @override
  String get belowZeroProductsLoadFailed =>
      'ଶୂନ୍ୟରୁ କମ୍ ଥିବା ପ୍ରଡକ୍ଟ ଲୋଡ୍ ହେଲା ନାହିଁ। ଆପଣଙ୍କ ସଂଯୋଗ ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।';

  @override
  String billingQtyStockShowsCanAdd(String quantity) {
    return 'ଷ୍ଟକ୍‌ରେ $quantity ଦେଖାଉଛି; ଆପଣ ତଥାପି ଏହାକୁ ଯୋଡ଼ିପାରିବେ';
  }

  @override
  String billingQtyProjectedAfterLine(String projected) {
    return 'ଏହି ଧାଡ଼ି ପରେ ଅନୁମାନିତ ଷ୍ଟକ୍: $projected';
  }
}
