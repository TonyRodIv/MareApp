import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/finance.dart';
import '../../data/models.dart';
import '../../data/native_bridge.dart';
import '../../data/store.dart';
import '../widgets/charts.dart';
import '../widgets/dashboard.dart';
import '../widgets/kit.dart';
import '../widgets/motion.dart';
import 'add_expense.dart';
import 'bank_suggestions.dart';
import 'box_form.dart';
import 'cards.dart';
import 'extrato.dart';
import 'insights.dart';
import 'profile.dart';
import 'shell.dart';
import 'split.dart';

enum HeroView { free, expenses, boxes }

/// Carteira (Figma 376:8447 / 391:1987).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  HeroView _view = HeroView.free;
  bool _editingGrid = false;
  List<BankSuggestion> _suggestions = const [];
  StreamSubscription<String>? _bankSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSuggestions();
    _bankSub = BankNotifications.events.listen((event) {
      if (event == 'suggestions_changed') _loadSuggestions();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadSuggestions();
  }

  Future<void> _loadSuggestions() async {
    final list = await BankNotifications.getPending();
    if (mounted) setState(() => _suggestions = list);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bankSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.store;
    final f = s.f;
    final cy = f.current;
    final hidden = s.data.hideValues;
    final name = s.data.userName.trim().split(' ').first;
    final noSalary = f.salary == 0;
    final hasCards = s.data.cards.isNotEmpty;
    final hasSubs = f.subscriptions(cy).isNotEmpty;

    return Stack(
      children: [
        const GlowBackground(height: 560),
        CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            PinnedCupertinoBar(
              height: 68,
              maxWidth: 1200,
              builder: (ctx, _) => Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'Olá,' : 'Olá $name,',
                          style: T.headline.copyWith(color: c.text),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _greeting(),
                          style: T.small.copyWith(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  RoundIconButton(
                    hidden ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 44,
                    label: hidden ? 'Mostrar valores' : 'Ocultar valores',
                    glass: true,
                    onTap: s.toggleHideValues,
                  ),
                  const SizedBox(width: Space.sm),
                  Pressable(
                    semanticLabel: 'Seu perfil',
                    onTap: () => ShellScope.of(context)?.goTo(3),
                    child: Avatar(
                      path: s.data.avatarPath,
                      name: s.data.userName,
                      size: 44,
                    ),
                  ),
                ],
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                sidePadding(context, maxWidth: 1200),
                36,
                sidePadding(context, maxWidth: 1200),
                Space.base,
              ),
              sliver: SliverToBoxAdapter(child: _hero(context, f, hidden)),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                sidePadding(context, maxWidth: 1200),
                0,
                sidePadding(context, maxWidth: 1200),
                navClearance(context),
              ),
              sliver: SliverList.list(
                children: [
                  // ── Ações rápidas (cada botão usa uma cor do tema adaptada ao modo claro/escuro)
                  Builder(
                    builder: (_) {
                      final (expBg, expFg) = softActionTone(
                        c.palette.companion[500],
                        isDark: c.isDark,
                      );
                      final (boxBg, boxFg) = softActionTone(
                        c.palette.primary[500],
                        isDark: c.isDark,
                      );
                      return Row(
                        children: [
                          Expanded(
                            child: PillButton(
                              'Gastos',
                              icon: LucideIcons.receipt,
                              background: expBg,
                              foreground: expFg,
                              onTap: () => openAddExpense(context),
                            ),
                          ),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: PillButton(
                              'Caixinhas',
                              icon: LucideIcons.piggyBank,
                              background: boxBg,
                              foreground: boxFg,
                              onTap: () => pushFluid(context, const BoxForm()),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: Space.md),

                  if (_suggestions.isNotEmpty) ...[
                    BankSuggestionsHomeCard(
                      suggestions: _suggestions,
                      onChanged: _loadSuggestions,
                    ),
                    const SizedBox(height: Space.md),
                  ],

                  if (noSalary) ...[
                    AppCard(
                      onTap: () => editSalary(context),
                      color: c.primary,
                      child: Row(
                        children: [
                          Icon(LucideIcons.banknote, color: c.onPrimary),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Text(
                              'Informe seu salário para acompanhar o saldo livre do ciclo.',
                              style: T.label.copyWith(color: c.onPrimary),
                            ),
                          ),
                          Icon(
                            LucideIcons.arrowUpRight,
                            color: c.onPrimary,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.md),
                  ],

                  // ── Cards adaptáveis (personalizáveis no botão "Editar grade")
                  Builder(
                    builder: (_) {
                      final tiles = _orderedVisibleTiles(
                        context,
                        f,
                        hidden,
                        hasSubs,
                        hasCards,
                      );
                      if (tiles.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: Space.md),
                          child: EmptyState(
                            icon: LucideIcons.layoutGrid,
                            title: 'Nenhum widget visível',
                            message:
                                'Todos os cards foram ocultados da grade. Adicione os que você quer acompanhar.',
                            action: 'Adicionar widget',
                            onAction: () => _addWidgetSheet(context),
                          ),
                        );
                      }
                      return DashboardGrid(
                        gap: Space.md,
                        spans: s.data.cardSpans,
                        editing: _editingGrid,
                        onSpanChanged: s.setCardSpan,
                        onReorder: (fromId, toId) {
                          final order = _allIds(
                            s.data.widgetOrder,
                            hasCards: hasCards,
                          );
                          final fromIdx = order.indexOf(fromId);
                          final toIdx = order.indexOf(toId);
                          if (fromIdx < 0 || toIdx < 0) return;
                          final item = order.removeAt(fromIdx);
                          order.insert(toIdx, item);
                          s.setDashboardLayout(
                            order: order,
                            hidden: _effectiveHidden(s).toList(),
                          );
                        },
                        onRemove: (id) {
                          final hiddenSet = _effectiveHidden(s)..add(id);
                          s.setDashboardLayout(
                            order: _allIds(
                              s.data.widgetOrder,
                              hasCards: hasCards,
                            ),
                            hidden: hiddenSet.toList(),
                          );
                        },
                        tiles: tiles,
                      );
                    },
                  ),
                  const SizedBox(height: Space.sm),
                  if (_editingGrid) ...[
                    Center(
                      child: Wrap(
                        spacing: Space.sm,
                        runSpacing: Space.sm,
                        alignment: WrapAlignment.center,
                        children: [
                          PillButton(
                            'Adicionar widget',
                            icon: LucideIcons.plus,
                            kind: BtnKind.secondary,
                            expand: false,
                            height: 44,
                            onTap: () => _addWidgetSheet(context),
                          ),
                          PillButton(
                            'Concluir',
                            icon: LucideIcons.check,
                            expand: false,
                            height: 44,
                            onTap: () => setState(() => _editingGrid = false),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    Center(
                      child: CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.sm,
                          vertical: 4,
                        ),
                        onPressed: () {
                          s.resetDashboardLayout();
                          toast(context, 'Grade restaurada');
                        },
                        child: Text(
                          'Restaurar padrão',
                          style: T.small.copyWith(color: c.textSecondary),
                        ),
                      ),
                    ),
                  ] else
                    Center(
                      child: PillButton(
                        'Editar grade',
                        icon: LucideIcons.slidersHorizontal,
                        kind: BtnKind.ghost,
                        expand: false,
                        height: 44,
                        onTap: () => setState(() => _editingGrid = true),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  static const _widgetMeta = <String, (String, IconData, int)>{
    'gastos': ('Seus Gastos', LucideIcons.receipt, 1),
    'caixinhas': ('Caixinhas', LucideIcons.piggyBank, 1),
    'assinaturas': ('Assinaturas', LucideIcons.tv, 1),
    'dividir': ('Dividir gastos', LucideIcons.users, 1),
    'acerto_casa': ('Acerto da casa', LucideIcons.arrowLeftRight, 2),
    'categorias': ('Por categoria', LucideIcons.chartPie, 2),
    'historico': ('Histórico visual', LucideIcons.chartColumn, 2),
    'contas': ('Contas', LucideIcons.landmark, 2),
  };

  static const _defaultOrderNoCards = <String>[
    'gastos',
    'assinaturas',
    'caixinhas',
    'dividir',
    'acerto_casa',
    'categorias',
    'historico',
    'contas',
  ];

  static const _defaultOrderWithCards = <String>[
    'gastos',
    'assinaturas',
    'caixinhas',
    'dividir',
    'acerto_casa',
    'categorias',
    'contas',
    'historico',
  ];

  static const _defaultHidden = <String>{};

  List<String> _defaultOrderFor(bool hasCards) =>
      hasCards ? _defaultOrderWithCards : _defaultOrderNoCards;

  Set<String> _effectiveHidden(Store s) {
    if (s.data.widgetOrder.isEmpty && s.data.hiddenWidgets.isEmpty) {
      return {..._defaultHidden};
    }
    return s.data.hiddenWidgets.toSet();
  }

  int _defaultSpanFor(String id) => _widgetMeta[id]?.$3 ?? 1;

  List<String> _allIds(List<String> savedOrder, {required bool hasCards}) {
    final def = _defaultOrderFor(hasCards);
    final ordered = [
      for (final id in savedOrder)
        if (_widgetMeta.containsKey(id)) id,
      for (final id in def)
        if (!savedOrder.contains(id)) id,
    ];
    return ordered;
  }

  List<DashTile> _orderedVisibleTiles(
    BuildContext context,
    Finance f,
    bool hidden,
    bool hasSubs,
    bool hasCards,
  ) {
    final s = context.store;
    final cy = f.current;
    final hiddenSet = _effectiveHidden(s);
    final order = _allIds(s.data.widgetOrder, hasCards: hasCards);
    final tiles = <DashTile>[];
    final hasOpenBoxes = f.openBoxes.isNotEmpty;

    for (final id in order) {
      if (hiddenSet.contains(id)) continue;
      // Somente Caixinhas fica oculto automaticamente quando não há caixinhas ativas.
      if (id == 'caixinhas' && !hasOpenBoxes) continue;
      if ((id == 'dividir' || id == 'acerto_casa') &&
          !s.data.expSplitExpenses) {
        continue;
      }

      final defSpan = _defaultSpanFor(id);

      switch (id) {
        case 'contas':
          tiles.add(
            DashTile(
              id: id,
              defaultSpan: defSpan,
              builder: (ctx, w, span) => _AccountsDashCard(
                cards: s.data.cards,
                compact: span == 1 || w < 240,
              ),
            ),
          );
        case 'dividir':
          final openSplits = [
            for (final b in s.data.splitBills)
              if (!b.isFullySettled) b,
          ];
          var openTotal = 0;
          for (final b in openSplits) {
            openTotal += b.totalCents;
          }
          tiles.add(
            DashTile(
              id: id,
              defaultSpan: defSpan,
              builder: (ctx, w, span) => _statCard(
                ctx,
                'Dividir gastos',
                openTotal,
                openSplits.isEmpty
                    ? 'Tudo quitado'
                    : '${openSplits.length} ${openSplits.length == 1 ? 'conta em aberto' : 'contas em aberto'}',
                hidden,
                onTap: () => push(context, const SplitScreen()),
              ),
            ),
          );
        case 'acerto_casa':
          final openSplits = [
            for (final b in s.data.splitBills)
              if (!b.isFullySettled) b,
          ];
          var toReceive = 0;
          var toPay = 0;
          for (final b in openSplits) {
            for (var i = 0; i < b.participants.length; i++) {
              final p = b.participants[i];
              if (!p.isMe) continue;
              final net = b.netFor(i);
              if (net > 0) toReceive += net;
              if (net < 0 && !p.settled) toPay += -net;
            }
          }
          final netHouse = toReceive - toPay;
          tiles.add(
            DashTile(
              id: id,
              defaultSpan: defSpan,
              builder: (ctx, w, span) => AppCard(
                title: 'Acerto da casa',
                onTap: () => push(context, const SplitScreen()),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            netHouse == 0
                                ? 'Tudo acertado'
                                : (netHouse > 0 ? 'A receber' : 'Você deve'),
                            style: T.small.copyWith(color: ctx.c.textSecondary),
                          ),
                          const SizedBox(height: 2),
                          MoneyText(
                            netHouse.abs(),
                            hidden: hidden,
                            style: T.cardValue.copyWith(
                              color: netHouse == 0
                                  ? ctx.c.text
                                  : (netHouse > 0
                                        ? ctx.c.positive
                                        : ctx.c.negative),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (openSplits.isNotEmpty)
                      Tag(
                        '${openSplits.length} ${openSplits.length == 1 ? 'conta' : 'contas'}',
                        bg: ctx.c.primarySoft,
                        fg: ctx.c.primary,
                      ),
                  ],
                ),
              ),
            ),
          );
        case 'gastos':
          final spent = f.expensesTotal(cy);
          final sal = f.salaryFor(cy);
          final prevSpent = f.expensesTotal(cy.prev(s.data.cycleStartDay));
          final isHigh = prevSpent > 0
              ? spent > prevSpent
              : (sal > 0 && spent / sal > 0.80);
          final sparkPoints = _spendingSpark(f);
          tiles.add(
            DashTile(
              id: id,
              defaultSpan: defSpan,
              builder: (ctx, w, span) => _statCard(
                ctx,
                'Seus Gastos',
                spent,
                'Neste ciclo',
                hidden,
                background: SparklineBackground(
                  values: sparkPoints,
                  color: isHigh ? ctx.c.negative : ctx.c.positive,
                ),
                onTap: () => ShellScope.of(
                  context,
                )?.goTo(1, filter: const ExtratoFilter()),
              ),
            ),
          );
        case 'caixinhas':
          tiles.add(
            DashTile(
              id: id,
              defaultSpan: defSpan,
              builder: (ctx, w, span) =>
                  _boxesCard(ctx, s, f, hidden, w, span),
            ),
          );
        case 'categorias':
          tiles.add(
            DashTile(
              id: id,
              defaultSpan: defSpan,
              builder: (ctx, w, span) => _categoriesCard(ctx, f, hidden, w),
            ),
          );
        case 'assinaturas':
          tiles.add(
            DashTile(
              id: id,
              defaultSpan: defSpan,
              builder: (ctx, w, span) => _subscriptionsCard(ctx, f, hidden, w),
            ),
          );
        case 'historico':
          tiles.add(
            DashTile(
              id: id,
              defaultSpan: defSpan,
              builder: (ctx, w, span) => AppCard(
                expandChild: true,
                title: 'Histórico visual',
                onTap: () => push(context, const HistoryScreen()),
                child: Center(
                  child: HistoryLineChart(
                    f: f,
                    hidden: hidden,
                    height: w < 220 ? 96 : 148,
                    interactive: false,
                    showAxis: w >= 240,
                    cycles: w < 220 ? 3 : (w < 420 ? 6 : 12),
                  ),
                ),
              ),
            ),
          );
      }
    }
    return tiles;
  }

  Widget _boxesCard(
    BuildContext context,
    Store s,
    Finance f,
    bool hidden,
    double w,
    int span,
  ) {
    final c = context.c;
    final open = f.openBoxes;
    final total = f.boxesBalanceTotal();
    final expanded = span >= 2 && w >= 240;
    final boxSegments = [
      for (final b in open)
        if (f.boxBalance(b) > 0)
          CapsuleSegment(
            value: f.boxBalance(b).toDouble(),
            color: c.tone(b.colorValue),
          ),
    ];

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        CountingMoney(
          cents: total,
          builder: (x) => MoneyText(x, hidden: hidden, style: T.cardValue),
        ),
        const SizedBox(height: Space.xxs),
        Text(
          expanded
              ? '${open.length} ${open.length == 1 ? 'caixinha' : 'caixinhas'} · Guardado'
              : 'Guardado',
          style: T.small.copyWith(color: c.textSecondary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    return AppCard(
      expandChild: true,
      title: 'Caixinhas',
      onTap: () => s.data.boxes.isEmpty
          ? pushFluid(context, const BoxForm())
          : ShellScope.of(context)?.goTo(2),
      child: expanded && boxSegments.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: summary),
                    const SizedBox(width: Space.md),
                    SizedBox(
                      width: (w * 0.36).clamp(84.0, 128.0),
                      child: SegmentedCapsuleBar(
                        height: 16,
                        gap: 3,
                        segments: boxSegments,
                      ),
                    ),
                  ],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),
                const SizedBox(height: Space.sm),
                summary,
              ],
            ),
    );
  }

  Future<void> _addWidgetSheet(BuildContext context) {
    final s = context.storeRead;
    final hasCards = s.data.cards.isNotEmpty;
    final all = _allIds(s.data.widgetOrder, hasCards: hasCards);
    return showSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final c = ctx.c;
          final hidden = _effectiveHidden(s);
          final order = _allIds(s.data.widgetOrder, hasCards: hasCards);
          return SheetBody(
            bottom: PillButton('Fechar', onTap: () => Navigator.pop(ctx)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Widgets da Carteira',
                  style: T.title.copyWith(color: c.text),
                ),
                const SizedBox(height: Space.xs),
                Text(
                  'Toque para mostrar ou ocultar cards. Arraste os cards na tela inicial para reordenar.',
                  style: T.small.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: Space.base),
                ListGroup(
                  bg: c.isDark ? c.cardAlt : c.surfaceLow,
                  children: [
                    for (final id in all)
                      ListRow(
                        leading: Icon(
                          _widgetMeta[id]?.$2 ?? LucideIcons.layoutGrid,
                          size: 20,
                          color: hidden.contains(id)
                              ? c.textTertiary
                              : c.primary,
                        ),
                        title: _widgetMeta[id]?.$1 ?? id,
                        trailing: CupertinoSwitch(
                          value: !hidden.contains(id),
                          activeTrackColor: c.primary,
                          onChanged: (on) {
                            set(() {
                              if (on) {
                                hidden.remove(id);
                              } else {
                                hidden.add(id);
                              }
                            });
                            s.setDashboardLayout(
                              order: order,
                              hidden: hidden.toList(),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return 'Boa madrugada!';
    if (h < 12) return 'Bom dia!';
    if (h < 18) return 'Boa tarde!';
    return 'Boa noite!';
  }

  Widget _hero(BuildContext context, Finance f, bool hidden) {
    final c = context.c;
    final cy = f.current;
    final (label, value) = switch (_view) {
      HeroView.free => ('Saldo livre do ciclo', f.freeBalance(cy)),
      HeroView.expenses => ('Gastos planejados', f.expensesTotal(cy)),
      HeroView.boxes => ('Guardado nas caixinhas', f.boxesBalanceTotal()),
    };
    return Pressable(
      scale: 0.98,
      semanticLabel: '$label. Toque para alternar.',
      onTap: () => setState(
        () =>
            _view = HeroView.values[(_view.index + 1) % HeroView.values.length],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BlurSwitcher(
                child: Text(
                  label,
                  key: ValueKey(label),
                  style: T.body.copyWith(color: c.text),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                LucideIcons.chevronsUpDown,
                size: 14,
                color: c.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: Space.xs),
          CountingMoney(
            key: ValueKey(_view),
            cents: value,
            builder: (v) => MoneyText(
              v,
              hidden: hidden,
              style: T.hero,
              color: value < 0 ? c.negative : null,
            ),
          ),
        ],
      ),
    );
  }

  /// Pontos de gastos por faixa do ciclo (não cumulativo, para subir e descer
  /// naturalmente como um gráfico real de movimentação).
  List<double> _spendingSpark(Finance f) {
    final cy = f.current;
    final items = f.expensesIn(cy);
    final days = cy.days;
    const buckets = 8;
    final perBucket = (days.length / buckets).ceil().clamp(1, 31);
    final totals = List<double>.filled(buckets, 0.0);
    for (final e in items) {
      final diff = e.date.difference(cy.start).inDays;
      final idx = (diff < 0 ? 0 : diff ~/ perBucket).clamp(0, buckets - 1);
      totals[idx] += e.cents.toDouble();
    }
    if (totals.where((v) => v > 0).length >= 3) return totals;
    // Fallback para histórico dos últimos ciclos se o ciclo atual ainda tem poucos pontos.
    final hist = [
      for (final cItem in f.lastCycles(6)) f.expensesTotal(cItem).toDouble(),
    ];
    return hist.where((v) => v > 0).length >= 2 ? hist : totals;
  }

  Widget _statCard(
    BuildContext context,
    String title,
    Cents v,
    String caption,
    bool hidden, {
    Widget? background,
    VoidCallback? onTap,
  }) {
    final c = context.c;
    return AppCard(
      expandChild: true,
      title: title,
      background: background,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Spacer(),
          const SizedBox(height: Space.sm),
          CountingMoney(
            cents: v,
            builder: (x) => MoneyText(x, hidden: hidden, style: T.cardValue),
          ),
          const SizedBox(height: Space.xxs),
          Text(
            caption,
            style: T.small.copyWith(color: c.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _categoriesCard(
    BuildContext context,
    Finance f,
    bool hidden,
    double w,
  ) {
    final c = context.c;
    final data = f.byCategory(f.current);
    final total = data.fold<int>(0, (s, e) => s + e.value);
    final topCount = data.length > 3 ? 3 : data.length;
    final rows = <(String, Cents, Color)>[
      for (var i = 0; i < topCount; i++)
        (data[i].key.label, data[i].value, c.tone(data[i].key.color)),
      if (data.length > topCount)
        (
          'Outros',
          data.skip(topCount).fold<int>(0, (s, e) => s + e.value),
          c.textTertiary.withValues(alpha: 0.45),
        ),
    ];

    Widget ring() => MiniDonutRing(
      size: w < 240 ? 74 : 88,
      stroke: 10,
      values: [for (final r in rows) r.$2.toDouble()],
      colors: [for (final r in rows) r.$3],
      center: data.isEmpty
          ? null
          : DuotoneIcon(data.first.key.icon, size: 24, color: rows.first.$3),
    );

    Widget legend(int maxRows) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows.length && i < maxRows; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: rows[i].$3,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  rows[i].$1,
                  style: T.small.copyWith(color: c.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(rows[i].$2 / total * 100).round()}%',
                style: T.smallStrong.copyWith(color: c.textSecondary),
              ),
            ],
          ),
        ],
      ],
    );

    return AppCard(
      expandChild: true,
      title: 'Por categoria',
      onTap: () => push(context, const CategoriesScreen()),
      child: total <= 0
          ? Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                'Sem gastos neste ciclo',
                style: T.small.copyWith(color: c.textSecondary),
              ),
            )
          : data.length == 1
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Row(
                  children: [
                    IconBadge(
                      data.first.key.icon,
                      rows.first.$3,
                      size: w < 240 ? 36 : 42,
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.first.key.label,
                            style: T.bodyStrong.copyWith(color: c.text),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          MoneyText(
                            data.first.value,
                            hidden: hidden,
                            style: T.small.copyWith(color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),
                SpringBar(
                  fraction: 1.0,
                  color: rows.first.$3,
                  track: c.cardAlt,
                  height: 8,
                ),
              ],
            )
          : data.length == 2
          ? Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (var i = 0; i < 2; i++) ...[
                  if (i > 0) const SizedBox(height: Space.md),
                  Row(
                    children: [
                      DuotoneIcon(
                        data[i].key.icon,
                        size: 18,
                        color: rows[i].$3,
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          data[i].key.label,
                          style: T.smallStrong.copyWith(color: c.text),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: Space.xs),
                      Text(
                        '${(rows[i].$2 / total * 100).round()}%',
                        style: T.smallStrong.copyWith(color: rows[i].$3),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SpringBar(
                    fraction: (rows[i].$2 / total).clamp(0.0, 1.0),
                    color: rows[i].$3,
                    track: c.cardAlt,
                    height: 6,
                  ),
                ],
              ],
            )
          : w < 240
          ? Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Center(child: ring()),
                const SizedBox(height: Space.sm),
                legend(2),
              ],
            )
          : Center(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ring(),
                  const SizedBox(width: Space.lg),
                  Expanded(child: legend(4)),
                ],
              ),
            ),
    );
  }

  Widget _subscriptionsCard(
    BuildContext context,
    Finance f,
    bool hidden,
    double w,
  ) {
    final c = context.c;
    final subs = f.subscriptions(f.current);
    final total = subs.fold<int>(0, (s, e) => s + e.cents);
    final compact = w < 260;

    Widget logoStack() {
      final iconSz = compact ? 28.0 : 38.0;
      final step = compact ? 20.0 : 28.0;
      final maxLogos = compact ? 3 : 4;
      if (subs.isEmpty) {
        final placeholderCount = compact ? 3 : 4;
        final totalW = iconSz + (placeholderCount - 1) * step;
        final placeholderFill = c.isDark ? c.cardAlt : c.surfaceLow;
        return SizedBox(
          width: totalW,
          height: iconSz + 4,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < placeholderCount; i++)
                Positioned(
                  left: i * step,
                  top: 2,
                  child: Container(
                    width: iconSz,
                    height: iconSz,
                    decoration: BoxDecoration(
                      color: placeholderFill,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.card, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        );
      }
      final shown = subs.take(maxLogos).toList();
      final extra = subs.length - shown.length;
      final count = shown.length + (extra > 0 ? 1 : 0);
      final totalW = iconSz + (count - 1) * step;

      return SizedBox(
        width: totalW,
        height: iconSz + 4,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < shown.length; i++)
              Positioned(
                left: i * step,
                top: 2,
                child: BrandLogo(
                  name: shown[i].name,
                  size: iconSz,
                  icon: shown[i].category.icon,
                  color: subscriptionBrandColor(c, shown[i], i),
                ),
              ),
            if (extra > 0)
              Positioned(
                left: shown.length * step,
                top: 2,
                child: Container(
                  width: iconSz,
                  height: iconSz,
                  decoration: BoxDecoration(
                    color: c.cardAlt,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.card, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '+$extra',
                    style: (compact ? T.tiny : T.smallStrong).copyWith(
                      color: c.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        CountingMoney(
          cents: total,
          builder: (v) => MoneyText(v, hidden: hidden, style: T.cardValue),
        ),
        const SizedBox(height: Space.xxs),
        Text(
          subs.isEmpty
              ? 'Nenhuma assinatura'
              : '${subs.length} ${subs.length == 1 ? 'serviço' : 'serviços'} · por mês',
          style: T.small.copyWith(color: c.textSecondary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    return AppCard(
      expandChild: true,
      title: 'Assinaturas',
      onTap: () => push(context, const SubscriptionsScreen()),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),
                logoStack(),
                const SizedBox(height: Space.xs),
                summary,
              ],
            )
          : Center(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: summary),
                  const SizedBox(width: Space.md),
                  logoStack(),
                ],
              ),
            ),
    );
  }
}

/// Card de Contas e cartões na Carteira: suporta modo compacto (1x) e largo (2x),
/// com gap entre o botão "+" e a seta "↗" e fade suave nas bordas ao rolar os cartões.
class _AccountsDashCard extends StatefulWidget {
  final List<PayCard> cards;
  final bool compact;
  const _AccountsDashCard({required this.cards, required this.compact});

  @override
  State<_AccountsDashCard> createState() => _AccountsDashCardState();
}

class _AccountsDashCardState extends State<_AccountsDashCard> {
  final _scroll = ScrollController();
  double _leftFade = 0;
  double _rightFade = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncFade);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncFade());
  }

  @override
  void didUpdateWidget(_AccountsDashCard old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncFade());
  }

  void _syncFade() {
    if (!mounted || !_scroll.hasClients) return;
    final pos = _scroll.position;
    if (!pos.hasContentDimensions) return;
    final left = (pos.pixels / 16.0).clamp(0.0, 1.0);
    final right = ((pos.maxScrollExtent - pos.pixels) / 16.0).clamp(0.0, 1.0);
    if ((left - _leftFade).abs() > 0.02 || (right - _rightFade).abs() > 0.02) {
      setState(() {
        _leftFade = left;
        _rightFade = right;
      });
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_syncFade);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final cards = widget.cards;
    final compact = widget.compact;

    return AppCard(
      expandChild: true,
      onTap: () => manageCards(context),
      titleWidget: Row(
        children: [
          Expanded(
            child: Text(
              'Contas',
              style: T.body.copyWith(color: c.text),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Pressable(
            semanticLabel: 'Nova conta ou cartão',
            onTap: () => editCard(context),
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: c.cardAlt,
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.plus, size: 15, color: c.textSecondary),
            ),
          ),
          const SizedBox(width: Space.sm),
        ],
      ),
      child: cards.isEmpty
          ? Align(
              alignment: Alignment.bottomLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < (compact ? 2 : 3); i++) ...[
                        if (i > 0) SizedBox(width: compact ? Space.xs : Space.sm),
                        Container(
                          width: compact ? 58 : 78,
                          height: 38,
                          decoration: ShapeDecoration(
                            color: c.isDark ? c.cardAlt : c.surfaceLow,
                            shape: RoundedSuperellipseBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    'Toque para adicionar',
                    style: T.small.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
            )
          : Align(
              alignment: Alignment.bottomLeft,
              child: SizedBox(
                height: 48,
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: (_) {
                    _syncFade();
                    return false;
                  },
                  child: ShaderMask(
                    shaderCallback: (r) => LinearGradient(
                      colors: [
                        Color.fromRGBO(255, 255, 255, 1.0 - _leftFade),
                        const Color(0xFFFFFFFF),
                        const Color(0xFFFFFFFF),
                        Color.fromRGBO(255, 255, 255, 1.0 - _rightFade),
                      ],
                      stops: const [0.0, 0.08, 0.90, 1.0],
                    ).createShader(r),
                    blendMode: BlendMode.dstIn,
                    child: ListView.separated(
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: cards.length,
                      separatorBuilder: (_, _) =>
                          SizedBox(width: compact ? Space.xs : Space.sm),
                      itemBuilder: (_, i) => Pressable(
                        onTap: () => push(
                          context,
                          CardDetailScreen(cardId: cards[i].id),
                        ),
                        onLongPress: () => editCard(context, card: cards[i]),
                        child: CardChip(
                          card: cards[i],
                          width: compact ? 74 : 88,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
