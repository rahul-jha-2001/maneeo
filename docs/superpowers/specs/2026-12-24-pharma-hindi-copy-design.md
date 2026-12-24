# Pharmacy site: simpler everyday Hindi (Hinglish)

## Why

Pharmacy owners in UP and their counter customers should read the Hindi the
way they speak it: short, everyday words, with English words left in English
where people already say them that way. Textbook Hindi reads like a government
form and slows people down.

## What changes

- Every line in the `hi` block of `frontend/pharma/src/js/strings.js`
  (375 lines): sign-in, the owner app, the public store page, the counter QR
  sign, and error messages.
- Script: **Hindi letters, with English words mixed in** (decided). English
  brand and file-format names stay in Latin letters as they are now
  (Marg, Vyapar, Excel, CSV, PDF, QR, SMS, PTR, PTC, MRP, UPPC).
- The English (`en`) block is not touched. No layout or code changes.

## Style rules

1. Short sentences. One idea per sentence. Each Hindi sentence ends with "।".
2. Polite but plain: "आप", and verbs in the "करें" form. Drop "कृपया"
   (the "करें" form is already polite).
3. If a shopkeeper says the English word, write the English word in Hindi
   letters: स्टॉक, फ़ाइल, अपलोड, पब्लिश, लिंक, लाइसेंस, चेक, सेव, अपडेट, प्रिंट,
   डाउनलोड, स्टाफ़, सेटिंग, कोड, नंबर, एक्सपायरी, बैच.
4. One word per idea everywhere (table below), so the same thing is never
   called two names on two screens.
5. Labels stay as short as the English; placeholders and examples use real
   UP names (शर्मा मेडिकल स्टोर, लखनऊ).

## Word list

| Today | Use instead | Why |
|---|---|---|
| दुकान / फ़ार्मेसी / स्टोर (for the user's own business) | **मेडिकल स्टोर** when naming the kind of shop; **दुकान** in everyday lines ("दुकान की जानकारी") | Shopkeepers say both; "फ़ार्मेसी" stays only in the brand name, "अस्पताल फ़ार्मेसी" and "फ़ार्मासिस्ट" |
| रेट / दाम | **रेट** | One word; "रेट लिस्ट" is already the common term |
| दोबारा / फिर से | **फिर से** | One word |
| इम्पोर्ट करें | **अपलोड करें** (and "स्टॉक अपडेट हो गया" for the done message) | Owners never say import; they upload a file |
| मात्रा | keep **मात्रा** (owner's call) | Familiar from bills and the stock register |
| पूरी संख्या | **पूरा नंबर (जैसे 10)** | संख्या is textbook |
| अंकों का (6 अंकों का कोड) | **डिजिट**: "6 डिजिट का कोड", "10 डिजिट का मोबाइल नंबर" | Everyday speech |
| उदाहरण / नमूना | **सैंपल** ("सैंपल फ़ाइल"), **जैसे** inside sentences | |
| धारक (लाइसेंस धारक) | **लाइसेंस किसके नाम** / **नाम** | धारक is legal-form Hindi |
| वैध (तक वैध, कब से वैध) | keep **वैध** (owner's call) | Familiar from licences themselves |
| सहमति / सहमत हूँ | **मंज़ूरी** / **मुझे मंज़ूर है** | |
| दर्ज | **लिखा / डाला** | |
| लागू (कब से लागू) | **कब से** | |
| जारी करने वाला दफ़्तर | **किस दफ़्तर ने दिया** | |
| शुरुआती स्टॉक | **शुरू का स्टॉक** | |
| माल आया / माल गया / गिनती | keep (already everyday) | |
| रजि. नं. | keep (common on shop boards) | |
| झलक | **प्रीव्यू** | |
| मुख्य | **मेन** | |
| ताकि | **जिससे** | |
| हिसाब (स्टॉक का हिसाब) | keep (everyday) | |
| एक्सेस (इस दुकान का एक्सेस) | keep | |
| कोशिश करें | keep ("फिर से कोशिश करें") | everyday |
| ज़रूरी नहीं | keep | everyday |

## Words never to use

The existing test already blocks सत्यापित, प्रकाशित, परिसर, पूर्णांक, निष्क्रिय,
प्राधिकरण, आमंत्रण, सहेज. Add: कृपया, धारक, सहमति, संख्या, नमूना,
उदाहरण, दर्ज, लागू, इम्पोर्ट, दोबारा, अंकों, शुरुआती, झलक, मुख्य, ताकि, दाम.

## Checks

- `frontend/pharma/tests/i18n.test.mjs`: extend the banned-words test with the
  new list; keep the existing checks (every key in both languages, Hindi
  sentences end with "।").
- Before/after table of every changed line for the owner to read.
- Screenshots of Home, Stock upload and the store page in Hindi at phone width.

## Left to the writer

Exact wording of each line, within the rules and word list above.
