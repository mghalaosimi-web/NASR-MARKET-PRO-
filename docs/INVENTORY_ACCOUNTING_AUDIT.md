# التدقيق الهندسي المحدّث للمخزون والوحدات والدفعات والمستودعات والمحاسبة — NASR MARKET PRO

**تاريخ المراجعة:** 2026-12-04  
**فرع المصدر الذي شمله التحقق والاختبار:** `feature/supermarket-batches-weight`  
**Commit المصدر الذي اجتاز Linux validation:** `a50f3f496813606c50abbcfc7d04b49d046f9639`  
**قاعدة البيانات:** SQLite محلية — schema version 20  
**حالة الدمج:** PR #1 مفتوح ومسودة؛ لم يتم الدمج إلى `main`  
**حالة الإنتاج:** لم يتم تشغيل migrations على قاعدة متجر حية، ولم يتم نشر إصدار.

> هذا التقرير يحل محل التقييم السابق الذي وصف وحدات التعبئة والدفعات والمستودعات والقيود المحاسبية بأنها غير موجودة. هذه الأجزاء موجودة الآن في فرع التطوير، لكن وجودها لا يعني اكتمال قبولها التشغيلي أو جاهزيتها للإنتاج.

## 1. الحكم التنفيذي

النظام تجاوز مرحلة المخزون البسيط: يحتوي فرع التطوير على أساس فعلي للوحدات المتعددة والكميات الكسرية والدفعات والصلاحية وFEFO والمستودعات والتحويلات والجرد ومرتجعات الموردين والقيود المحاسبية المزدوجة.

**الحكم الحالي: جاهزية جزئية متقدمة للاختبار الوظيفي، وليست جاهزية إنتاجية لمتجر فعلي بعد.**

أسباب عدم القبول للإنتاج:
- الجرد لا يدعم العدّ المستقل لكل دفعة.
- لا توجد دورة مكتملة لإلغاء/عكس مستندات البيع والشراء على مستوى المستند الأصلي.
- idempotency لا تغطي جميع العمليات المعدّلة؛ تمت إضافة منع تكرار مرتجعات البيع في migration v20، وتنتظر اختبارات النسخة الجديدة الاعتماد.
- مرتجع الشراء يخفض مستحق المورد، لكنه لا ينفذ مسار رد نقدي/تسوية نقدية.
- Outbox محلي فقط؛ لا يوجد عامل توصيل سحابي أو حل تعارضات بين الأجهزة.
- نقل البيانات عبر LAN يستخدم HTTP غير مشفر.
- آلية التشفير المخصصة تحتاج استبدالاً بتشفير موثّق قياسي أو مراجعة مستقلة متخصصة.
- اختبارات الاستعادة من النسخ الاحتياطية لا تثبت بعد رفض الأرشيف التالف وسلامة rollback في جميع حالات الفشل.
- FIFO غير مطبق؛ تقييم التكلفة يستخدم المتوسط المرجح.
- لم تكتمل مراجعة الترحيل المحاسبي للأرصدة الافتتاحية والتسويات على بيانات متجر فعلية.

## 2. الحالة التقنية الفعلية

### 2.1 قاعدة البيانات والترحيلات

الملف: `source/lib/src/server/db.dart`

- إصدار المخطط الحالي: **19**.
- الترحيلات v10–v20 تضيف تدريجياً:
  - كميات الأساس بوحدة milli.
  - وحدات تعبئة خاصة بكل منتج ومعامل تحويل.
  - المستودعات وأرصدة المخزون حسب المستودع.
  - الدفعات وتواريخ الإنتاج والانتهاء.
  - جداول الحسابات والقيود وأسطر القيود.
  - ربط مبيعات الدفعات بتخصيصات الصرف والمرتجعات.
  - مفاتيح idempotency لبعض المستندات وOutbox محلي.
  - كمية الأساس وتكلفة الأساس في بنود الشراء.
  - تحويلات المستودعات.
  - مستندات الجرد ولقطات الأرصدة.
  - مستندات مرتجعات المشتريات.
  - Triggers لمنع تكرار الباركود بين المنتج ووحدات تعبئته.
  - مستندات مرتجعات البيع وبنودها ومفتاح idempotency فريد.
- الترحيلات الجديدة أُلحقت بعد القديمة؛ لم تُعدّل الترحيلات السابقة في هذا المسار.

### 2.2 وحدات التعبئة والكميات الكسرية

الملفات: `routes_inventory.dart`, `routes_pos.dart`, `routes_stock.dart`

