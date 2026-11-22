/// Legal identity shared by the in-app policy surfaces.
///
/// The grievance address is the single source for the value shown in the
/// account-deletion flow. It must also appear in
/// `assets/legal/privacy_policy.md`; `tool/play_release.py validate-legal`
/// fails the release build while this is still a placeholder or the two
/// copies disagree.
library;

const legalGrievanceEmail = 'rahul23082001jha@gmail.com';
