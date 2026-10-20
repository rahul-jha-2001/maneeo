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

  /// Text under the progress spinner on the first screen while the app signs in and loads the store.
  ///
  /// In en, this message translates to:
  /// **'Connecting to store...'**
  String get appConnecting;

  /// Button on the full-screen startup error that tries loading the store again.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get appRetry;

  /// Button on the full-screen startup error that signs the user out.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get appSignOut;

  /// App bar title of the billing workspace opened from the home screen.
  ///
  /// In en, this message translates to:
  /// **'Billing'**
  String get appBillingTitle;

  /// App bar title of the screen listing past bills.
  ///
  /// In en, this message translates to:
  /// **'Bills'**
  String get appBillsTitle;

  /// App bar title of the customers workspace.
  ///
  /// In en, this message translates to:
  /// **'Customers'**
  String get appCustomersTitle;

  /// App bar title of the inventory workspace.
  ///
  /// In en, this message translates to:
  /// **'Inventory'**
  String get appInventoryTitle;

  /// App bar title of the staff management workspace.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get appStaffTitle;

  /// App bar title of the privacy policy page opened from the Profile screen.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get appPrivacyPolicyTitle;

  /// Headline on the first welcome screen shown to signed-out users.
  ///
  /// In en, this message translates to:
  /// **'Your shop, organised.'**
  String get authWelcomeTitle;

  /// Supporting text under the welcome headline.
  ///
  /// In en, this message translates to:
  /// **'Inventory, billing and your daily shop work in one place.'**
  String get authWelcomeBody;

  /// Three short benefits separated by middle dots on the welcome screen.
  ///
  /// In en, this message translates to:
  /// **'Bill faster · Know your stock · Manage your team'**
  String get authWelcomeTagline;

  /// Primary button on the welcome screen for a new user.
  ///
  /// In en, this message translates to:
  /// **'Set up my store'**
  String get authWelcomeSetUp;

  /// Text button on the welcome screen for returning users; goes to sign in.
  ///
  /// In en, this message translates to:
  /// **'I already have an account'**
  String get authWelcomeHaveAccount;

  /// Text button on the welcome screen and title of the privacy policy page it opens.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get authPrivacyPolicy;

  /// Error under the sign-in screen when the mobile number is not exactly 10 digits. The +91 country code is added automatically.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid 10-digit mobile number.'**
  String get authPhoneInvalid;

  /// Error on the sign-in screen when the SMS verification code (OTP) is shorter than 6 digits.
  ///
  /// In en, this message translates to:
  /// **'Please enter the 6-digit SMS code.'**
  String get authOtpTooShort;

  /// Error on the sign-in screen when the SMS verification session is gone; the user must ask for a new SMS code.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Please request a new code.'**
  String get authOtpSessionExpired;

  /// Headline of the sign-in screen after the SMS code was sent.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code'**
  String get authEnterCodeTitle;

  /// Headline of the first sign-in screen.
  ///
  /// In en, this message translates to:
  /// **'Enter your mobile number'**
  String get authEnterPhoneTitle;

  /// Text on the sign-in screen after the SMS verification code was sent. {phone} is the masked number, for example +91 ••••••1234.
  ///
  /// In en, this message translates to:
  /// **'We sent an SMS code to {phone}.'**
  String authCodeSentBody(String phone);

  /// Text on the first sign-in screen explaining that a verification code will be sent by SMS.
  ///
  /// In en, this message translates to:
  /// **'We\'ll send a verification code by SMS.'**
  String get authSmsNotice;

  /// Label of the mobile number field on the sign-in screen.
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get authMobileNumberLabel;

  /// Button that sends the SMS verification code.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get authSendCode;

  /// Button that checks the SMS code and signs the user in.
  ///
  /// In en, this message translates to:
  /// **'Verify and continue'**
  String get authVerifyContinue;

  /// Button that returns to the mobile number step from the SMS code step.
  ///
  /// In en, this message translates to:
  /// **'Change number'**
  String get authChangeNumber;

  /// Small note under the SMS code step explaining when another code can be requested.
  ///
  /// In en, this message translates to:
  /// **'You can request another code after the current SMS attempt finishes.'**
  String get authResendNotice;

  /// Screen reader label for the 6-digit SMS code input.
  ///
  /// In en, this message translates to:
  /// **'6-digit OTP'**
  String get authOtpSemanticsLabel;

  /// Screen reader hint for the SMS code input.
  ///
  /// In en, this message translates to:
  /// **'Enter the SMS verification code'**
  String get authOtpSemanticsHint;

  /// Button that dismisses a dialog in the sign-in and staff screens without doing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get authCancel;

  /// Sign out tooltip or menu item on the store action and profile setup screens.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get authSignOutAction;

  /// Sign out tooltip and button on the store selection and pending approval screens.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get authSignOutCaps;

  /// Button on the Staff screen error state that reloads the list.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get authRetry;

  /// Role name: the store owner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get authRoleOwner;

  /// Short role name for staff who manage products and stock.
  ///
  /// In en, this message translates to:
  /// **'Inventory'**
  String get authRoleInventory;

  /// Role name for staff who make bills and take payments.
  ///
  /// In en, this message translates to:
  /// **'Cashier'**
  String get authRoleCashier;

  /// Generic role name for a staff member without a specific role.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get authRoleStaff;

  /// Full role name shown next to a checkbox when assigning roles to staff.
  ///
  /// In en, this message translates to:
  /// **'Inventory Manager'**
  String get authRoleInventoryManager;

  /// Description under the Inventory Manager role checkbox.
  ///
  /// In en, this message translates to:
  /// **'Catalog products and stock adjustments'**
  String get authRoleInventoryManagerDesc;

  /// Description under the Cashier role checkbox.
  ///
  /// In en, this message translates to:
  /// **'Billing, sales, and checkout'**
  String get authRoleCashierDesc;

  /// Uppercase badge showing the user is the store owner.
  ///
  /// In en, this message translates to:
  /// **'OWNER'**
  String get authBadgeOwner;

  /// Uppercase badge for a user with both the Inventory and Cashier roles.
  ///
  /// In en, this message translates to:
  /// **'INVENTORY + CASHIER'**
  String get authBadgeInventoryCashier;

  /// Uppercase badge for a user with the Inventory role.
  ///
  /// In en, this message translates to:
  /// **'INVENTORY'**
  String get authBadgeInventory;

  /// Uppercase badge for a user with the Cashier role.
  ///
  /// In en, this message translates to:
  /// **'CASHIER'**
  String get authBadgeCashier;

  /// Uppercase badge for a user who is staff without a specific role.
  ///
  /// In en, this message translates to:
  /// **'STAFF'**
  String get authBadgeStaff;

  /// Store type option.
  ///
  /// In en, this message translates to:
  /// **'Kirana / Grocery'**
  String get authStoreTypeKirana;

  /// Store type option.
  ///
  /// In en, this message translates to:
  /// **'Pharmacy'**
  String get authStoreTypePharmacy;

  /// Store type option.
  ///
  /// In en, this message translates to:
  /// **'Stationery'**
  String get authStoreTypeStationery;

  /// Store type option.
  ///
  /// In en, this message translates to:
  /// **'Hardware'**
  String get authStoreTypeHardware;

  /// Store type option.
  ///
  /// In en, this message translates to:
  /// **'Clothing'**
  String get authStoreTypeClothing;

  /// Store type option.
  ///
  /// In en, this message translates to:
  /// **'Electronics / Mobile'**
  String get authStoreTypeElectronics;

  /// Store type option.
  ///
  /// In en, this message translates to:
  /// **'Food & Beverage'**
  String get authStoreTypeFood;

  /// Store type option for any shop that is not one of the others.
  ///
  /// In en, this message translates to:
  /// **'Other retail'**
  String get authStoreTypeOther;

  /// Title of the bottom sheet for choosing the store type.
  ///
  /// In en, this message translates to:
  /// **'What kind of store is this?'**
  String get authStoreTypeSheetTitle;

  /// Explanation in the store type bottom sheet.
  ///
  /// In en, this message translates to:
  /// **'This helps us improve future defaults. It will not limit what you can sell.'**
  String get authStoreTypeSheetBody;

  /// App bar title of the screen where a user with several stores picks one.
  ///
  /// In en, this message translates to:
  /// **'Select Store'**
  String get authSelectStoreTitle;

  /// Subtitle under a store name on the store selection screen. {role} is a role name such as Owner or Cashier.
  ///
  /// In en, this message translates to:
  /// **'Role: {role}'**
  String authRoleLine(String role);

  /// Headline of the screen for joining an existing store.
  ///
  /// In en, this message translates to:
  /// **'Enter your store code'**
  String get authJoinTitle;

  /// Instruction under the join store headline.
  ///
  /// In en, this message translates to:
  /// **'Ask the store owner for their six-character code.'**
  String get authJoinBody;

  /// Label of the store join code field.
  ///
  /// In en, this message translates to:
  /// **'Store code'**
  String get authJoinCodeLabel;

  /// Helper text under the store join code field.
  ///
  /// In en, this message translates to:
  /// **'The owner must approve your request.'**
  String get authJoinCodeHelper;

  /// Button label while an access request is being sent.
  ///
  /// In en, this message translates to:
  /// **'Requesting…'**
  String get authJoinRequesting;

  /// Button that sends a request to join the store.
  ///
  /// In en, this message translates to:
  /// **'Request access'**
  String get authJoinRequestAccess;

  /// Headline of the create store screen.
  ///
  /// In en, this message translates to:
  /// **'Tell us about your store'**
  String get authCreateTitle;

  /// Reassurance under the create store headline.
  ///
  /// In en, this message translates to:
  /// **'You can change operational details later.'**
  String get authCreateSubtitle;

  /// Label of the store name field when creating a store.
  ///
  /// In en, this message translates to:
  /// **'Store name'**
  String get authStoreNameLabel;

  /// Helper text under the store name field.
  ///
  /// In en, this message translates to:
  /// **'This name appears in the app and on bills.'**
  String get authStoreNameHelper;

  /// Placeholder text of the button that opens the store type sheet.
  ///
  /// In en, this message translates to:
  /// **'Choose store type'**
  String get authChooseStoreType;

  /// Button label while the store is being created.
  ///
  /// In en, this message translates to:
  /// **'Creating…'**
  String get authCreating;

  /// Button that creates the store.
  ///
  /// In en, this message translates to:
  /// **'Create store'**
  String get authCreateStoreButton;

  /// Headline of the screen where the user chooses to create or join a store.
  ///
  /// In en, this message translates to:
  /// **'How will you use the app?'**
  String get authPathTitle;

  /// Instruction under the path headline.
  ///
  /// In en, this message translates to:
  /// **'Choose the path that matches your work today.'**
  String get authPathBody;

  /// Option title for owners who want to create a store.
  ///
  /// In en, this message translates to:
  /// **'Create my store'**
  String get authPathCreateTitle;

  /// Option description for creating a store.
  ///
  /// In en, this message translates to:
  /// **'I own or manage this shop.'**
  String get authPathCreateBody;

  /// Option title for staff who want to join an existing store.
  ///
  /// In en, this message translates to:
  /// **'Join a store'**
  String get authPathJoinTitle;

  /// Option description for joining a store.
  ///
  /// In en, this message translates to:
  /// **'I work at an existing shop.'**
  String get authPathJoinBody;

  /// Tooltip of the back button on the store action screen.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get authBackTooltip;

  /// Title of the dialog for creating a store from the pending approval screen.
  ///
  /// In en, this message translates to:
  /// **'Create Store'**
  String get authCreateStoreDialogTitle;

  /// Label of the store name field in the create store dialog.
  ///
  /// In en, this message translates to:
  /// **'Store Name'**
  String get authStoreNameDialogLabel;

  /// Example inside the store name field of the create store dialog.
  ///
  /// In en, this message translates to:
  /// **'e.g. My General Store'**
  String get authStoreNameDialogHint;

  /// Confirm button of the create store dialog.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get authCreate;

  /// App bar title of the screen shown while a store access request waits for the owner.
  ///
  /// In en, this message translates to:
  /// **'Pending Approval'**
  String get authPendingTitle;

  /// Headline of the pending approval screen.
  ///
  /// In en, this message translates to:
  /// **'Access Pending Approval'**
  String get authPendingHeading;

  /// Explanation on the pending approval screen.
  ///
  /// In en, this message translates to:
  /// **'Your request to join has been sent to the store owner. Once approved, you will be able to access the store.'**
  String get authPendingBody;

  /// Subtitle of an access request on the pending approval screen. {status} is an uppercase status word and {date} a date and time.
  ///
  /// In en, this message translates to:
  /// **'Status: {status} • Requested: {date}'**
  String authPendingStatusLine(String status, String date);

  /// Status badge of an access request that is waiting for the owner.
  ///
  /// In en, this message translates to:
  /// **'PENDING'**
  String get authStatusPending;

  /// Status badge of an access request the owner approved.
  ///
  /// In en, this message translates to:
  /// **'APPROVED'**
  String get authStatusApproved;

  /// Status badge of an access request the owner rejected.
  ///
  /// In en, this message translates to:
  /// **'REJECTED'**
  String get authStatusRejected;

  /// Status badge of an access request that was cancelled.
  ///
  /// In en, this message translates to:
  /// **'CANCELLED'**
  String get authStatusCancelled;

  /// Button that reloads the status of access requests.
  ///
  /// In en, this message translates to:
  /// **'Refresh Status'**
  String get authRefreshStatus;

  /// Button on the pending approval screen to create a new store instead of waiting.
  ///
  /// In en, this message translates to:
  /// **'Or Create Your Own Store'**
  String get authCreateOwnStore;

  /// Headline of the profile setup screen asking for the user name.
  ///
  /// In en, this message translates to:
  /// **'What should we call you?'**
  String get authProfileTitle;

  /// Explanation under the profile setup headline.
  ///
  /// In en, this message translates to:
  /// **'This name will be visible to your store owner and team.'**
  String get authProfileBody;

  /// Validation error on the profile setup screen when the name is empty.
  ///
  /// In en, this message translates to:
  /// **'Enter your name to continue.'**
  String get authNameRequired;

  /// Validation error on the profile setup screen when the name is longer than 100 characters.
  ///
  /// In en, this message translates to:
  /// **'Use 100 characters or fewer.'**
  String get authNameTooLong;

  /// Tooltip of the overflow menu button on the profile setup screen.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get authMoreOptionsTooltip;

  /// Label of the name field on the profile setup screen.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get authNameLabel;

  /// Example name shown inside the name field.
  ///
  /// In en, this message translates to:
  /// **'Ramesh Kumar'**
  String get authNameHint;

  /// Button that submits the profile name.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get authContinue;

  /// Title of the dialog for approving a staff access request.
  ///
  /// In en, this message translates to:
  /// **'Approve {name}'**
  String authApproveTitle(String name);

  /// Instruction in the approve dialog above the role checkboxes.
  ///
  /// In en, this message translates to:
  /// **'Select staff roles to assign:'**
  String get authSelectRolesToAssign;

  /// Error in the approve dialog when no role is ticked.
  ///
  /// In en, this message translates to:
  /// **'At least one role must be selected'**
  String get authRoleRequired;

  /// Button that approves a staff access request.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get authApprove;

  /// Snackbar after an access request was approved.
  ///
  /// In en, this message translates to:
  /// **'Approved {name}'**
  String authApproved(String name);

  /// Title of the confirmation dialog before rejecting an access request.
  ///
  /// In en, this message translates to:
  /// **'Reject Access Request?'**
  String get authRejectTitle;

  /// Body of the confirmation dialog before rejecting an access request.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to reject {name} ({phone})?'**
  String authRejectBody(String name, String phone);

  /// Button that rejects a staff access request.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get authReject;

  /// Snackbar after an access request was rejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected request from {name}'**
  String authRejected(String name);

  /// Title of the dialog for changing the roles of a staff member.
  ///
  /// In en, this message translates to:
  /// **'Edit Roles for {name}'**
  String authEditRolesTitle(String name);

  /// Instruction in the edit roles dialog above the role checkboxes.
  ///
  /// In en, this message translates to:
  /// **'Select assigned roles:'**
  String get authSelectAssignedRoles;

  /// Error in the edit roles dialog when no role is ticked.
  ///
  /// In en, this message translates to:
  /// **'Active staff must have at least one role'**
  String get authActiveStaffRoleRequired;

  /// Button that saves the changed roles of a staff member.
  ///
  /// In en, this message translates to:
  /// **'Save Roles'**
  String get authSaveRoles;

  /// Snackbar after the roles of a staff member were changed.
  ///
  /// In en, this message translates to:
  /// **'Updated roles for {name}'**
  String authRolesUpdated(String name);

  /// Title of the confirmation dialog before suspending a staff member.
  ///
  /// In en, this message translates to:
  /// **'Suspend Staff Member?'**
  String get authSuspendTitle;

  /// Body of the confirmation dialog before suspending a staff member.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to suspend {name}? They will immediately lose access to the store until reactivated.'**
  String authSuspendBody(String name);

  /// Button that suspends a staff member.
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get authSuspend;

  /// Snackbar after a staff member was suspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended {name}'**
  String authSuspended(String name);

  /// Snackbar after a suspended staff member was reactivated.
  ///
  /// In en, this message translates to:
  /// **'Reactivated {name}'**
  String authReactivated(String name);

  /// Heading of the card on the Staff screen that shows the store join code.
  ///
  /// In en, this message translates to:
  /// **'Store Join Code'**
  String get authJoinCodeCardTitle;

  /// Explanation on the join code card of the Staff screen.
  ///
  /// In en, this message translates to:
  /// **'Share this 6-character code with your staff to let them request access to this store.'**
  String get authJoinCodeCardBody;

  /// Snackbar after the join code was copied.
  ///
  /// In en, this message translates to:
  /// **'Join code copied to clipboard!'**
  String get authJoinCodeCopied;

  /// Button that copies the join code.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get authCopy;

  /// Section heading on the Staff screen for access requests waiting for approval.
  ///
  /// In en, this message translates to:
  /// **'Pending Requests'**
  String get authPendingRequests;

  /// Empty state of the pending requests section on the Staff screen.
  ///
  /// In en, this message translates to:
  /// **'No pending access requests.'**
  String get authNoPendingRequests;

  /// Subtitle of a pending access request on the Staff screen with phone number and request time.
  ///
  /// In en, this message translates to:
  /// **'{phone} • Requested: {date}'**
  String authRequestedLine(String phone, String date);

  /// Section heading on the Staff screen for staff who currently have access.
  ///
  /// In en, this message translates to:
  /// **'Active Staff'**
  String get authActiveStaff;

  /// Empty state of the active staff section.
  ///
  /// In en, this message translates to:
  /// **'No active staff members yet.'**
  String get authNoActiveStaff;

  /// Tooltip of the button that changes the roles of a staff member.
  ///
  /// In en, this message translates to:
  /// **'Edit Roles'**
  String get authEditRolesTooltip;

  /// Tooltip of the button that suspends a staff member.
  ///
  /// In en, this message translates to:
  /// **'Suspend Staff'**
  String get authSuspendTooltip;

  /// Section heading on the Staff screen for suspended staff.
  ///
  /// In en, this message translates to:
  /// **'Suspended Staff'**
  String get authSuspendedStaff;

  /// Subtitle of a suspended staff member with phone number and the roles they had before. {roles} is a comma separated list of role names.
  ///
  /// In en, this message translates to:
  /// **'{phone} • Prior roles: {roles}'**
  String authPriorRolesLine(String phone, String roles);

  /// Button that restores a suspended staff member.
  ///
  /// In en, this message translates to:
  /// **'Reactivate'**
  String get authReactivate;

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

  /// App bar title of the barcode scanning screen; default when no specific title is given.
  ///
  /// In en, this message translates to:
  /// **'Scan barcode'**
  String get inventoryScanBarcodeTitle;

  /// App bar title of the barcode scanning screen when scanning the barcode of a pack in the product form.
  ///
  /// In en, this message translates to:
  /// **'Scan pack barcode'**
  String get inventoryScanPackBarcodeTitle;

  /// Tooltip of the scan button on the Inventory list and title of the scanner screen it opens. Scan means reading a barcode with the camera.
  ///
  /// In en, this message translates to:
  /// **'Scan product'**
  String get inventoryScanProduct;

  /// Fragment completing the camera permission explanation sentence, for example "...whenever you want to scan a product barcode". Describes why the camera is used.
  ///
  /// In en, this message translates to:
  /// **'scan a product barcode'**
  String get inventoryScanPurpose;

  /// Title of the bottom sheet shown after a new product was saved.
  ///
  /// In en, this message translates to:
  /// **'Product saved'**
  String get inventoryPostSaveTitle;

  /// Text in the bottom sheet after saving a product, reminding the user that stock is zero until they record received stock.
  ///
  /// In en, this message translates to:
  /// **'{name} has zero stock until you record what arrived.'**
  String inventoryPostSaveBody(String name);

  /// Button in the post-save sheet that opens the receive stock screen.
  ///
  /// In en, this message translates to:
  /// **'Add stock now'**
  String get inventoryAddStockNow;

  /// Button that closes the post-save sheet without adding stock.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get inventoryDone;

  /// Snackbar after an inactive product was restored.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" is active again'**
  String inventoryRestoredActive(String name);

  /// Snackbar when a product was changed by someone else between scanning it and restoring it.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" changed since you scanned it. Review the latest version and try again.'**
  String inventoryRestoreVersionConflict(String name);

  /// Snackbar when restoring an inactive product failed for an unexpected reason. {error} is technical detail.
  ///
  /// In en, this message translates to:
  /// **'Could not restore the product: {error}'**
  String inventoryRestoreFailed(String error);

  /// Banner shown on inventory screens while the app is offline and changes are blocked.
  ///
  /// In en, this message translates to:
  /// **'Internet is required to change inventory'**
  String get inventoryOfflineMutation;

  /// Caption under a stock figure that was cached from the last sync while offline. {time} is a 24-hour time such as 14:05.
  ///
  /// In en, this message translates to:
  /// **'Last checked {time}'**
  String inventoryLastChecked(String time);

  /// Title of the dialog shown when leaving the product form with unsaved edits.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get inventoryDiscardTitle;

  /// Body of the discard changes dialog.
  ///
  /// In en, this message translates to:
  /// **'Your edits to this product have not been saved.'**
  String get inventoryDiscardBody;

  /// Button in the discard changes dialog that returns to the form.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get inventoryKeepEditing;

  /// Button in the discard changes dialog that throws away the edits.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get inventoryDiscard;

  /// Title of the dialog shown before a product is made inactive (hidden from Inventory and Billing). Nothing is deleted.
  ///
  /// In en, this message translates to:
  /// **'Stop carrying product?'**
  String get inventoryStopCarryingTitle;

  /// Body of the stop carrying dialog. The product becomes inactive; stock, history and barcode are kept.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will be hidden from Inventory and Billing. Its stock, history and barcode are kept, and you can restore it later.'**
  String inventoryStopCarryingBody(String name);

  /// Button that dismisses an inventory dialog without doing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get inventoryCancel;

  /// Button that makes a product inactive (hidden from Inventory and Billing, history kept).
  ///
  /// In en, this message translates to:
  /// **'Make inactive'**
  String get inventoryMakeInactive;

  /// Title and confirm button of the dialog that makes an inactive product active again.
  ///
  /// In en, this message translates to:
  /// **'Restore product'**
  String get inventoryRestoreTitle;

  /// Question in the restore product dialog, under the product name.
  ///
  /// In en, this message translates to:
  /// **'This product is inactive. Restore it?'**
  String get inventoryRestoreBody;

  /// Error when making a product inactive failed because someone else changed it.
  ///
  /// In en, this message translates to:
  /// **'This product changed since you opened it. Close it, review the latest version and try again.'**
  String get inventoryChangedSinceOpened;

  /// Title of the dialog for replacing a product or pack barcode, and the confirm button.
  ///
  /// In en, this message translates to:
  /// **'Change barcode'**
  String get inventoryChangeBarcodeTitle;

  /// Line in the change barcode dialog showing the existing barcode.
  ///
  /// In en, this message translates to:
  /// **'Current: {code}'**
  String inventoryBarcodeCurrent(String code);

  /// Label of the new barcode field in the change barcode dialog.
  ///
  /// In en, this message translates to:
  /// **'New barcode'**
  String get inventoryNewBarcodeLabel;

  /// Tooltip of the camera button next to a barcode field.
  ///
  /// In en, this message translates to:
  /// **'Scan barcode'**
  String get inventoryScanBarcodeTooltip;

  /// Warning in the change barcode dialog explaining the consequence of replacing a barcode. {name} is the product or pack name.
  ///
  /// In en, this message translates to:
  /// **'The current code will stop identifying \"{name}\" and can be given to another product. Past bills are not changed. This is saved immediately.'**
  String inventoryChangeBarcodeWarning(String name);

  /// Button in the change barcode dialog that clears the barcode.
  ///
  /// In en, this message translates to:
  /// **'Remove barcode'**
  String get inventoryRemoveBarcode;

  /// Destructive button and dialog title for irreversibly deleting a product that has no history.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get inventoryDeletePermanently;

  /// Title of the second confirmation dialog for permanently deleting a product.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently?'**
  String get inventoryDeleteConfirmTitle;

  /// Body of the permanent delete confirmation. Irreversible. Two paragraphs.
  ///
  /// In en, this message translates to:
  /// **'Only products that have never been stocked or billed can be permanently deleted.\n\nAre you sure you want to permanently delete \"{name}\"? This action cannot be undone.'**
  String inventoryDeleteConfirmBody(String name);

  /// Title of the dialog explaining why a product cannot be permanently deleted.
  ///
  /// In en, this message translates to:
  /// **'Cannot delete product'**
  String get inventoryCannotDeleteTitle;

  /// First line in the cannot delete dialog.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" cannot be permanently deleted.'**
  String inventoryCannotDeleteBody(String name);

  /// Reason shown when the server gave no specific reason why a product cannot be deleted.
  ///
  /// In en, this message translates to:
  /// **'It has stock or recorded history.'**
  String get inventoryCannotDeleteDefaultReason;

  /// Advice in the cannot delete dialog: make the product inactive instead.
  ///
  /// In en, this message translates to:
  /// **'Make it inactive instead to hide it from Inventory and Billing while keeping its history.'**
  String get inventoryCannotDeleteAdvice;

  /// Reason a product cannot be deleted: it still has stock.
  ///
  /// In en, this message translates to:
  /// **'This product still has stock.'**
  String get inventoryBlockerStock;

  /// Reason a product cannot be deleted: stock history exists.
  ///
  /// In en, this message translates to:
  /// **'Stock movements have already been recorded.'**
  String get inventoryBlockerLedger;

  /// Reason a product cannot be deleted: it was sold on a bill.
  ///
  /// In en, this message translates to:
  /// **'This product appears on a bill.'**
  String get inventoryBlockerBill;

  /// Reason a product cannot be deleted when no more specific reason applies.
  ///
  /// In en, this message translates to:
  /// **'This product has recorded history.'**
  String get inventoryBlockerOther;

  /// Snackbar when loading the next page of the product list failed.
  ///
  /// In en, this message translates to:
  /// **'Could not load more products. Try again.'**
  String get inventoryLoadMoreFailed;

  /// Floating button on the Inventory list that opens the new product form.
  ///
  /// In en, this message translates to:
  /// **'Add product'**
  String get inventoryAddProduct;

  /// Hint inside the search field on the Inventory list.
  ///
  /// In en, this message translates to:
  /// **'Search inventory'**
  String get inventorySearchHint;

  /// Tooltip of the button on the Inventory list that opens the list of inactive products.
  ///
  /// In en, this message translates to:
  /// **'Inactive products'**
  String get inventoryInactiveProductsTooltip;

  /// Button at the end of the Inventory list that loads the next page.
  ///
  /// In en, this message translates to:
  /// **'Load more products'**
  String get inventoryLoadMore;

  /// Error state of the Inventory list when it cannot be loaded.
  ///
  /// In en, this message translates to:
  /// **'Could not load inventory. Check your connection and try again.'**
  String get inventoryLoadFailed;

  /// Button that repeats a failed operation on inventory screens.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get inventoryRetry;

  /// Snackbar after scanning a pack barcode whose selling option no longer exists.
  ///
  /// In en, this message translates to:
  /// **'This pack is no longer available'**
  String get inventoryPackUnavailable;

  /// Snackbar after scanning a pack barcode whose selling option is inactive.
  ///
  /// In en, this message translates to:
  /// **'This pack is not currently sold'**
  String get inventoryPackNotSold;

  /// Empty state of the Inventory list when a search finds nothing. {query} is what the user typed.
  ///
  /// In en, this message translates to:
  /// **'No products match \"{query}\"'**
  String inventoryNoMatch(String query);

  /// Hint under the no search results message.
  ///
  /// In en, this message translates to:
  /// **'Check the spelling or try a different name.'**
  String get inventoryCheckSpelling;

  /// Empty state heading of the Inventory list when the store has no products.
  ///
  /// In en, this message translates to:
  /// **'No products yet'**
  String get inventoryNoProducts;

  /// Empty state hint for users who can add products.
  ///
  /// In en, this message translates to:
  /// **'Add your first product'**
  String get inventoryAddFirst;

  /// Empty state hint for users who cannot add products.
  ///
  /// In en, this message translates to:
  /// **'Products added to this store will appear here.'**
  String get inventoryEmptyReadOnly;

  /// Warning label on a product row whose stock is at or below its low-stock level.
  ///
  /// In en, this message translates to:
  /// **'Low stock'**
  String get inventoryLowStock;

  /// Tooltip of the button on a product row that opens its stock history.
  ///
  /// In en, this message translates to:
  /// **'Stock history'**
  String get inventoryStockHistoryTooltip;

  /// Tooltip of the button on a product row that opens the receive stock screen.
  ///
  /// In en, this message translates to:
  /// **'Add or correct stock'**
  String get inventoryAddCorrectStockTooltip;

  /// Error when making a product inactive failed unexpectedly. {error} is technical detail.
  ///
  /// In en, this message translates to:
  /// **'Could not make the product inactive: {error}'**
  String inventoryDeactivateFailed(String error);

  /// Snackbar when picking a product photo failed. {error} is technical detail.
  ///
  /// In en, this message translates to:
  /// **'Could not select photo: {error}'**
  String inventoryPhotoSelectFailed(String error);

  /// Snackbar when the product was saved but some of its photos could not be uploaded.
  ///
  /// In en, this message translates to:
  /// **'Product saved. Some photos did not upload — tap retry or leave to discard them.'**
  String get inventoryProductSavedPhotosFailed;

  /// Snackbar after an existing product was saved.
  ///
  /// In en, this message translates to:
  /// **'Product saved'**
  String get inventoryProductSavedSnack;

  /// Error shown on the product form when another person saved changes to the same product first.
  ///
  /// In en, this message translates to:
  /// **'Someone else changed this product. Review the latest saved version below, then save again.'**
  String get inventoryFormVersionConflict;

  /// Error on the product form when saving failed unexpectedly. {error} is technical detail.
  ///
  /// In en, this message translates to:
  /// **'Could not save product: {error}'**
  String inventorySaveFailed(String error);

  /// Snackbar after a product was made inactive.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" is now inactive'**
  String inventoryNowInactive(String name);

  /// Snackbar after a product was permanently deleted.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" deleted permanently'**
  String inventoryDeletedPermanently(String name);

  /// Error when permanently deleting a product failed unexpectedly. {error} is technical detail.
  ///
  /// In en, this message translates to:
  /// **'Could not delete product: {error}'**
  String inventoryDeleteFailed(String error);

  /// Snackbar after a barcode was removed from a product or pack.
  ///
  /// In en, this message translates to:
  /// **'Barcode removed'**
  String get inventoryBarcodeRemoved;

  /// Snackbar after a barcode was replaced.
  ///
  /// In en, this message translates to:
  /// **'Barcode changed'**
  String get inventoryBarcodeChanged;

  /// Snackbar when changing a barcode failed unexpectedly. {error} is technical detail.
  ///
  /// In en, this message translates to:
  /// **'Could not change the barcode: {error}'**
  String inventoryBarcodeChangeFailed(String error);

  /// Snackbar after a way of selling (pack or loose) was switched off. {name} is its name.
  ///
  /// In en, this message translates to:
  /// **'Stopped selling {name}'**
  String inventoryStoppedSelling(String name);

  /// Fallback name of a selling option used inside "Stopped selling this option" when it has no name.
  ///
  /// In en, this message translates to:
  /// **'this option'**
  String get inventoryThisOption;

  /// Heading of the card shown after a save conflict, with the newest saved name and price.
  ///
  /// In en, this message translates to:
  /// **'Latest saved version'**
  String get inventoryLatestSaved;

  /// Line in the save conflict card: product name and price, for example "Atta 5 kg · ₹250.00".
  ///
  /// In en, this message translates to:
  /// **'{name} · {price}'**
  String inventoryLatestLine(String name, String price);

  /// Button in the save conflict card that keeps the user's unsaved edits.
  ///
  /// In en, this message translates to:
  /// **'Keep my edits'**
  String get inventoryKeepMyEdits;

  /// Button in the save conflict card that replaces the form with the newest saved version.
  ///
  /// In en, this message translates to:
  /// **'Load latest'**
  String get inventoryLoadLatest;

  /// Tooltip of the back arrow on step 2 of the product form.
  ///
  /// In en, this message translates to:
  /// **'Back to product details'**
  String get inventoryBackToDetailsTooltip;

  /// App bar title of the product form when editing an existing product.
  ///
  /// In en, this message translates to:
  /// **'Edit product'**
  String get inventoryEditProduct;

  /// Tooltip of the app bar button on the product form that opens the stop carrying dialog (make inactive or delete).
  ///
  /// In en, this message translates to:
  /// **'Stop carrying product'**
  String get inventoryStopCarryingTooltip;

  /// Caption above the product form progress bar for the first step.
  ///
  /// In en, this message translates to:
  /// **'Step 1 of 2 · Product details'**
  String get inventoryStepDetails;

  /// Caption above the product form progress bar for the second step.
  ///
  /// In en, this message translates to:
  /// **'Step 2 of 2 · Selling options'**
  String get inventoryStepSelling;

  /// Small button next to a locked barcode field that opens the change barcode dialog, and the confirm button of the change how stock is counted dialog.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get inventoryChange;

  /// Button that closes an information dialog.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get inventoryOk;

  /// Validation error under a price field when the amount is not a number with up to two decimals.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount like 40 or 40.50'**
  String get inventoryAmountInvalid;

  /// Validation error under a selling price field when it is empty.
  ///
  /// In en, this message translates to:
  /// **'Selling price is required'**
  String get inventoryPriceRequired;

  /// Validation error under a quantity field when it is empty.
  ///
  /// In en, this message translates to:
  /// **'Quantity is required'**
  String get inventoryQuantityRequired;

  /// Validation error under a quantity field when it is zero or not a number.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid positive quantity'**
  String get inventoryQuantityInvalid;

  /// Validation error under the pack name field when it is empty.
  ///
  /// In en, this message translates to:
  /// **'Pack name is required'**
  String get inventoryPackNameRequired;

  /// Validation error under a barcode field when the same barcode is used by the product or another pack.
  ///
  /// In en, this message translates to:
  /// **'Barcode is already in use'**
  String get inventoryBarcodeInUse;

  /// Name of the unit for products counted one by one, shown next to a quantity, for example "2 item".
  ///
  /// In en, this message translates to:
  /// **'item'**
  String get inventoryUnitItem;

  /// Plural name of the unit for products counted one by one, used as a unit choice.
  ///
  /// In en, this message translates to:
  /// **'items'**
  String get inventoryUnitItems;

  /// Name of the litre unit (the L symbol is used in short forms), shown next to a quantity, for example "1 litre".
  ///
  /// In en, this message translates to:
  /// **'litre'**
  String get inventoryUnitLitre;

  /// A number of items for a product counted one by one, for example "1 item" or "5 items".
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String inventoryItemCount(int count);

  /// Line showing how much stock a product has now, for example "Current stock: 5 kg".
  ///
  /// In en, this message translates to:
  /// **'Current stock: {stock}'**
  String inventoryCurrentStock(String stock);

  /// Estimated cost of one item, for example "₹12.50/item".
  ///
  /// In en, this message translates to:
  /// **'{price}/item'**
  String inventoryCostPerItem(String price);

  /// Estimated cost of one litre, for example "₹80/litre".
  ///
  /// In en, this message translates to:
  /// **'{price}/litre'**
  String inventoryCostPerLitre(String price);

  /// Title of the dialog shown when the user switches between counting by item, weight or volume while packs already exist.
  ///
  /// In en, this message translates to:
  /// **'Change how stock is counted?'**
  String get inventoryRecountTitle;

  /// Body of the dialog for changing how stock is counted.
  ///
  /// In en, this message translates to:
  /// **'The pack sizes and other ways to sell you added for this product will be removed.'**
  String get inventoryRecountBody;

  /// Validation error under the product name field when it is empty.
  ///
  /// In en, this message translates to:
  /// **'Name is required'**
  String get inventoryNameRequired;

  /// Title of the dialog explaining why the counting unit of a saved product cannot be changed.
  ///
  /// In en, this message translates to:
  /// **'Why is this locked?'**
  String get inventoryWhyLockedTitle;

  /// Body of the dialog explaining why the counting unit is locked.
  ///
  /// In en, this message translates to:
  /// **'Previous stock and sales are recorded in this unit. Changing it would make those quantities incorrect. Create a new product if the original unit was wrong.'**
  String get inventoryWhyLockedBody;

  /// Label of the product name field.
  ///
  /// In en, this message translates to:
  /// **'Product name'**
  String get inventoryProductNameLabel;

  /// Label of the barcode field on the product form.
  ///
  /// In en, this message translates to:
  /// **'Barcode (optional)'**
  String get inventoryBarcodeOptionalLabel;

  /// Label of the category field on the product form.
  ///
  /// In en, this message translates to:
  /// **'Category (optional)'**
  String get inventoryCategoryLabel;

  /// Button on the product form that adds a photo, shown while the product has none.
  ///
  /// In en, this message translates to:
  /// **'Add product photo'**
  String get inventoryAddPhoto;

  /// Button on the product form that replaces the photo.
  ///
  /// In en, this message translates to:
  /// **'Change product photo'**
  String get inventoryChangePhoto;

  /// Section heading on the product form for choosing whether stock is counted by item, weight or volume.
  ///
  /// In en, this message translates to:
  /// **'How is stock counted?'**
  String get inventoryHowCounted;

  /// Small button that explains why the counting unit is locked.
  ///
  /// In en, this message translates to:
  /// **'Why?'**
  String get inventoryWhy;

  /// Note under the counting unit of a saved product.
  ///
  /// In en, this message translates to:
  /// **'Locked because this product is already saved.'**
  String get inventoryLockedBecauseSaved;

  /// Choice chip: stock is counted item by item.
  ///
  /// In en, this message translates to:
  /// **'By item'**
  String get inventoryByItem;

  /// Choice chip: stock is counted by weight.
  ///
  /// In en, this message translates to:
  /// **'By weight'**
  String get inventoryByWeight;

  /// Choice chip: stock is counted by volume (liquids).
  ///
  /// In en, this message translates to:
  /// **'By volume'**
  String get inventoryByVolume;

  /// Helper text under the counting choices when By item is selected.
  ///
  /// In en, this message translates to:
  /// **'Items count individually'**
  String get inventoryHintPiece;

  /// Helper text under the counting choices when By weight is selected.
  ///
  /// In en, this message translates to:
  /// **'Weight stores grams'**
  String get inventoryHintGram;

  /// Helper text under the counting choices when By volume is selected.
  ///
  /// In en, this message translates to:
  /// **'Volume stores millilitres'**
  String get inventoryHintMillilitre;

  /// Button on step 1 of the product form that continues to step 2.
  ///
  /// In en, this message translates to:
  /// **'Next: Selling options'**
  String get inventoryNextSelling;

  /// Section heading for choosing between loose quantity and fixed pack.
  ///
  /// In en, this message translates to:
  /// **'How do you sell it?'**
  String get inventoryHowSell;

  /// Choice card title: the product is sold in any measured amount (loose).
  ///
  /// In en, this message translates to:
  /// **'Loose quantity'**
  String get inventoryModeLoose;

  /// Choice card description under Loose quantity.
  ///
  /// In en, this message translates to:
  /// **'Any custom amount'**
  String get inventoryModeLooseDesc;

  /// Shown on the Loose quantity card when it is unavailable for volume products.
  ///
  /// In en, this message translates to:
  /// **'Loose volume sales are not enabled yet'**
  String get inventoryModeLooseVolumeOff;

  /// Choice card title: the product is sold only in sealed packs.
  ///
  /// In en, this message translates to:
  /// **'Fixed pack only'**
  String get inventoryModeFixed;

  /// Choice card description under Fixed pack only.
  ///
  /// In en, this message translates to:
  /// **'Sealed pack only'**
  String get inventoryModeFixedDesc;

  /// Screen reader label of a choice card: title followed by its description or the reason it is disabled.
  ///
  /// In en, this message translates to:
  /// **'{title}. {description}'**
  String inventoryModeSemantics(String title, String description);

  /// Label of the selling price field for products sold by item.
  ///
  /// In en, this message translates to:
  /// **'Selling price per item'**
  String get inventoryPriceLabelItem;

  /// Section heading above the quantity choices a loose price is quoted for, for example per 1 kg.
  ///
  /// In en, this message translates to:
  /// **'Price basis'**
  String get inventoryPriceBasisHeading;

  /// Choice chip for entering your own price basis quantity.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get inventoryCustom;

  /// Label of the field for a custom quantity the price is quoted for.
  ///
  /// In en, this message translates to:
  /// **'Custom price basis quantity'**
  String get inventoryCustomBasisLabel;

  /// Label of the selling price field for loose products. {basis} is the quantity the price applies to, for example "1 kg".
  ///
  /// In en, this message translates to:
  /// **'Selling price for {basis}'**
  String inventoryPriceLabelBasis(String basis);

  /// Label of the pack name field.
  ///
  /// In en, this message translates to:
  /// **'Pack name'**
  String get inventoryPackNameLabel;

  /// Example inside the pack name field.
  ///
  /// In en, this message translates to:
  /// **'e.g. 500 g pouch, 1 kg bag'**
  String get inventoryPackNameHint;

  /// Label of the field for how much one pack contains.
  ///
  /// In en, this message translates to:
  /// **'Pack contains'**
  String get inventoryPackContains;

  /// Label of the selling price field for one pack.
  ///
  /// In en, this message translates to:
  /// **'Selling price per pack'**
  String get inventoryPriceLabelPack;

  /// Label of the barcode field of a pack.
  ///
  /// In en, this message translates to:
  /// **'Pack barcode (optional)'**
  String get inventoryPackBarcodeLabel;

  /// Label of the purchase cost field on the product form.
  ///
  /// In en, this message translates to:
  /// **'Estimated purchase cost (optional)'**
  String get inventoryCostLabel;

  /// Helper text under the purchase cost field for products sold by item.
  ///
  /// In en, this message translates to:
  /// **'Cost for 1 item'**
  String get inventoryCostHelperItem;

  /// Helper text under the purchase cost field for loose products. {basis} is the quantity the cost applies to, for example "1 kg".
  ///
  /// In en, this message translates to:
  /// **'Cost for {basis}'**
  String inventoryCostHelperBasis(String basis);

  /// Helper text under the purchase cost field for pack products. {name} is the pack name.
  ///
  /// In en, this message translates to:
  /// **'Cost for this {name}'**
  String inventoryCostHelperPackNamed(String name);

  /// Helper text under the purchase cost field when the pack has no name yet.
  ///
  /// In en, this message translates to:
  /// **'Cost for this pack'**
  String get inventoryCostHelperPack;

  /// Notice under the purchase cost field after it was cleared because the quantity it applied to changed.
  ///
  /// In en, this message translates to:
  /// **'Cost estimate cleared because its quantity basis changed.'**
  String get inventoryCostCleared;

  /// Label of the field for the stock level below which a low-stock alert appears.
  ///
  /// In en, this message translates to:
  /// **'Low-stock alert threshold (optional)'**
  String get inventoryLowStockLabel;

  /// Screen reader label of the progress indicator inside the Save product button.
  ///
  /// In en, this message translates to:
  /// **'Saving product'**
  String get inventorySavingProduct;

  /// Button that saves the product on step 2 of the product form.
  ///
  /// In en, this message translates to:
  /// **'Save product'**
  String get inventorySaveProduct;

  /// Summary banner for products sold by item. {price} includes the currency symbol.
  ///
  /// In en, this message translates to:
  /// **'Customers buy 1 item · {price} per item · stock stored in items'**
  String inventorySummaryItem(String price);

  /// Detail of a measured selling option, for example "per 1 kg".
  ///
  /// In en, this message translates to:
  /// **'per {quantity}'**
  String inventoryPerQuantity(String quantity);

  /// Detail of a pack that contains a number of items. {amount} is the number as typed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Contains {amount} item} other{Contains {amount} items}}'**
  String inventoryContainsItems(num count, String amount);

  /// Detail of a pack that contains a measured amount, for example "Contains 5 kg".
  ///
  /// In en, this message translates to:
  /// **'Contains {amount} {unit}'**
  String inventoryContainsUnit(String amount, String unit);

  /// Heading of the list of ways a product is sold (loose, packs).
  ///
  /// In en, this message translates to:
  /// **'Ways to sell'**
  String get inventoryWaysToSell;

  /// Subtitle of the ways to sell list: how many ways are switched on.
  ///
  /// In en, this message translates to:
  /// **'{on} on'**
  String inventoryWaysOn(int on);

  /// Subtitle of the ways to sell list: how many ways are on and how many are off.
  ///
  /// In en, this message translates to:
  /// **'{on} on · {off} off'**
  String inventoryWaysOnOff(int on, int off);

  /// Note under the ways to sell list when the last active way cannot be switched off.
  ///
  /// In en, this message translates to:
  /// **'At least one way to sell must stay on'**
  String get inventoryMustStayOn;

  /// Button that adds the first extra way to sell.
  ///
  /// In en, this message translates to:
  /// **'Add pack size or another option'**
  String get inventoryAddPackOption;

  /// Button that adds one more way to sell.
  ///
  /// In en, this message translates to:
  /// **'Add another pack size or selling option'**
  String get inventoryAddAnotherOption;

  /// Tooltip of the edit button on a pack row.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String inventoryEditNamedTooltip(String name);

  /// Tooltip of the remove button on a pack row that was never saved.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String inventoryRemoveNamedTooltip(String name);

  /// Screen reader label of the switch that turns a way to sell on or off.
  ///
  /// In en, this message translates to:
  /// **'Sell {name}'**
  String inventorySellNamed(String name);

  /// Detail line of an active pack: price and what it contains, for example "₹250 · Contains 5 kg".
  ///
  /// In en, this message translates to:
  /// **'{price} · {contains}'**
  String inventoryPackDetail(String price, String contains);

  /// Detail line of a switched-off pack.
  ///
  /// In en, this message translates to:
  /// **'{price} · {contains} · Not sold'**
  String inventoryPackDetailNotSold(String price, String contains);

  /// Detail line of the default loose way to sell, for example "₹40 per 1 kg".
  ///
  /// In en, this message translates to:
  /// **'{price} per {basis}'**
  String inventoryDefaultDetailLoose(String price, String basis);

  /// Detail line of the default way to sell a product by item.
  ///
  /// In en, this message translates to:
  /// **'{price} each'**
  String inventoryDefaultDetailEach(String price);

  /// Title of the bottom sheet for adding a pack.
  ///
  /// In en, this message translates to:
  /// **'Add pack size or selling option'**
  String get inventoryPackSheetAddTitle;

  /// Title of the bottom sheet for editing a pack.
  ///
  /// In en, this message translates to:
  /// **'Edit pack size'**
  String get inventoryPackSheetEditTitle;

  /// Label of the name field in the pack bottom sheet.
  ///
  /// In en, this message translates to:
  /// **'Option name'**
  String get inventoryOptionNameLabel;

  /// Example inside the name field of the pack bottom sheet.
  ///
  /// In en, this message translates to:
  /// **'e.g. 5 kg bag, Packet of 10'**
  String get inventoryOptionNameHint;

  /// Validation error when another pack already has the same name.
  ///
  /// In en, this message translates to:
  /// **'A pack with this name already exists'**
  String get inventoryPackExists;

  /// Label of the field for the amount one pack contains in the pack bottom sheet.
  ///
  /// In en, this message translates to:
  /// **'Contains amount'**
  String get inventoryContainsAmountLabel;

  /// Label of the selling price field in the pack bottom sheet.
  ///
  /// In en, this message translates to:
  /// **'Selling price'**
  String get inventorySellingPriceLabel;

  /// Validation error when a pack of items contains fewer than 2 items.
  ///
  /// In en, this message translates to:
  /// **'A pack must contain at least 2 items'**
  String get inventoryPackMinItems;

  /// Note in the pack bottom sheet explaining how much stock one sold pack removes. {name} is the pack name, {amount} the number as typed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 {name} removes {amount} item from stock} other{1 {name} removes {amount} items from stock}}'**
  String inventoryConsequenceItems(num count, String name, String amount);

  /// Note in the pack bottom sheet explaining how much stock one sold pack removes, for measured packs. {unit} is a unit such as kg.
  ///
  /// In en, this message translates to:
  /// **'1 {name} removes {amount} {unit} from stock'**
  String inventoryConsequenceUnit(String name, String amount, String unit);

  /// Confirm button of the pack bottom sheet when adding.
  ///
  /// In en, this message translates to:
  /// **'Add option'**
  String get inventoryAddOption;

  /// Confirm button of the pack bottom sheet when editing.
  ///
  /// In en, this message translates to:
  /// **'Save option'**
  String get inventorySaveOption;

  /// Option to take a new product photo with the camera.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get inventoryTakePhoto;

  /// Option to pick a product photo from the phone gallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get inventoryChooseGallery;

  /// Snackbar when the camera could not be opened for a product photo.
  ///
  /// In en, this message translates to:
  /// **'Camera not available. Choose from gallery instead.'**
  String get inventoryCameraUnavailable;

  /// Snackbar when the gallery could not be opened for a product photo.
  ///
  /// In en, this message translates to:
  /// **'Could not open your photos. Try again.'**
  String get inventoryPhotosUnavailable;

  /// Body of the photo quality warning dialog.
  ///
  /// In en, this message translates to:
  /// **'A sharp, well-lit photo of the pack front makes this product easier to recognise.'**
  String get inventoryPhotoAdvice;

  /// Button in the photo quality warning dialog that keeps the photo.
  ///
  /// In en, this message translates to:
  /// **'Use anyway'**
  String get inventoryUseAnyway;

  /// Button in the photo quality warning dialog that takes a new photo with the camera.
  ///
  /// In en, this message translates to:
  /// **'Retake'**
  String get inventoryRetake;

  /// Button in the photo quality warning dialog that picks a different photo from the gallery.
  ///
  /// In en, this message translates to:
  /// **'Choose another'**
  String get inventoryChooseAnother;

  /// Snackbar when setting the main product photo failed.
  ///
  /// In en, this message translates to:
  /// **'Could not change the main photo. Try again.'**
  String get inventoryMainPhotoFailed;

  /// Title of the dialog before deleting an uploaded product photo.
  ///
  /// In en, this message translates to:
  /// **'Delete this photo?'**
  String get inventoryDeletePhotoTitle;

  /// Body of the delete photo dialog.
  ///
  /// In en, this message translates to:
  /// **'It is removed from this product right away.'**
  String get inventoryDeletePhotoBody;

  /// Button that confirms deleting a photo.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get inventoryDelete;

  /// Section heading of the photos block on the product form.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get inventoryPhotos;

  /// Tip under the Photos heading.
  ///
  /// In en, this message translates to:
  /// **'Pack front, filling the frame, plain background if you can.'**
  String get inventoryPhotosHint;

  /// Empty state of the photos block.
  ///
  /// In en, this message translates to:
  /// **'No photos yet.'**
  String get inventoryNoPhotos;

  /// Screen reader label of the add photo tile.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get inventoryAddPhotoSemantics;

  /// Short caption under the camera icon on the add photo tile.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get inventoryAddShort;

  /// Screen reader label of a product photo thumbnail.
  ///
  /// In en, this message translates to:
  /// **'Product photo'**
  String get inventoryProductPhotoSemantics;

  /// Tooltip of the button that uploads a failed photo again.
  ///
  /// In en, this message translates to:
  /// **'Retry upload'**
  String get inventoryRetryUploadTooltip;

  /// Tooltip of the button that makes a photo the main one.
  ///
  /// In en, this message translates to:
  /// **'Make main photo'**
  String get inventoryMakeMainTooltip;

  /// Tooltip of the button that deletes a photo.
  ///
  /// In en, this message translates to:
  /// **'Delete photo'**
  String get inventoryDeletePhotoTooltip;

  /// Caption under a photo that failed to upload.
  ///
  /// In en, this message translates to:
  /// **'Not uploaded, retry'**
  String get inventoryNotUploaded;

  /// Validation error under the purchase cost field when it has more than two decimals.
  ///
  /// In en, this message translates to:
  /// **'Cost cannot have more than 2 decimal places'**
  String get inventoryCostDecimals;

  /// Validation error under the purchase cost field when it is negative or not a number.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid non-negative amount'**
  String get inventoryCostInvalid;

  /// Validation error under the purchase cost field when the amount is too big.
  ///
  /// In en, this message translates to:
  /// **'Amount is too large'**
  String get inventoryAmountTooLarge;

  /// Error on the receive stock screen when no quantity was entered.
  ///
  /// In en, this message translates to:
  /// **'Please enter a quantity'**
  String get inventoryEnterQuantity;

  /// Snackbar after stock was received. {quantity} is what was added, {total} the new stock.
  ///
  /// In en, this message translates to:
  /// **'Stock received: {quantity} (Total: {total})'**
  String inventoryStockReceived(String quantity, String total);

  /// Snackbar after stock was received when the added quantity cannot be shown.
  ///
  /// In en, this message translates to:
  /// **'Stock received: updated (Total: {total})'**
  String inventoryStockReceivedUpdated(String total);

  /// Error on the receive stock screen when receiving failed unexpectedly. {error} is technical detail.
  ///
  /// In en, this message translates to:
  /// **'Could not receive stock: {error}'**
  String inventoryReceiveFailed(String error);

  /// Submit button of the receive stock screen once a quantity is entered.
  ///
  /// In en, this message translates to:
  /// **'Receive {quantity}'**
  String inventoryReceiveQuantity(String quantity);

  /// App bar title and submit button of the screen for recording stock that arrived.
  ///
  /// In en, this message translates to:
  /// **'Receive stock'**
  String get inventoryReceiveStock;

  /// Section heading for choosing how the arrived stock is entered (a pack or a custom amount).
  ///
  /// In en, this message translates to:
  /// **'Received as'**
  String get inventoryReceivedAs;

  /// Choice chip to enter the arrived stock as a custom quantity.
  ///
  /// In en, this message translates to:
  /// **'Custom amount'**
  String get inventoryCustomAmount;

  /// Label next to the stepper that sets how many packs arrived.
  ///
  /// In en, this message translates to:
  /// **'Number of packs'**
  String get inventoryNumberOfPacks;

  /// Label of the custom quantity field on the receive stock screen.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get inventoryQuantityLabel;

  /// Label of the unit dropdown on the receive stock screen.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get inventoryUnitLabel;

  /// Label of the total purchase cost field on the receive stock screen.
  ///
  /// In en, this message translates to:
  /// **'Total purchase cost (optional) (₹)'**
  String get inventoryTotalCostLabel;

  /// Heading of the box that previews what receiving the stock will do.
  ///
  /// In en, this message translates to:
  /// **'Receipt summary'**
  String get inventoryReceiptSummary;

  /// Line in the receipt summary: how much will be added.
  ///
  /// In en, this message translates to:
  /// **'Adds {quantity} to stock'**
  String inventoryAddsToStock(String quantity);

  /// Line in the receipt summary and in the stock history: the total purchase cost.
  ///
  /// In en, this message translates to:
  /// **'Total cost: {cost}'**
  String inventoryTotalCost(String cost);

  /// Line in the receipt summary: the estimated cost of one unit, for example "₹12.50/item".
  ///
  /// In en, this message translates to:
  /// **'Unit cost: {cost}'**
  String inventoryUnitCost(String cost);

  /// Button on the receive stock screen that opens the stock correction sheet instead.
  ///
  /// In en, this message translates to:
  /// **'Correct stock instead'**
  String get inventoryCorrectInstead;

  /// Title of the sheet for correcting wrong stock.
  ///
  /// In en, this message translates to:
  /// **'Correct stock'**
  String get inventoryCorrectStock;

  /// Tooltip of the close button of the stock correction sheet.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get inventoryCloseTooltip;

  /// Choice in the stock correction sheet: add to stock.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get inventoryIncrease;

  /// Choice in the stock correction sheet: remove from stock.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get inventoryDecrease;

  /// Label of the quantity field in the stock correction sheet.
  ///
  /// In en, this message translates to:
  /// **'Correction amount'**
  String get inventoryCorrectionAmountLabel;

  /// Label of the required reason field in the stock correction sheet.
  ///
  /// In en, this message translates to:
  /// **'Reason for correction *'**
  String get inventoryCorrectionReasonLabel;

  /// Example inside the reason field of the stock correction sheet.
  ///
  /// In en, this message translates to:
  /// **'e.g. Audit variance, Spillage, Damaged pack'**
  String get inventoryCorrectionReasonHint;

  /// Summary in the stock correction sheet when adding to stock.
  ///
  /// In en, this message translates to:
  /// **'Increase stock by {amount} {unit}'**
  String inventoryCorrectionSummaryIncrease(String amount, String unit);

  /// Summary in the stock correction sheet when removing from stock.
  ///
  /// In en, this message translates to:
  /// **'Decrease stock by {amount} {unit}'**
  String inventoryCorrectionSummaryDecrease(String amount, String unit);

  /// Validation error in the stock correction sheet when no reason was given.
  ///
  /// In en, this message translates to:
  /// **'Reason is required'**
  String get inventoryReasonRequired;

  /// Validation error in the stock correction sheet when the quantity is invalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid quantity'**
  String get inventoryEnterValidQuantity;

  /// Error in the stock correction sheet when saving failed unexpectedly. {error} is technical detail.
  ///
  /// In en, this message translates to:
  /// **'Could not correct stock: {error}'**
  String inventoryCorrectFailed(String error);

  /// Button that saves the stock correction.
  ///
  /// In en, this message translates to:
  /// **'Save correction'**
  String get inventorySaveCorrection;

  /// Tooltip of the refresh button in the stock history sheet.
  ///
  /// In en, this message translates to:
  /// **'Refresh ledger'**
  String get inventoryRefreshLedgerTooltip;

  /// Empty state of the stock history sheet.
  ///
  /// In en, this message translates to:
  /// **'No stock movements recorded yet'**
  String get inventoryNoMovements;

  /// Badge in the stock history for the opening stock entry.
  ///
  /// In en, this message translates to:
  /// **'opening'**
  String get inventoryTxOpening;

  /// Badge in the stock history for stock that was added.
  ///
  /// In en, this message translates to:
  /// **'addition'**
  String get inventoryTxAddition;

  /// Badge in the stock history for a stock correction.
  ///
  /// In en, this message translates to:
  /// **'correction'**
  String get inventoryTxCorrection;

  /// Badge in the stock history for stock removed by a sale.
  ///
  /// In en, this message translates to:
  /// **'sale'**
  String get inventoryTxSale;

  /// App bar title of the screen listing inactive products.
  ///
  /// In en, this message translates to:
  /// **'Inactive products'**
  String get inventoryInactiveTitle;

  /// Button on an inactive product row that makes it active again.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get inventoryRestore;

  /// Error in the stock history sheet when loading failed for an unexpected reason.
  ///
  /// In en, this message translates to:
  /// **'Could not load stock history. Try again.'**
  String get inventoryLedgerLoadFailed;

  /// Banner on the product form when the details were pre-filled from the shared catalogue. {source} is the catalogue name, {confidence} is the word high, medium or low, {date} is a date such as 2026-01-31.
  ///
  /// In en, this message translates to:
  /// **'Suggested from {source} · {confidence} confidence. Verified {date}. Check every field before saving.'**
  String inventorySuggestionVerified(
    String source,
    String confidence,
    String date,
  );

  /// Banner on the product form when the details were pre-filled from the shared catalogue and no verification date is known.
  ///
  /// In en, this message translates to:
  /// **'Suggested from {source} · {confidence} confidence. Verification date unavailable. Check every field before saving.'**
  String inventorySuggestionUnverified(String source, String confidence);

  /// Word for a high confidence level of a catalogue suggestion; fills the {confidence} slot in the suggestion banner.
  ///
  /// In en, this message translates to:
  /// **'high'**
  String get inventoryConfidenceHigh;

  /// Word for a medium confidence level of a catalogue suggestion; fills the {confidence} slot in the suggestion banner.
  ///
  /// In en, this message translates to:
  /// **'medium'**
  String get inventoryConfidenceMedium;

  /// Word for a low confidence level of a catalogue suggestion; fills the {confidence} slot in the suggestion banner.
  ///
  /// In en, this message translates to:
  /// **'low'**
  String get inventoryConfidenceLow;

  /// Summary on a saved product of how its stock is counted. {method} is the word item, weight or volume; {unit} is the word pieces, grams or millilitres.
  ///
  /// In en, this message translates to:
  /// **'Counted by {method} · stored in {unit}'**
  String inventoryCountedBy(String method, String unit);

  /// Word for counting stock item by item; fills the {method} slot in sentences like "Counted by item".
  ///
  /// In en, this message translates to:
  /// **'item'**
  String get inventoryMethodItem;

  /// Word for counting stock by weight; fills the {method} slot in sentences like "Counted by weight".
  ///
  /// In en, this message translates to:
  /// **'weight'**
  String get inventoryMethodWeight;

  /// Word for counting stock by volume (liquids); fills the {method} slot in sentences like "Counted by volume".
  ///
  /// In en, this message translates to:
  /// **'volume'**
  String get inventoryMethodVolume;

  /// Plural unit word: stock of item-counted products is stored in pieces; fills the {unit} slot in "stored in {unit}".
  ///
  /// In en, this message translates to:
  /// **'pieces'**
  String get inventoryStoredPieces;

  /// Plural unit word: stock of weight-counted products is stored in grams; fills the {unit} slot.
  ///
  /// In en, this message translates to:
  /// **'grams'**
  String get inventoryStoredGrams;

  /// Plural unit word: stock of volume-counted products is stored in millilitres; fills the {unit} slot.
  ///
  /// In en, this message translates to:
  /// **'millilitres'**
  String get inventoryStoredMillilitres;

  /// Heading of step 2 of the product form: the product name and how its stock is counted. {method} is the word item, weight or volume.
  ///
  /// In en, this message translates to:
  /// **'{name} · stock by {method}'**
  String inventoryStockByHeader(String name, String method);

  /// Summary banner for loose products. {unit} is the unit customers type, {basis} is the quantity the price applies to, {price} includes the currency symbol, {stockUnit} is the plural unit word (items, grams, millilitres).
  ///
  /// In en, this message translates to:
  /// **'Customers enter quantity in {unit} · {price} per {basis} · stock stored in {stockUnit}'**
  String inventorySummaryLoose(
    String unit,
    String price,
    String basis,
    String stockUnit,
  );

  /// Summary banner for fixed pack products. {pack} is the pack name, {stockUnit} is the plural unit word (items, grams, millilitres).
  ///
  /// In en, this message translates to:
  /// **'Customers buy {pack} · {price} per {pack} · stock stored in {stockUnit}'**
  String inventorySummaryPack(String pack, String price, String stockUnit);

  /// Title of the dialog warning that a product photo has quality problems. {problems} is one or more of the words blurry, dark, too bright joined with "and".
  ///
  /// In en, this message translates to:
  /// **'Photo looks {problems}'**
  String inventoryPhotoLooks(String problems);

  /// Quality problem word for a photo: out of focus; used in "Photo looks blurry".
  ///
  /// In en, this message translates to:
  /// **'blurry'**
  String get inventoryIssueBlurry;

  /// Quality problem word for a photo: too dark; used in "Photo looks dark".
  ///
  /// In en, this message translates to:
  /// **'dark'**
  String get inventoryIssueDark;

  /// Quality problem word for a photo: overexposed; used in "Photo looks too bright".
  ///
  /// In en, this message translates to:
  /// **'too bright'**
  String get inventoryIssueBright;

  /// Joins two photo quality problem words, for example "blurry and dark".
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String inventoryIssueJoin(String first, String second);

  /// Line under the product name in the stock history sheet. {quantity} is the stock in the smallest unit; {unit} is the singular word piece, gram or millilitre.
  ///
  /// In en, this message translates to:
  /// **'Current stock: {quantity} {unit}'**
  String inventoryLedgerCurrentStock(String quantity, String unit);

  /// Line on an inactive product row: it is hidden but its stock is kept. {quantity} is in the smallest unit; {unit} is the singular word piece, gram or millilitre.
  ///
  /// In en, this message translates to:
  /// **'Inactive · {quantity} {unit} kept in stock'**
  String inventoryInactiveStockKept(String quantity, String unit);

  /// Singular unit word for item-counted products, shown after a stock quantity.
  ///
  /// In en, this message translates to:
  /// **'piece'**
  String get inventoryBaseUnitPiece;

  /// Singular unit word for weight-counted products, shown after a stock quantity.
  ///
  /// In en, this message translates to:
  /// **'gram'**
  String get inventoryBaseUnitGram;

  /// Singular unit word for volume-counted products, shown after a stock quantity.
  ///
  /// In en, this message translates to:
  /// **'millilitre'**
  String get inventoryBaseUnitMillilitre;

  /// Heading of the error state in the in-app legal document viewer (privacy policy) when the bundled document fails to load.
  ///
  /// In en, this message translates to:
  /// **'This document could not be opened.'**
  String get legalLoadFailedTitle;

  /// Explanation under the legal document error heading; tells the user what to do next.
  ///
  /// In en, this message translates to:
  /// **'Please update the app, or contact support if this continues.'**
  String get legalLoadFailedBody;

  /// App bar title of the privacy policy page opened from the Delete account screen.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get legalPrivacyPolicyTitle;

  /// Title of the confirmation dialog before the user deletes their own account.
  ///
  /// In en, this message translates to:
  /// **'Delete this account?'**
  String get legalDeleteConfirmTitle;

  /// Body of the account deletion confirmation dialog. It is irreversible. Bills and stock records stay with the shop.
  ///
  /// In en, this message translates to:
  /// **'Your account for {phoneNumber} will be closed, your personal data will be deleted and you will be signed out. Bills and stock records for the shop are kept, as explained above. This cannot be undone.'**
  String legalDeleteConfirmBody(String phoneNumber);

  /// Safe button in the account deletion confirmation dialog; closes the dialog without deleting.
  ///
  /// In en, this message translates to:
  /// **'Keep my account'**
  String get legalKeepAccount;

  /// Destructive button in the account deletion confirmation dialog, and the app bar title of the Delete account screen.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get legalDeleteAccountButton;

  /// Snackbar shown after the account was deleted successfully.
  ///
  /// In en, this message translates to:
  /// **'Your account and personal data were deleted.'**
  String get legalDeleteSucceeded;

  /// Error shown when account deletion is refused because the user is the only owner of shops that still have staff. {message} is the server explanation; {shops} is a comma separated list of shop names.
  ///
  /// In en, this message translates to:
  /// **'{message} Shops: {shops}.'**
  String legalDeleteBlockedShops(String message, String shops);

  /// Section heading on the Delete account screen.
  ///
  /// In en, this message translates to:
  /// **'What is deleted'**
  String get legalWhatIsDeletedTitle;

  /// Section text on the Delete account screen listing what gets erased.
  ///
  /// In en, this message translates to:
  /// **'Your account and the personal data attached to it: your name, your phone number, your sign-in credentials, your membership in each shop and any join requests you have pending.'**
  String get legalWhatIsDeletedBody;

  /// Section heading on the Delete account screen.
  ///
  /// In en, this message translates to:
  /// **'What is kept'**
  String get legalWhatIsKeptTitle;

  /// Section text on the Delete account screen explaining retained business records.
  ///
  /// In en, this message translates to:
  /// **'Bills, payments and stock records stay with the shop, because other staff rely on them and tax and accounting rules require them to be kept. These records are no longer linked to you as a person.'**
  String get legalWhatIsKeptBody;

  /// Section heading showing which account (name and phone) will be deleted.
  ///
  /// In en, this message translates to:
  /// **'The account being deleted'**
  String get legalAccountBeingDeletedTitle;

  /// Section heading on the Delete account screen with a precondition.
  ///
  /// In en, this message translates to:
  /// **'Before you continue'**
  String get legalBeforeContinueTitle;

  /// Section text explaining that a sole owner of a shop with staff cannot delete the account.
  ///
  /// In en, this message translates to:
  /// **'If you are the only owner of a shop that has other staff, transfer ownership or remove those staff first. Otherwise those staff would be left with a shop nobody can administer, so deletion is refused until you do.'**
  String get legalBeforeContinueBody;

  /// Line on the Delete account screen showing the privacy support email address.
  ///
  /// In en, this message translates to:
  /// **'Privacy contact: {email}'**
  String legalPrivacyContact(String email);

  /// Text button on the Delete account screen that opens the privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Read the privacy policy'**
  String get legalReadPrivacyPolicy;

  /// Main destructive button on the Delete account screen that starts the deletion flow.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get legalDeleteMyAccount;

  /// Error shown when account deletion is refused because the user is the only owner of a shop that still has staff.
  ///
  /// In en, this message translates to:
  /// **'You are the only owner of a shop that still has other staff.'**
  String get legalSoleOwnerBlocked;

  /// Fallback title on the Profile screen when the user has neither a name nor a phone number.
  ///
  /// In en, this message translates to:
  /// **'Your account'**
  String get profileYourAccount;

  /// App bar title of the Profile screen.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// Section heading above the currently selected store on the Profile screen.
  ///
  /// In en, this message translates to:
  /// **'Current shop'**
  String get profileCurrentShop;

  /// Row on the Profile screen to switch to another store the user belongs to.
  ///
  /// In en, this message translates to:
  /// **'Switch store'**
  String get profileSwitchStore;

  /// Row on the Profile screen that opens the privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get profilePrivacyPolicy;

  /// Row on the Profile screen that signs the user out.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get profileSignOut;

  /// Destructive row on the Profile screen that opens the account deletion flow.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get profileDeleteAccount;

  /// Validation error under the store UPI form when a payee name is entered without a UPI ID.
  ///
  /// In en, this message translates to:
  /// **'UPI ID is required'**
  String get storesUpiIdRequired;

  /// Validation error under the store UPI form when a UPI ID is entered without a payee name.
  ///
  /// In en, this message translates to:
  /// **'Payee Name is required'**
  String get storesPayeeNameRequired;

  /// Snackbar after the store UPI payment details were saved.
  ///
  /// In en, this message translates to:
  /// **'UPI settings saved'**
  String get storesUpiSaved;

  /// Message when saving UPI details found that another device changed them; the latest values were loaded into the form.
  ///
  /// In en, this message translates to:
  /// **'Payment profile was modified elsewhere. Reloaded.'**
  String get storesProfileReloaded;

  /// Message when saving UPI details hit a version conflict and the latest values could not be reloaded.
  ///
  /// In en, this message translates to:
  /// **'Profile version conflict. Please retry.'**
  String get storesProfileConflict;

  /// Snackbar when the scanned QR code does not contain a UPI ID.
  ///
  /// In en, this message translates to:
  /// **'Could not read UPI details from QR'**
  String get storesQrReadFailed;

  /// Section heading on the store detail screen.
  ///
  /// In en, this message translates to:
  /// **'Store info'**
  String get storesInfoTitle;

  /// Label for the store identifier row on the store detail screen.
  ///
  /// In en, this message translates to:
  /// **'Store ID'**
  String get storesStoreIdLabel;

  /// Section heading for the UPI payment settings on the store detail screen.
  ///
  /// In en, this message translates to:
  /// **'Payment (UPI)'**
  String get storesPaymentTitle;

  /// Explanation above the UPI fields on the store detail screen.
  ///
  /// In en, this message translates to:
  /// **'Set your business UPI ID and payee name so customers can pay via dynamic QR codes. You can also scan your existing payment QR box to auto-fill these details.'**
  String get storesPaymentIntro;

  /// Label of the UPI ID text field (VPA is the virtual payment address).
  ///
  /// In en, this message translates to:
  /// **'UPI ID (VPA)'**
  String get storesUpiIdLabel;

  /// Example shown inside the UPI ID text field.
  ///
  /// In en, this message translates to:
  /// **'e.g. store@icici or mobile@upi'**
  String get storesUpiIdHint;

  /// Label of the payee name text field for UPI payments.
  ///
  /// In en, this message translates to:
  /// **'Store / Payee Name'**
  String get storesPayeeNameLabel;

  /// Example shown inside the payee name field.
  ///
  /// In en, this message translates to:
  /// **'e.g. Sharma Supermarket'**
  String get storesPayeeNameHint;

  /// Button that opens the camera to scan a merchant payment QR code.
  ///
  /// In en, this message translates to:
  /// **'Scan QR'**
  String get storesScanQr;

  /// Button that saves the UPI ID and payee name.
  ///
  /// In en, this message translates to:
  /// **'Save UPI'**
  String get storesSaveUpi;

  /// Title of the dialog with the camera view for scanning a payment QR code.
  ///
  /// In en, this message translates to:
  /// **'Scan payment QR'**
  String get storesScanQrTitle;

  /// Tooltip of the close button in the scan payment QR dialog.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get storesCloseTooltip;

  /// Fragment completing the sentence in the camera permission explanation, for example "Allow the camera to ..." Describes why the camera is used here.
  ///
  /// In en, this message translates to:
  /// **'scan a payment QR code'**
  String get storesScanQrPurpose;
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
