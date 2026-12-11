# Masar | مسار التركيز

مصدر تطبيق Flutter العربي للمؤقت المرئي ونظام فلو. المرشح 0.6.37+45 يضيف محددًا ثابتًا للرسم المكبر، ويجعل اختبار استمرار العداد عند تبديل العرض يقيس الأرقام دون تداخل انتقالات الحركة.

لم يُشغّل المرشح الجديد في CI بعد. يلزم اجتياز Flutter analyze والاختبارات والبناء ARM64 والتحقق من الحزمة والتوقيع والحجم قبل تسليم APK. اختبار الواجهة الآلي لا يعوض تجربة التطبيق على هاتف فعلي أو TalkBack، والتوصيات العشرون لم تكتمل.


Masar source candidate 0.6.38+46: stabilizes the timer continuity test by reading the active AnimatedSwitcher child separately in inline and fullscreen modes. CI status: not yet verified.