- لكل منتج وحدة أساس ووحدات تعبئة مرتبطة به.
- التحويل يتم بمعامل `factorMilli`؛ لا يفترض أن الكرتون أو الشوال له عدد ثابت لجميع المنتجات.
- API يدعم البيع والشراء بوحدات تعبئة وكميات كسرية إلى ثلاث منازل عشرية.
- اختبارات تغطي تحويلات الكرتون متعدد المستويات، الوزن، شراء الشوال، الكمية الكسرية، ومنع تجاوز حدود الأعداد الصحيحة.
- بعض الشاشات القديمة خارج POS والمشتريات لا تزال تستخدم إدخالاً صحيحاً فقط؛ يلزم توحيدها قبل قبول تجربة المستخدم كاملة.

### 2.3 الدفعات والصلاحية وFEFO

- استلام دفعات برقم تشغيلة وتاريخ إنتاج/انتهاء وكمية وتكلفة.
- تقرير الدفعات القريبة من الانتهاء.
- تخصيص البيع من الدفعات وفق FEFO للدفعات ذات الصلاحية الأقرب.
- حفظ تخصيصات الدفعات داخل بند البيع.
- إرجاع الكمية إلى الدفعة الأصلية التي صُرفت منها، بدلاً من إضافة المرتجع إلى دفعة أحدث.
- دعم عزل الدفعة والتخلص من كمية تالفة/منتهية مع حركة مخزون وقيد محاسبي.
- اختبارات API تغطي استلام الدفعات، منع تكرار رقم الدفعة، تواريخ غير صحيحة، FEFO، المرتجعات، العزل والتخلص.
- ما يزال يلزم اختبار سيناريوهات انتهاء الصلاحية المتزامنة مع البيع والتحويل، والتسويات التشغيلية للدفعات المغلقة أو المحجوزة.

### 2.4 المستودعات والتحويلات

- يوجد مستودع افتراضي وجدول أرصدة لكل منتج/مستودع.
- التحويل بين المستودعات ينشئ مستنداً وبنوداً وحركات خروج/دخول.
- التحويلات التي تشمل دفعات تنقل رقم التشغيلة وتاريخ الانتهاء والتكلفة وتحافظ على رصيد الدفعة.
- اختبارات تغطي التحويل العادي والتحويل الذي يحافظ على بيانات الدفعة.
- لا بد من اختبار المصالحة على نطاق كامل: مجموع أرصدة المستودعات مقابل رصيد المنتج، ومجموع الدفعات مقابل رصيد المستودع والمنتج بعد كل نوع حركة.

### 2.5 الجرد

- يوجد مستند جرد بحالة مسودة واعتماد.
- يتم حفظ الرصيد المتوقع ووقت تحديثه عند إنشاء الجرد.
- الاعتماد يرفض اللقطة القديمة إذا حدثت حركة مخزون بعد بدء الجرد.
- اعتماد الفروقات يحدث رصيد المستودع والمنتج ويسجل حركة وقيداً متوازناً.
- **قيد معروف:** إنشاء الجرد يرفض حالياً المنتجات التي لها دفعات؛ لا يوجد جدول/تدفق لعدّ كل دفعة على حدة. هذا يمنع اعتبار الجرد مكتملاً للسوبر ماركت الذي يتتبع الصلاحية.

### 2.6 المشتريات والموردون ومرتجعات الشراء

- الشراء يدعم وحدات التعبئة وتحويل الكمية والتكلفة إلى وحدة الأساس.
- يدعم حفظ رقم الدفعة وتاريخ الانتهاء عند إدخالهما.
- يتم تحديث تكلفة الأساس وفق المتوسط المرجح.
- مرتجع الشراء يحد من الكمية المرتجعة مقابل الكمية المستلمة، ويخصم المخزون من الدفعة/المستودع المرتبط، ويحدّث مستحق المورد ويسجل قيد فرق التقييم.
- يوجد idempotency key لإنشاء الشراء ومرتجع الشراء.
- **قيد معروف:** مرتجع الشراء لا ينفذ حتى الآن مسار رد نقدي أو تسوية مبلغ مسترد من المورد. كما يلزم اختبار المرتجع بعد تحويل الدفعة إلى مستودع آخر؛ التنفيذ الحالي يرفضه إذا لم يعد الرصيد متاحاً في المستودع الأصلي.

### 2.7 المبيعات ونقطة البيع

