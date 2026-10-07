# Mobile MVP smoke test

Date: 2026-10-07

## Build and device

- Git revision tested: `177b1c8`
- Flutter: 3.47.6 stable
- Build: Android debug APK
- APK: `build/app/outputs/flutter-apk/app-debug.apk`
- APK SHA-256: `6f3e1855b0116c7774b05530e4dc73c25aa91c3fd46f1cd1e3b5c96cb502b20e`
- Device: Motorola moto g31 (`coful_g`)
- Android: 12
- Connection: paired wireless ADB

The APK was built, installed, and launched with `flutter run` on the physical
device. The application package is `com.example.unknown`.

## Automated gates

| Gate | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed lib test` | Pass; 31 files, 0 changed |
| `flutter analyze` | Pass; no issues found |
| `flutter test` | Pass; 69 tests |
| `flutter build apk --debug` | Pass; debug APK produced |
| `git diff --check` | Pass; no whitespace errors |

## Physical-device scenarios

| Scenario | Result | Evidence |
| --- | --- | --- |
| Camera permission grant and recovery | Pass | Camera preview rendered on the Moto G31. Camera permission was revoked through Android, restored, and the preview recovered after relaunch without reinstalling or clearing app data. |
| Packaged-product barcode scanning | Pass | Barcode `851438003886` was detected and routed once into product entry; the saved product appeared as `SUNKING 9w`. |
| Repeated-scan suppression | Pass | The continuously visible barcode produced one navigation/addition rather than repeated product entries. Duplicate events are also covered by `ScanGate` and inventory/billing widget tests. |
| Manual product without a barcode | Pass | Created `Rice` with an empty barcode, gram stock base unit, and kilogram selling option. It appeared in Inventory as `25000 gram • ₹53.00`. |
| Loose rice sale | Pass | Added `0.5 kg` to Bill #5. The line stored `500` base units and totaled `₹26.50`; completion reduced stock from 25,000 to 24,500 grams. |
| Packaged/piece sale | Pass | Added one `SUNKING 9w` piece at ₹80 to Bill #3 and completed it; stock reduced from 9 to 8 pieces. Packet-to-piece conversion also passes the quantity-model test. |
| Two simultaneous drafts | Pass | Bill #3 retained its ₹80 line while Bill #4 remained separately active and empty; switching and completing Bill #3 left Bill #4 intact. |
| Completed-sale stock deduction | Pass | Completing Bill #3 deducted one piece; completing Bill #5 deducted exactly 500 grams. |
| Restart persistence | Pass | Multiple force-stop/relaunch cycles retained both products, their updated stock, the active draft, and sequential bill numbering through Bill #6. |
| Insufficient-stock rejection | Pass | Bill #4 requested 9 pieces while only 8 remained. Completion was rejected, the 9-piece draft stayed intact, and inventory remained at 8. |

## Notes

- Android SDK Platform 35 and NDK `28.2.13676358` were required by this
  Flutter version and were installed before the successful build.
- An interrupted first NDK download was preserved outside the project under an
  `.interrupted-20261007` name before a clean SDK-manager installation.
- The debug APK is intentionally large and is not a release artifact.
