# Reviewer access — release checklist

> Companion to [TODO-COMPLIANCE.md](TODO-COMPLIANCE.md) §2.3 and §3.2. Covers the
> sign-in path a Play reviewer walks: what the app enforces, how to configure
> Firebase, and how to prove it works in a **release** build.

## What the app accepts

Pinned by `store/app/test/features/auth/presentation/phone_sign_in_page_test.dart`:

| Input | Rule | Where |
|---|---|---|
| Phone | digits only, exactly 10, capped as you type | `phone_sign_in_page.dart` — `FilteringTextInputFormatter.digitsOnly` + `LengthLimitingTextInputFormatter(10)` |
| Phone sent to Firebase | `+91` + the 10 digits, always | `_formatPhoneNumber` |
| SMS code | digits only, exactly 6, auto-submits on the sixth digit | `otp-code-field` |

Consequences for the test number:

- It must be **`+91` plus exactly 10 digits** when entered in Firebase. Anything
  else is rejected by the app before Firebase is called.
- The fixed code must be **6 digits**. A shorter code can never be submitted and a
  longer one is truncated.
- The app does not check the leading digit, so a fictional number such as
  `9999999999` is fine. Firebase still refuses numbers that are obviously
  invalid, so prefer a well-formed fictional number.
- No real SMS is sent to a Firebase test number — that is expected, not a bug.

## Before the review

1. **Firebase Console → Authentication → Phone → test phone numbers.**
   Add the number in E.164 form (`+91XXXXXXXXXX`) with a 6-digit code. Limit is
   10 numbers per project; the number must not belong to a real person.
2. **Add Play App Signing's SHA-1 and SHA-256** to the Firebase Android app.
   Without it, phone auth in the Play-installed build fails with the same
   "something went wrong" surface as a bad number.
3. **Seed the Demo Shop** for the reviewer's UID (see §2.3 in the tracker), then
   disable the seeding endpoint again.
4. **Play Console → App content → App access.** Declare that sign-in is
   required, give the test number and code, and use *Any other instructions* to
   say the login is a one-time SMS code and that no SMS will arrive because the
   number is a test number. Play names OTP as a case for that field.

## Release-mode rehearsal

Do this with the artifact that will be uploaded, not a debug build:

- [ ] Install from the uploaded track (internal testing is fine), not `flutter run`
- [ ] Enter the test number — keyboard shows digits, the field stops at 10
- [ ] "Send code" advances to the code screen without a reCAPTCHA/web fallback
- [ ] Enter the 6-digit code — it submits on the sixth digit, no button needed
- [ ] Land in the Demo Shop with products, stock and 5 sample bills visible
- [ ] Ring up one bill end to end
- [ ] Profile → Delete account shows the confirmation and the privacy contact
- [ ] Re-seed if the demo account was deleted — there is no protection; follow
      [demo-shop-runbook.md](demo-shop-runbook.md)

## Failure signatures

| Symptom | Likely cause |
|---|---|
| App rejects the number before any network call | Test number not `+91` + 10 digits, or it was entered in console with spaces |
| Code screen appears, nothing happens after 6 digits | Code in Firebase is not 6 digits, or the number was added after the app was built |
| reCAPTCHA or "verify you are human" appears | Play App Signing SHA missing from Firebase; app verification fell back to web |
| `auth/app-not-authorized` or generic failure only in the Play build | SHA mismatch — the upload key's SHA was added instead of Play's |
| Reviewer lands on an empty shop | Seed was not run for that UID, or the Demo Shop was deleted |

## Not covered here

- The Console field values themselves — see
  [data-safety.md](data-safety.md) for Data safety.
- The six legal placeholders — `validate-legal` blocks the build until they are
  filled.