- فحص توفر المخزون النهائي يحدث داخل معاملة SQLite `BEGIN IMMEDIATE` لمنع بيع آخر كمية مرتين عند التزامن.
- POS يدعم وحدات التعبئة والكميات الكسرية.
- تكلفة المنتج وسعر البيع التاريخيان يحفظان في بند البيع.
- تخصيص الدفعات يتم وفق FEFO، والمرتجع يعيد الكمية إلى تخصيص الدفعة الأصلية.
- توجد اختبارات للمبيعات المتزامنة، والبيع بالوزن/التعبئة والمرتجعات الكسرية.
- idempotency key موجود لإنشاء فاتورة البيع، وأضيف إلى مستندات مرتجعات البيع في v20.
- مسار مرتجع البيع ينفذ قراءة الكمية المتبقية والتحقق وتسجيل المرتجع داخل معاملة SQLite واحدة، لتجنب تجاوز الكمية عند الطلبات المتزامنة.
- اختبارات انحدار جديدة تغطي إعادة الطلب بالمفتاح نفسه ومنع طلبين متزامنين من إرجاع الكمية نفسها؛ نتائج CI لهذه النسخة لا تزال قيد الانتظار.
- إلغاء فاتورة البيع كاملاً مع عكس كل الحركات والقيود والمدفوعات لم يثبت اكتماله كدورة مستندية.

### 2.8 المحاسبة

- يوجد دليل حسابات وشجرة حسابات وجداول قيود يومية وأسطر قيود.
- توجد عمليات ترحيل مزدوج للعمليات المدعومة: مخزون افتتاحي، مشتريات، مبيعات وتكلفة مبيعات، تحصيلات العملاء، مدفوعات الموردين، المصروفات، مرتجعات المبيعات، تسويات/تخلص المخزون، الجرد، ومرتجعات الشراء.
- توجد واجهات API لعرض اليومية وتفاصيل القيد وعكس القيد وميزان المراجعة.
- اختبارات المخزون تتحقق من توازن مدين/دائن في سيناريوهات متعددة.
- المتوسط المرجح هو طريقة تقييم التكلفة الحالية؛ FIFO غير موجود.
- توازن ميزان المراجعة وحده لا يثبت صحة كل القيود أو اكتمال دليل الحسابات أو ترحيل الأرصدة الافتتاحية؛ يلزم اختبار مصالحة محاسبية شاملة من المستند إلى الأستاذ العام.

### 2.9 منع التكرار والمزامنة

- جدول `sync_outbox` يحفظ أحداثاً محلية مع حالة ومحاولات وخطأ وآخر تحديث.
- يتم تسجيل أحداث للعمليات التجارية الأساسية.
- idempotency keys موجودة لإنشاء البيع والشراء ومرتجعات الشراء.
- لا يوجد remote delivery worker أو retry/backoff فعلي إلى خدمة سحابية للعمليات التجارية، ولا بروتوكول deduplication/conflict resolution بين قواعد أجهزة متعددة.
- لا يجوز وصف النظام بأنه يدعم مزامنة مبيعات ومشتريات متعددة الأجهزة حتى يتم بناء واختبار هذه الطبقة.

## 3. أدلة الاختبار الحالية

على commit الخط الأساس السابق `9abe5438ccaad5f1fc70a51831e7303beb014983`:

- آخر تشغيل ناجح للخط الأساس السابق: [47249121778](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47249121778). تشغيلات التحقق من v20: [47250364643](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47250364643) و[47250357506](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47250357506) ما تزال قيد التنفيذ عند تحديث التقرير.
- Linux validation job: **نجاح**.
- `flutter test --reporter expanded`: **111 اختباراً ناجحاً**.
- `flutter analyze --no-fatal-infos`: اكتمل دون أخطاء/تحذيرات مانعة، مع **69 تشخيصاً من مستوى info**.
- Windows build/installer job كان قيد التنفيذ عند كتابة هذا التقرير؛ لا يتم تسجيل نجاح Windows لهذا commit حتى تكتمل المهمة بنجاح.
- نجاح Windows installer السابق يخص commit أقدم ولا يُنقل تلقائياً إلى commit الحالي.

## 4. الأمن والنسخ الاحتياطي — موانع إطلاق

