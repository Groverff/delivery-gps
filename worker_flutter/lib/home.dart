import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ctx.dart';
import 'fx.dart';
import 'gauges.dart';
import 'haptics.dart';
import 'map_screen.dart';
import 'models.dart';
import 'photo.dart';
import 'pulse.dart';
import 'receipt_screen.dart';
import 'sell.dart';
import 'settings.dart';
import 'shops.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'wbento.dart';
import 'widgets.dart';

/// الهيكل الرئيسي: شريط النبض أعلى الشاشة، المحتوى، وشريط تنقل عائم بأيقونات.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Ctx.of(context).tracker.apply();
    });
  }

  void _go(int i) {
    if (_tab == i) return;
    Hx.tap();
    setState(() => _tab = i);
  }

  Widget _dockItem(IconData icon, String label, int i) {
    final on = _tab == i;
    return Expanded(
      child: Pressable(
        onTap: () => _go(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: on ? C.violet.withValues(alpha: 0.16) : Colors.transparent, borderRadius: BorderRadius.circular(24)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: on ? 27 : 24, color: on ? C.glow : C.dim),
              const SizedBox(height: 3),
              AnimatedOpacity(opacity: on ? 1 : 0, duration: const Duration(milliseconds: 200), child: Text(label, style: tx(10.5, c: C.glow, w: FontWeight.w600))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Ctx.of(context);
    final st = c.st;
    final Widget body;
    switch (_tab) {
      case 1:
        body = const ShopsTab();
        break;
      case 2:
        body = const VanTab();
        break;
      case 3:
        body = const HistoryTab();
        break;
      default:
        body = const HomeTab();
    }
    return Scaffold(
      body: Stack(
        children: <Widget>[
          SafeArea(
            bottom: false,
            child: Column(
              children: <Widget>[
                PulseStrip(st: st, height: 52),
                _RemovedBanner(st: st),
                Expanded(child: body),
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12 + MediaQuery.of(context).padding.bottom * 0.5,
            child: GlassBox(
              blur: true,
              radius: 30,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              tint: C.violet,
              child: Row(
                children: <Widget>[
                  _dockItem(Icons.favorite_rounded, 'نبضي', 0),
                  _dockItem(Icons.storefront_rounded, 'المحلات', 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Pressable(
                      onTap: () {
                        Hx.light();
                        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MapScreen()));
                      },
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(gradient: C.brand, shape: BoxShape.circle, boxShadow: <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.6), blurRadius: 20, offset: const Offset(0, 4))]),
                        child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 28),
                      ),
                    ),
                  ),
                  _dockItem(Icons.inventory_2_rounded, 'سيارتي', 2),
                  _dockItem(Icons.receipt_long_rounded, 'السجل', 3),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// شريط يظهر حين يحذف المالك عملية (بيعًا أو تحصيلًا) سبق أن سجّلها العامل
class _RemovedBanner extends StatelessWidget {
  const _RemovedBanner({required this.st});
  final AppState st;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final n = st.removedNotes;
        if (n.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
          child: GlassBox(
            tint: C.warn,
            radius: 18,
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(children: <Widget>[
                  const Icon(Icons.delete_sweep_rounded, color: C.warn, size: 22),
                  const SizedBox(width: 8),
                  Expanded(child: Text(n.length == 1 ? 'حذف المالك عملية' : 'حذف المالك ${n.length} عمليات', style: tx(13.5, w: FontWeight.w700))),
                ]),
                const SizedBox(height: 4),
                for (final t in n.take(4)) Padding(padding: const EdgeInsets.only(top: 2), child: Text(t, style: tx(12, c: C.dim))),
                if (n.length > 4) Text('و${n.length - 4} أخرى', style: tx(11.5, c: C.faint)),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () {
                      Hx.tap();
                      st.clearRemovedNotes();
                    },
                    child: Text('حسنًا', style: tx(13.5, c: C.glow, w: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ───────────────────────── الرئيسية ─────────────────────────
class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  Shop? _next(AppState st) {
    // 1) أول مهمة من خطة المالك لم تُنجَز
    for (final t in st.tasks) {
      if ((t['status'] ?? 'todo') == 'todo') {
        final s = st.shopById(toS(t['shopId']));
        if (s != null) return s;
      }
    }
    // 2) أقرب محل لم يُزَر اليوم
    final visited = st.salesToday.map((s) => s.shopId).toSet();
    final cand = st.shops.where((s) => s.hasLocation && !visited.contains(s.id)).toList();
    if (cand.isEmpty) return null;
    final f = st.lastFix.value;
    if (f == null) return cand.first;
    final order = bestOrder(f.lat, f.lng, cand.map((s) => GeoPt(s.id, s.lat, s.lng)).toList());
    return st.shopById(order.first);
  }

  Future<void> _toggleShift(BuildContext context) async {
    final c = Ctx.of(context);
    final st = c.st;
    if (!st.shiftOn) {
      await st.setShift(true);
      await c.tracker.apply();
      Hx.heartbeat(quiet: true);
      if (context.mounted) showRevGauge(context, label: 'بدأ الدوام — طريق سالم');
      if (c.tracker.problem != null && context.mounted) {
        toast(context, c.tracker.problem == 'service_off' ? 'شغّل خدمة الموقع (GPS) في الهاتف' : 'اسمح للتطبيق بالوصول إلى الموقع', bad: true);
      }
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: C.surface2,
          title: Text('إنهاء الدوام؟', style: tx(18, w: FontWeight.w600)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('سيتوقف تسجيل مسارك.', style: tx(14, c: C.dim)),
              const SizedBox(height: 16),
              SizedBox(width: 250, child: SlideToConfirm(label: 'اسحب لإنهاء الدوام', color: C.bad, onConfirmed: () => Navigator.pop(ctx, true))),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('رجوع', style: tx(14, c: C.dim))),
          ],
        ),
      );
      if (ok == true) {
        await st.setShift(false);
        await c.tracker.apply();
        Hx.tap();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ctx.of(context);
    final st = c.st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final next = _next(st);
        final f = st.lastFix.value;
        final dist = (next != null && f != null) ? hav(f.lat, f.lng, next.lat, next.lng) : null;
        final on = st.shiftOn;
        return VehicleRefresh(
          onRefresh: () async {
            await st.sync();
          },
          child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('أهلًا ${st.workerName}', style: tx(21, w: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(dmy(DateTime.now()), style: tx(12.5, c: C.dim)),
                    ],
                  ),
                ),
                _SyncChip(st: st),
                const SizedBox(width: 6),
                IconButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                  icon: const Icon(Icons.settings_rounded, color: C.dim),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GlassBox(
              tint: on ? C.ok : null,
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? C.ok : C.faint, boxShadow: on ? <BoxShadow>[BoxShadow(color: C.ok.withValues(alpha: 0.7), blurRadius: 10)] : null),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(on ? 'الدوام نشط — مسارك يُسجَّل' : 'الدوام متوقف', style: tx(14.5, w: FontWeight.w600))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  BigButton(
                    icon: on ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    label: on ? 'إنهاء الدوام' : 'بدء الدوام',
                    danger: on,
                    onTap: () => _toggleShift(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            WorkerBento(st: st),
            const SizedBox(height: 16),
            Text('المحطة التالية', style: tx(14, c: C.dim, w: FontWeight.w600)),
            const SizedBox(height: 8),
            if (next == null)
              GlassBox(child: Row(children: <Widget>[const Icon(Icons.check_circle_rounded, color: C.ok), const SizedBox(width: 10), Text('لا محطات متبقية', style: tx(14))]))
            else
              GlassBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(Icons.storefront_rounded, color: C.glow, size: 26),
                        const SizedBox(width: 10),
                        Expanded(child: Text(next.name, style: tx(17, w: FontWeight.w600))),
                        if (dist != null) Tag(distStr(dist), icon: Icons.near_me_rounded),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Builder(builder: (_) {
                      final b = st.balanceOf(next.id);
                      return Row(children: <Widget>[if (b > 0) Tag('عليه ${money(b)} ${st.currency}', color: C.warn, icon: Icons.account_balance_wallet_outlined)]);
                    }),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: <Widget>[
                        IconAction(
                          icon: Icons.navigation_rounded,
                          label: 'توجّه',
                          primary: true,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MapScreen(destination: next))),
                        ),
                        IconAction(icon: Icons.shopping_cart_rounded, label: 'بيع', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SellScreen(shop: next)))),
                        IconAction(icon: Icons.payments_rounded, label: 'تحصيل', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CollectScreen(shop: next)))),
                        IconAction(icon: Icons.more_horiz_rounded, label: 'المزيد', onTap: () => showShopSheet(context, next)),
                      ],
                    ),
                  ],
                ),
              ),
            if (st.tasks.isNotEmpty) ...<Widget>[
              const SizedBox(height: 18),
              Text('خطة اليوم', style: tx(14, c: C.dim, w: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final t in st.tasks)
                Builder(builder: (_) {
                  final s = st.shopById(toS(t['shopId']));
                  final done = t['status'] == 'done';
                  if (s == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Pressable(
                      onTap: () => showShopSheet(context, s),
                      onLongPress: () {
                        Hx.heartbeat();
                        st.setTaskStatus(toS(t['id']), done ? 'todo' : 'done');
                      },
                      child: GlassBox(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: <Widget>[
                            Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: done ? C.ok : C.faint),
                            const SizedBox(width: 10),
                            Expanded(child: Text(s.name, style: tx(14.5, c: done ? C.dim : C.text))),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ],
          ),
        );
      },
    );
  }
}

class _SyncChip extends StatelessWidget {
  const _SyncChip({required this.st});
  final AppState st;

  @override
  Widget build(BuildContext context) {
    final pend = st.pendingCount;
    IconData icon = Icons.cloud_done_rounded;
    Color col = C.ok;
    String txt = '';
    if (st.syncing) {
      icon = Icons.sync_rounded;
      col = C.violetL;
    } else if (!st.online) {
      icon = Icons.cloud_off_rounded;
      col = C.warn;
      txt = pend > 0 ? '$pend' : '';
    } else if (pend > 0) {
      icon = Icons.cloud_upload_rounded;
      col = C.warn;
      txt = '$pend';
    }
    return Pressable(
      onTap: () {
        Hx.tap();
        st.sync();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(color: col.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Row(children: <Widget>[Icon(icon, size: 18, color: col), if (txt.isNotEmpty) ...<Widget>[const SizedBox(width: 4), Text(txt, style: tx(12, c: col, w: FontWeight.w600))]]),
      ),
    );
  }
}

// ───────────────────────── سيارتي ─────────────────────────
/// بضاعة السيارة: تظهر هنا كل منتجاتي مباشرة، وأكتب بنفسي الكمية الموجودة فعلًا بجانب كل منتج.
class VanTab extends StatefulWidget {
  const VanTab({super.key});

  @override
  State<VanTab> createState() => _VanTabState();
}

class _VanTabState extends State<VanTab> {
  bool _edit = false;
  bool _busy = false;
  final Map<String, TextEditingController> _ctl = <String, TextEditingController>{};
  final TextEditingController _find = TextEditingController();

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    _find.dispose();
    super.dispose();
  }

  TextEditingController _c(String pid, double cur) => _ctl.putIfAbsent(pid, () => TextEditingController(text: cur <= 0 ? '' : qtyStr(cur)));

  void _bump(String pid, double cur, double d) {
    Hx.tap();
    final c = _c(pid, cur);
    final v = parseNum(c.text) + d;
    c.text = v <= 0 ? '' : qtyStr(v);
    setState(() {});
  }

  Future<void> _save(AppState st, Map<String, double> changes) async {
    setState(() => _busy = true);
    try {
      await st.setVan(changes);
      Hx.heartbeat();
      if (mounted) {
        toast(context, 'تم حفظ كميات السيارة');
        _ctl.clear();
        setState(() => _edit = false);
      }
    } catch (e) {
      Hx.warn();
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final all = st.products.toList()
          ..sort((a, b) {
            final c = a.company.compareTo(b.company);
            return c != 0 ? c : a.name.compareTo(b.name);
          });
        final q = normDigits(_find.text).trim().toLowerCase();
        final shown = all.where((p) => q.isEmpty || p.name.toLowerCase().contains(q) || p.company.toLowerCase().contains(q)).toList();
        var kinds = 0;
        var value = 0.0;
        for (final p in all) {
          final v = st.vanQty(p.id);
          if (v > 0) {
            kinds++;
            value += v * p.price;
          }
        }
        final changes = <String, double>{};
        if (_edit) {
          for (final p in all) {
            final c = _ctl[p.id];
            if (c == null) continue;
            final nv = parseNum(c.text);
            final cur = st.vanQty(p.id) < 0 ? 0.0 : st.vanQty(p.id);
            if ((nv - cur).abs() > 0.0001) changes[p.id] = nv;
          }
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text('بضاعة سيارتي', style: tx(21, w: FontWeight.w700))),
                Pressable(
                  onTap: _busy
                      ? null
                      : () {
                          Hx.tap();
                          _ctl.clear();
                          setState(() => _edit = !_edit);
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: _edit ? C.surface2 : C.violet.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(20), border: Border.all(color: _edit ? C.line : C.violetL)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                      Icon(_edit ? Icons.close_rounded : Icons.edit_rounded, size: 17, color: C.violetL),
                      const SizedBox(width: 6),
                      Text(_edit ? 'إلغاء' : 'تحديد الكميات', style: tx(12.5, w: FontWeight.w600)),
                    ]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _vanHero(st, all, kinds, value),
            const SizedBox(height: 12),
            if (_edit) ...<Widget>[
              Text('اكتب الكمية الموجودة فعلًا في سيارتك لكل صنف، ثم اضغط حفظ.', style: tx(12.5, c: C.dim, h: 1.5)),
              const SizedBox(height: 10),
              if (changes.isNotEmpty) ...<Widget>[
                BigButton(icon: Icons.check_rounded, label: 'حفظ ${changes.length} تغيير', height: 52, busy: _busy, onTap: () => _save(st, changes)),
                const SizedBox(height: 12),
              ],
            ] else if (kinds == 0 && all.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GlassBox(child: Row(children: <Widget>[const Icon(Icons.touch_app_rounded, color: C.violetL), const SizedBox(width: 10), Expanded(child: Text('اضغط «تحديد الكميات» واكتب ما في سيارتك من كل صنف.', style: tx(13.5, c: C.dim, h: 1.5)))])),
              ),
            if (all.length > 8)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: _find,
                  onChanged: (_) => setState(() {}),
                  style: tx(15),
                  decoration: InputDecoration(hintText: 'بحث عن منتج', hintStyle: tx(14, c: C.faint), prefixIcon: const Icon(Icons.search_rounded, color: C.violetL, size: 21)),
                ),
              ),
            if (all.isEmpty)
              GlassBox(child: Row(children: <Widget>[const Icon(Icons.inbox_rounded, color: C.dim), const SizedBox(width: 10), Expanded(child: Text('لا توجد منتجات مخصّصة لك بعد. اطلب من المالك إضافتها.', style: tx(13.5, c: C.dim, h: 1.5)))])),
            if (_edit)
              for (final p in shown) _row(st, p)
            else if (shown.isNotEmpty)
              CargoGrid(
                lowAt: 3,
                slots: <CargoSlot>[
                  for (final p in shown)
                    CargoSlot(name: p.name, qty: st.vanQty(p.id) < 0 ? 0.0 : st.vanQty(p.id), unit: p.unit, photo: p.photo, note: boxText(st.vanQty(p.id) < 0 ? 0.0 : st.vanQty(p.id), st.boxOf(p))),
                ],
                onTap: (i) {
                  Hx.tap();
                  setState(() => _edit = true);
                },
              ),
          ],
        );
      },
    );
  }

  /// بطاقة رأس: عدّاد تعبئة السيارة + شريط حصص الأصناف بقيمتها
  Widget _vanHero(AppState st, List<Product> all, int kinds, double value) {
    const palette = <Color>[C.violetL, C.glow, C.ok, C.warn, C.pink, C.dim];
    final vals = <MapEntry<String, double>>[];
    for (final p in all) {
      final q = st.vanQty(p.id);
      if (q > 0) vals.add(MapEntry<String, double>(p.name, q * (p.price > 0 ? p.price : 1)));
    }
    vals.sort((a, b) => b.value.compareTo(a.value));
    final top = vals.take(5).toList();
    var rest = 0.0;
    for (var i = 5; i < vals.length; i++) {
      rest += vals[i].value;
    }
    final segs = <LoadSeg>[
      for (var i = 0; i < top.length; i++) LoadSeg(top[i].value, palette[i % palette.length]),
      if (rest > 0) LoadSeg(rest, C.faint),
    ];
    return GlassBox(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      child: Row(
        children: <Widget>[
          ArcGauge(value: kinds.toDouble(), max: all.isEmpty ? 1.0 : all.length.toDouble(), label: 'أصناف جاهزة', unit: 'من ${all.length}', size: 118, color: kinds == all.length ? C.ok : C.glow),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('قيمة الحمولة', style: tx(11.5, c: C.dim)),
                CountUp(value: value, format: (v) => '${money(v)} ${st.currency}', style: tx(21, w: FontWeight.w800)),
                const SizedBox(height: 10),
                LoadBar(segs: segs),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: <Widget>[
                    for (var i = 0; i < top.length && i < 3; i++)
                      Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: palette[i % palette.length], shape: BoxShape.circle)),
                        const SizedBox(width: 4),
                        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 84), child: Text(top[i].key, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(10.5, c: C.dim))),
                      ]),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(AppState st, Product p) {
    final raw = st.vanQty(p.id);
    final cur = raw < 0 ? 0.0 : raw;
    final nb = st.boxOf(p);
    final boxes = boxText(cur, nb);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: _edit
            ? null
            : () {
                Hx.tap();
                setState(() => _edit = true);
              },
        scale: 0.98,
        child: GlassBox(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  PhotoThumb(path: p.photo, icon: Icons.inventory_2_rounded, color: C.violetL, size: 46, radius: 14),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(14.5, w: FontWeight.w600, h: 1.3)),
                        if (p.company.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(p.company, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim))),
                        if (!_edit && boxes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(boxes, style: tx(11.5, c: C.glow, w: FontWeight.w600))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_edit)
                    _stepper(p.id, cur)
                  else ...<Widget>[
                    Text(qtyStr(cur), style: tx(22, w: FontWeight.w700, c: cur <= 0 ? C.faint : (cur <= 3 ? C.warn : C.text))),
                    const SizedBox(width: 4),
                    Text(p.unit, style: tx(11.5, c: C.dim)),
                  ],
                ],
              ),
              if (_edit && nb >= 2)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      _boxBtn('+ صندوق (${qtyStr(nb)})', () => _bump(p.id, cur, nb)),
                      _boxBtn('− صندوق', () => _bump(p.id, cur, -nb)),
                      if (boxText(parseNum(_c(p.id, cur).text), nb).isNotEmpty) Text(boxText(parseNum(_c(p.id, cur).text), nb), style: tx(11.5, c: C.glow, w: FontWeight.w600)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _boxBtn(String label, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: C.violet.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.violetL)),
        child: Text(label, style: tx(12, w: FontWeight.w600)),
      ),
    );
  }

  Widget _stepper(String pid, double cur) {
    Widget btn(IconData icon, double d) {
      return Pressable(
        onTap: () => _bump(pid, cur, d),
        child: Container(
          width: 34,
          height: 40,
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
          child: Icon(icon, size: 19, color: C.violetL),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          btn(Icons.remove_rounded, -1),
          SizedBox(
            width: 58,
            child: TextField(
              controller: _c(pid, cur),
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,٠-٩٫]'))],
              style: tx(15, w: FontWeight.w700),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(isDense: true, hintText: '0', hintStyle: tx(15, c: C.faint), contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11)),
            ),
          ),
          btn(Icons.add_rounded, 1),
        ],
      ),
    );
  }
}

