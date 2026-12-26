// Maneeo website: language switch, WhatsApp links and the in-card demos.
// The page works without this file: English text, every demo in its finished
// state, and the WhatsApp buttons pointing at the contact section or email.
(function () {
  'use strict';
  var doc = document.documentElement;
  doc.classList.add('js');

  // Module names and their one-line descriptions are the app's own Hindi strings
  // (store/app/lib/l10n/app_hi.arb), so the website and the app use the same words.
  var HI = {
    skip: 'सीधे मुख्य भाग पर जाएँ',
    langGroup: 'भाषा',
    navCta: 'हमें मैसेज करें',
    heroTitle: 'पूरी किराना दुकान, एक फ़ोन से चलाएँ।',
    heroPill: 'अर्ली ऐक्सेस में मुफ़्त',
    heroLede: 'बिलिंग, स्टॉक, उधार, स्टाफ़ और ऑर्डर, WhatsApp पर आने वाले ऑर्डर भी, सब एक आसान Android ऐप में, जो काउंटर के लिए बना है।',
    ctaWhatsApp: 'WhatsApp पर मैसेज करें',
    heroSecondary: 'देखें इसमें क्या है',
    heroNote: 'Android ऐप, जल्द ही Google Play पर। अंग्रेज़ी, हिंदी और ओड़िया में चलता है।',

    billingTitle: 'बिलिंग',
    billingSub: 'आइटम स्कैन करें और बिल बनाएँ',
    billingBody: 'फ़ोन का कैमरा बारकोड पर रखें और सामान बिल में जुड़ जाता है। खुला आटा या तेल ग्राम या मिलीलीटर में बेचें, भीड़ में कई बिल एक साथ खुले रखें, और UPI या नकद लें।',
    billingPhone: 'उदाहरण: बिल 24 में चार सामान स्कैन होते हैं, कुल 491 रुपये होता है और UPI से भुगतान होता है।',
    bmTitle: 'बिलिंग मोड',
    bmSub: 'बिल #24 · उदाहरण',
    online: 'ऑनलाइन',
    toast1: 'आटा · 5 किलो जुड़ा',
    toast2: 'तूर दाल · 1 किलो जुड़ा',
    toast3: 'चीनी · 750 ग्राम जुड़ा',
    toast4: 'साबुन · 2 जुड़ा',
    item1: 'आटा · 5 किलो',
    item2: 'तूर दाल · 1 किलो',
    item3: 'चीनी · 750 ग्राम',
    item4: 'साबुन · 2',
    items0: '0 सामान',
    items1: '1 सामान',
    items2: '2 सामान',
    items3: '3 सामान',
    items4: '4 सामान',
    pay: 'भुगतान',
    paid: 'भुगतान हो गया · UPI',

    ordersTitle: 'ऑर्डर',
    ordersSub: 'पैक करें और सौंपें',
    ordersBody: 'ग्राहक आपकी दुकान के WhatsApp पर अपने शब्दों में ऑर्डर कर सकते हैं। Maneeo सामान और आपके दाम भेजता है, ग्राहक पक्का करता है, और ऑर्डर पैक करने के लिए यहाँ आ जाता है।',
    orderNew: 'नया ऑर्डर · उदाहरण',
    orderItems: '2 सामान · ₹158 · WhatsApp पर पक्का',
    accept: 'स्वीकार करें',
    packing: 'स्वीकार किया। ग्राहक को WhatsApp पर बता दिया।',

    customersTitle: 'ग्राहक',
    customersSub: 'उधार का बकाया और इतिहास',
    customersBody: 'कॉपी के बिना उधार। देखें किसका कितना बाकी है, कब से, और कब चुकाने को कहा था। भुगतान दो टैप में दर्ज करें।',
    due: '28 नवंबर तक',
    due2: 'आज देना है',
    due3: '2 दिसंबर तक',
    settled: 'चुकता',
    payNote: 'रमेश ने UPI से ₹380 दिए · उदाहरण',

    inventoryTitle: 'इन्वेंटरी',
    inventorySub: 'प्रोडक्ट और स्टॉक',
    inventoryBody: 'हर बिल के साथ स्टॉक घटता है, पैक्ड हो या खुला, ताकि पता रहे क्या खत्म हो रहा है और शेल्फ़ खाली होने से पहले मँगा लें।',
    stock1: 'सरसों तेल · 1 लीटर',
    stock2: 'आटा · 5 किलो',
    stock3: 'चीनी (खुली)',
    left4: '4 बचे',
    left3: '3 बचे',
    left18: '18 बोरी',
    left125: '12.5 किलो',
    low: 'कम',
    fine: 'स्टॉक में',
    soldNote: 'बिल #24 पर 1 बिका · उदाहरण',

    staffTitle: 'कर्मचारी',
    staffSub: 'दुकान का एक्सेस संभालें',
    staffBody: 'हर हेल्पर को अपना लॉगिन दें। वे काउंटर पर बिल बना सकते हैं, और पैसे, स्टॉक और सेटिंग कौन देखेगा, यह आप तय करते हैं।',
    staff1: 'आप',
    nMeena: 'मीना जी',
    nRamesh: 'रमेश',
    nSunita: 'सुनीता',
    nRaju: 'राजू',
    nPooja: 'पूजा',
    role1: 'मालिक · सब कुछ',
    role2: 'बिलिंग',
    role3: 'बिलिंग · इन्वेंटरी',

    promisesTitle: 'जिन बातों पर भरोसा कर सकते हैं',
    p1Title: 'अर्ली ऐक्सेस में मुफ़्त।',
    p1Body: 'जब तक हम दुकानदारों के साथ मिलकर Maneeo बना रहे हैं, अपनी दुकान में इसे बिना किसी खर्च के आज़माएँ।',
    p2Title: 'आपकी भाषा।',
    p2Body: 'ऐप अंग्रेज़ी, हिंदी और ओड़िया में चलता है, और WhatsApp ऑर्डर किसी भी मिली-जुली भाषा में आ सकते हैं।',
    p3Title: 'आपका डेटा आपका।',
    p3Body: 'हर दुकान सिर्फ़ अपने रिकॉर्ड देखती है। हम डेटा नहीं बेचते और विज्ञापन नहीं दिखाते।',

    closeTitle: 'देखें Maneeo आपकी दुकान कैसे चलाता है।',
    closeBody: 'हमें WhatsApp पर मैसेज करें, हम आपके साथ कदम-दर-कदम, हिंदी या अंग्रेज़ी में Maneeo सेट करेंगे। अर्ली ऐक्सेस में मुफ़्त।',
    closeNote: 'ईमेल पसंद है?',
    footerBy: 'Maneeo, Rahul Enterprise का प्रोडक्ट है।',
    footerNav: 'कानूनी जानकारी और संपर्क',
    footerPrivacy: 'प्राइवेसी पॉलिसी',
    footerDeletion: 'डेटा डिलीट करना'
  };
  var WA_TEXT = {
    en: 'Hi, I would like to try Maneeo in my shop.',
    hi: 'नमस्ते, मैं अपनी दुकान में Maneeo आज़माना चाहता/चाहती हूँ।'
  };
  var TITLE = {
    en: document.title,
    hi: 'Maneeo · पूरी किराना दुकान, एक फ़ोन से'
  };

  // English is the page itself; capture it once so the switch can go back.
  var EN = {};
  var textNodes = document.querySelectorAll('[data-i18n]');
  textNodes.forEach(function (el) {
    var key = el.getAttribute('data-i18n');
    if (!(key in EN)) EN[key] = el.textContent;
  });
  var attrNodes = document.querySelectorAll('[data-i18n-attr]');
  attrNodes.forEach(function (el) {
    var parts = el.getAttribute('data-i18n-attr').split(':');
    if (!(parts[1] in EN)) EN[parts[1]] = el.getAttribute(parts[0]) || '';
  });

  function store(key, value) {
    try {
      if (value === undefined) return localStorage.getItem(key);
      localStorage.setItem(key, value);
    } catch (e) { /* private mode or blocked storage: the switch still works */ }
    return null;
  }

  var waNumber = (document.body.getAttribute('data-wa-number') || '').replace(/\D/g, '');
  function updateWhatsAppLinks(lang) {
    if (!waNumber) return; // placeholder build: keep the #contact and mailto fallbacks
    var href = 'https://wa.me/' + waNumber + '?text=' + encodeURIComponent(WA_TEXT[lang]);
    document.querySelectorAll('.wa-link').forEach(function (a) {
      a.href = href;
      a.target = '_blank';
      a.rel = 'noopener';
    });
  }

  function setLang(lang) {
    var dict = lang === 'hi' ? HI : EN;
    textNodes.forEach(function (el) {
      var key = el.getAttribute('data-i18n');
      if (dict[key] != null) el.textContent = dict[key];
    });
    attrNodes.forEach(function (el) {
      var parts = el.getAttribute('data-i18n-attr').split(':');
      if (dict[parts[1]] != null) el.setAttribute(parts[0], dict[parts[1]]);
    });
    doc.lang = lang;
    if (TITLE[lang]) document.title = TITLE[lang];
    document.querySelectorAll('[data-lang]').forEach(function (b) {
      b.setAttribute('aria-pressed', String(b.getAttribute('data-lang') === lang));
    });
    updateWhatsAppLinks(lang);
    store('maneeo-lang', lang);
  }

  if (document.querySelector('[data-lang]')) {
    var initial = new URLSearchParams(location.search).get('lang') || store('maneeo-lang');
    if (initial !== 'en' && initial !== 'hi') {
      initial = (navigator.language || '').toLowerCase().indexOf('hi') === 0 ? 'hi' : 'en';
    }
    setLang(initial);
    document.querySelectorAll('[data-lang]').forEach(function (b) {
      b.addEventListener('click', function () { setLang(b.getAttribute('data-lang')); });
    });
  } else {
    updateWhatsAppLinks('en');
  }

  // Header hairline once the page scrolls.
  var header = document.querySelector('.site-header');
  if (header) {
    var onScroll = function () { header.classList.toggle('scrolled', window.scrollY > 8); };
    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();
  }

  // In-card demos. Inside each [data-play] block:
  //   data-at="ms"        the element appears at that time
  //   data-off-at="ms"    it disappears again (one value replacing another)
  //   data-press-at="ms"  a button looks pressed
  // Each block plays once when it scrolls into view, then rests in its
  // finished state, which is also what visitors without JS or with reduced
  // motion see.
  var reduce = window.matchMedia('(prefers-reduced-motion: reduce)');

  function play(block) {
    var timed = block.querySelectorAll('[data-at], [data-off-at], [data-press-at]');
    var end = 0;
    block.classList.add('playing');
    timed.forEach(function (el) {
      el.classList.remove('on', 'pressed');
      if (el.hasAttribute('data-press-at')) el.classList.add('unpressed');
      var at = el.getAttribute('data-at');
      var off = el.getAttribute('data-off-at');
      var press = el.getAttribute('data-press-at');
      if (at !== null) { end = Math.max(end, +at); setTimeout(function () { el.classList.add('on'); }, +at); }
      if (off !== null) { end = Math.max(end, +off); setTimeout(function () { el.classList.remove('on'); }, +off); }
      if (press !== null) { end = Math.max(end, +press); setTimeout(function () { el.classList.remove('unpressed'); }, +press); }
    });
    setTimeout(function () { block.classList.remove('playing'); }, end + 1200);
  }

  var blocks = document.querySelectorAll('[data-play]');
  if (reduce.matches || !('IntersectionObserver' in window)) {
    return; // the finished state is the CSS default
  }
  var seen = new IntersectionObserver(function (entries) {
    entries.forEach(function (entry) {
      if (!entry.isIntersecting) return;
      seen.unobserve(entry.target);
      play(entry.target);
    });
  }, { threshold: 0.45 });
  blocks.forEach(function (block) {
    block.classList.add('playing'); // hidden until it is seen
    block.querySelectorAll('[data-press-at]').forEach(function (el) { el.classList.add('unpressed'); });
    seen.observe(block);
  });
})();