1. خادم LAN يستمع على `InternetAddress.anyIPv4` عبر HTTP على المنفذ 8743. Bearer authentication لا يشفر كلمات المرور أو رموز الجلسات أثناء النقل. لا تعرض الخدمة على شبكة عامة أو غير موثوقة.
2. `secret_box.dart` يحتوي بناء تشفير مخصصاً؛ يجب عدم اعتباره تشفيراً إنتاجياً قبل استبداله بتشفير موثّق قياسي أو مراجعة متخصصة مستقلة وخطة تدوير مفاتيح وترحيل.
3. تجزئة كلمات المرور تستخدم PBKDF2-HMAC-SHA256 مع 60,000 تكرار وsalt؛ أي تغيير يتطلب خطة ترحيل متوافقة ولا يجوز تغيير تنسيق الهاش بصمت.
4. النسخ الاحتياطي يعتمد snapshot من SQLite وملف ZIP. توجد تغطية اختبارية لنسخ/استعادة البيانات بعد إعادة التشغيل، لكنها لا تثبت بعد جميع حالات رفض ZIP التالف أو manifest غير المطابق أو فشل الاستعادة في منتصف الكتابة مع ضمان بقاء النسخة الأصلية سليمة.
5. يلزم preflight شامل للأرشيف وقاعدة البيانات، `PRAGMA integrity_check`، نسخة رجوع قابلة للاستعادة، واختبارات failure injection قبل الاعتماد التشغيلي.

## 5. خطة الإغلاق ذات الأولوية

### P0 — سلامة الإطلاق
- تصميم وتأمين نقل LAN (TLS موثوق/تثبيت هوية الخادم أو قصر الخدمة على شبكة موثوقة مع ضوابط واضحة).
- استبدال التشفير المخصص بمكتبة AEAD قياسية وخطة ترحيل مفاتيح.
- استكمال اختبارات backup/restore والتلف والrollback.
- اختبارات سلبية شاملة للمصادقة والصلاحيات وWebSocket.
- اختبار تثبيت وترقية وإزالة Windows على head الحالي وتوثيق checksums.

### P1 — قبول متجر فعلي
- جرد على مستوى الدفعة مع حفظ الحالة/الصلاحية والتكلفة.
- إلغاء/عكس مستندات البيع والشراء مع عكس المخزون والخزنة والقيود بطريقة idempotent.
- idempotency لكل عملية معدّلة، وبالأخص مرتجعات البيع.
- ردود الموردين والتسويات النقدية.
- شاشات متسقة لإدخال الكميات الكسرية في كل مسارات المخزون.
- مصالحة آلية بين رصيد المنتج والمستودعات والدفعات وحركات المخزون.
- مصالحة مستندات المبيعات والمشتريات والخزنة والقيود والأستاذ العام.

### P2 — Android
- تحديد إصدارات Android المدعومة وسياسة التوقيع والملكية.
- اختبار الاكتشاف والاتصال وإعادة الاتصال والعمل دون اتصال والترحيلات على أجهزة فعلية.
- لا يتم إصدار APK/AAB كتوزيع إنتاجي قبل اعتماد الأمان والنقل.

### P3 — السحابة والفروع
- عامل Outbox دائم مع retry/backoff وdead-letter/replay.
- idempotent remote ingestion، ترتيب الأحداث، كشف التكرار، حل التعارضات، ومصالحة بين الفروع.
- اختبارات emulator وقواعد Firebase قبل تفعيل أي مشروع إنتاجي.

### P4 — التشغيل والنضج
- مراقبة وتشخيص منظم يحترم الخصوصية.
- سياسات الاحتفاظ بالنسخ والتحقق خارج الجهاز وتمارين استعادة دورية.
- مصفوفة ترحيل من الإصدارات السابقة، upgrade/rollback، واختبارات أداء وتزامن واقعية.

## 6. ضوابط التنفيذ

- كل التعديلات على `feature/supermarket-batches-weight` فقط.
- لا دمج إلى `main`، ولا نشر إصدار، ولا تشغيل ترحيلات على قاعدة إنتاج، ولا تفعيل مزامنة سحابية دون موافقة صريحة.
- كل اختبارات الترحيل والاستعادة على قواعد اختبارية مؤقتة.
- لا تعتبر أي مرحلة مكتملة دون اختبارات قبول موثقة لكل شرط.



## 7. Follow-up implementation — 2026-12-05 (supersedes affected rows above)