// ───────────────────────── السجل ─────────────────────────
class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final items = <_H>[
          ...st.sales.map((s) => _H(s.time, sale: s)),
          ...st.payments.map((p) => _H(p.time, pay: p)),
        ]..sort((a, b) => b.time.compareTo(a.time));
        final out = <Widget>[];
        String? lastDay;
        for (final h in items.take(150)) {
          final d = ymd(h.time);
          if (d != lastDay) {
            lastDay = d;
            out.add(Padding(padding: const EdgeInsets.only(top: 10, bottom: 6), child: Text(d == ymd(DateTime.now()) ? 'اليوم' : dmy(h.time), style: tx(12.5, c: C.dim, w: FontWeight.w600))));
          }
          final shop = st.shopById(h.sale?.shopId ?? h.pay!.shopId);
          final isSale = h.sale != null;
          final amount = isSale ? h.sale!.total : h.pay!.amount;
          final pending = isSale ? h.sale!.pending : h.pay!.pending;
          out.add(Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Pressable(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReceiptScreen(sale: h.sale, pay: h.pay))),
              child: GlassBox(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: <Widget>[
                    Icon(isSale ? Icons.local_shipping_rounded : Icons.payments_rounded, color: isSale ? C.violetL : C.ok),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(shop?.name ?? '—', style: tx(14.5, w: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text('${hhmm(h.time)}  •  ${isSale ? h.sale!.receiptNo : h.pay!.receiptNo}', style: tx(11.5, c: C.dim)),
                        ],
                      ),
                    ),
                    if (pending) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.cloud_upload_outlined, size: 16, color: C.warn)),
                    Text('${money(amount)} ${st.currency}', style: tx(14.5, w: FontWeight.w700)),
                    if (isSale ? st.canDeleteSale(h.sale!) : st.canDeletePay(h.pay!))
                      Pressable(
                        onTap: () => _askDelete(context, st, h),
                        child: Container(
                          width: 38,
                          height: 38,
                          margin: const EdgeInsets.only(right: 4),
                          alignment: Alignment.center,
                          child: const Icon(Icons.delete_outline_rounded, size: 21, color: C.dim),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: <Widget>[
            Text('سجل الوصولات', style: tx(21, w: FontWeight.w700)),
            if (out.isEmpty) Padding(padding: const EdgeInsets.only(top: 20), child: GlassBox(child: Text('لا عمليات بعد.', style: tx(13.5, c: C.dim)))),
            ...out,
          ],
        );
      },
    );
  }
}

