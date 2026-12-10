# Masar | مسار التركيز

نسخة Flutter بواجهة عربية أصلية جديدة، ومؤقت Android بخدمة أمامية. صُممت شاشة المؤقت حول قراءة واضحة وعداد انسيابي: يحتفظ Android بمرجع الوقت باستخدام `elapsedRealtime`، وتحسب الواجهة الوقت المتبقي محلياً من ساعة أحادية الاتجاه وتعيد رسم الحلقة مع إطارات الشاشة. عند العودة من الخلفية تُقرأ القيمة الدقيقة من محرك Android من جديد.

تتضمن النسخة عشر طرق عرض قابلة للتبديل، بينها الشمعة والامتلاء الناعم. لا تتضمن الشكل الحلزوني أو الرسوم المتعرجة. التكتكة الاختيارية مطفأة افتراضياً، والتذكير الدوري قابل للضبط، ويمكن تفعيل تأكيد الرجوع في وضع التركيز. لا يمنع وضع التركيز المكالمات أو أزرار النظام. عند إنهاء الجلسة تُمسح المهمة والمدة المنتهية من الحالة المحفوظة.

## التهيئة والاختبارات

أنشئ قالب Android القياسي من جذر Flutter:

```sh
flutter create --platforms=android --org org.masar --project-name focus --android-language java .
flutter pub get
flutter analyze
flutter test
```

يشغّل GitHub Actions هذه الفحوصات ثم يبني إصدار Android release لمعمارية ARM64 فقط. يفحص الـAPK الناتج ويتوقف إذا تجاوز 20,000,000 بايت، ثم ينشره مع ملف مصدر قابل للتنزيل. توقيع البناء تجريبي. يلزم اختبار التثبيت والتجربة على هاتف فعلي قبل وصف الأداء على Redmi Note 14 5G أو HyperOS.

قد تقيد إعدادات البطارية أو الإشعارات الصوت في الخلفية. لا تدّعي اختبارات Flutter الآلية قياس معدل الإطارات على الهاتف.


## Flow daily schedule

Masar 0.5.0 includes a daily Flow planner: local tasks with start/end times, previous/current/next display, and automatic switching from device time. Overlapping and reversed ranges are rejected. The clock is separated from the large timer graphic, and controls stay above Android system navigation. Release builds use a persistent PKCS#12 key only through GitHub Actions secrets; keep the private backup and password outside this public repository. A new certificate is not guaranteed to install over an APK signed with another certificate.