### Implemented
- v21 backfills pre-v20 sales-return aggregate counters into legacy return headers/items, preserving returned quantities and batch allocations. Original return timestamps and tenders remain explicitly unknown when the old source did not store them.
- v22 adds supplier cash refunds tied to purchase-return documents. Refunds are capped by the remaining return amount and actual supplier credit, and post a cash movement plus a balanced journal.
- v23 adds transactional idempotency storage with canonical request comparison and response replay. Reusing a key with different input is rejected with HTTP 409.
- v24 adds owner drawings account 3400.
- v25 adds safe cash account 1110, journals drawer over/short, moves counted-minus-kept cash to safe cash at close, supports owner-only safe-to-drawer transfers, and backfills historical closed-session transfers.
- v26 adds customer advances 2300 and repair service revenue 4400, with SQL backfill for historic repair payments, refunds and delivery revenue recognition.
- Repair payment runtime now journals deposits/collections/refunds and recognizes service revenue/receivables at delivery.
- Purchase-return quantity checks, duplicate-line checks, batch validation and stock mutation run within one transaction.
- Opening balances are accepted only for balanced balance-sheet accounts that are not operational control accounts.
- Accounting reconciliation reports trial balance, cash drawer, safe cash, customer receivables, supplier payables, customer advances and weighted-average inventory differences.
- Journal-only reversal of business source entries is blocked. Opening-balance entries can be reversed idempotently.

### Idempotency coverage
Sale/purchase creation and returns, supplier/customer payments and refunds, cash movement and close, stock adjustment, warehouse transfer, inventory-count approval, batch receipt/disposal, repair payment/delivery, opening balance and opening-balance reversal now support idempotency keys. The key remains optional for compatibility. Other mutation routes remain uncovered and this is not yet a claim of universal idempotency.

### Evidence
- Intermediate code SHA `ee724ade1eb40f362101bb39fd3d1ca7f63b539d` passed [GitHub Actions 47444260753](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47444260753): 122 tests passed; analysis completed with 71 info diagnostics and no blocking analyzer errors.
- A later migration test failed because its fixture omitted required `customers.phone`; the fixture was corrected. The later current-head CI run is required before treating that correction as verified.
- Current branch head is tracked in PR #1; exact-head Linux and Windows verification remain pending. Do not carry the intermediate 122-test result forward to a later SHA.

### Remaining accounting/operational blockers
- No complete cancellation/reversal workflows for sales, purchases, repair tickets or transfers. Business journals cannot be reversed independently of the source document.
- General opening balances for customers, suppliers, cash, bank, inventory and customer advances require operational subledger import paths; these are intentionally blocked from the generic opening-balance endpoint.
- Bank/e-wallet reconciliation is not implemented.
- Inventory reconciliation uses weighted-average product cost; batch-specific costing and batch-level stock counts remain incomplete.
- Remote outbox delivery, retry/backoff and conflict resolution remain incomplete.
- Security/transport acceptance and a disposable restore rehearsal remain release blockers.


## Merge status update — 2026-12-06

PR #1 was merged into `main` with merge commit `a36d613f4c78df90e51132a0657ed792c313015c` after exact-PR-head CI run [47573556036](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47573556036) passed Linux analysis and all **123 tests**, plus Windows build/package and installer install/PE-check/uninstall smoke test. The Windows artifact is [available from the run](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47573556036/artifacts/15955901206). It is not a signed release.

This merge changes source control only. No production DB, live migration, deployment or release was performed. The release blockers remain: plaintext LAN HTTP, bespoke cryptography pending standard AEAD migration, backup/restore drill and rollback acceptance, full source-document cancellation workflows, operational subledger opening balances, bank/e-wallet reconciliation, batch-specific valuation and batch-level counts, complete idempotency, remote outbox delivery/retry/conflict handling, and real-shop operational sign-off. Earlier instructions in this document saying “do not merge” describe the pre-approval state and are superseded by the recorded merge; the production/release restrictions remain in force.

## Post-merge verification refresh — 2026-12-06

- **Current source-control state:** PR #1 is merged to `main` at `a36d613f4c78df90e51132a0657ed792c313015c`.
- **Exact merge-commit CI:** push run [47579321612](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47579321612) completed successfully. Linux `validate` and Windows build/installer jobs both succeeded, including the test and installer smoke-test steps.
- This supersedes the stale opening status that says PR #1 is open/draft and the old schema v19 snapshot. Those statements are historical.
- **Production remains not accepted:** CI green does not establish live-shop readiness. No production database, live migration, deployment, or signed release was performed.
- Remaining gates: LAN transport and HTTP/WebSocket authorization; standard AEAD migration/key lifecycle; restore rehearsal on disposable clean/upgraded databases with integrity checks and rollback proof; source-document cancellation/reversal; operational subledger opening balances; bank/e-wallet reconciliation; batch-level counts and batch-specific valuation; full idempotency; remote outbox delivery/retry/conflict handling; real-store acceptance.