/// يسأل التأكيد ثم يحذف وصلًا أو سند قبض من السجل
Future<void> _askDelete(BuildContext context, AppState st, _H h) async {
  final isSale = h.sale != null;
  final no = isSale ? h.sale!.receiptNo : h.pay!.receiptNo;
  final amount = isSale ? h.sale!.total : h.pay!.amount;
  final pending = isSale ? h.sale!.pending : h.pay!.pending;
  final what = isSale ? 'وصل التسليم' : 'سند القبض';
  final body = isSale ? 'ترجع الكميات إلى سيارتك ويُعاد حساب دين المحل.' : 'يُعاد حساب دين المحل.';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.surface2,
      title: Text('حذف $what $no؟', style: tx(16, w: FontWeight.w700)),
      content: Text('${money(amount)} ${st.currency}\n$body${pending ? '' : '\nيلزم اتصال بالإنترنت، ويصل الحذف للمالك.'}', style: tx(13.5, c: C.dim)),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('إلغاء', style: tx(14, c: C.dim))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('احذف', style: tx(14, c: C.bad, w: FontWeight.w700))),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await st.deleteOp(sale: h.sale, pay: h.pay);
    Hx.tap();
    if (context.mounted) toast(context, 'تم الحذف');
  } catch (e) {
    Hx.warn();
    if (context.mounted) toast(context, errText(e), bad: true);
  }
}

class _H {
  final DateTime time;
  final SaleRec? sale;
  final PayRec? pay;
  _H(this.time, {this.sale, this.pay});
}
