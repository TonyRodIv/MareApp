import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/cycle.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/native_bridge.dart';
import '../../data/store.dart';
import '../widgets/kit.dart';
import '../widgets/motion.dart';
import '../widgets/nav_keypad.dart';
import 'add_expense.dart';
import 'shell.dart';

/// Abre o modal de detalhes e edição prévia de um gasto detectado por notificação.
/// Retorna `true` quando o gasto foi salvo ou descartado.
Future<bool> openBankSuggestionSheet(
  BuildContext context,
  BankSuggestion item,
) async {
  final changed = await showIosSheet<bool>(
    context,
    builder: (_) => _BankSuggestionDetailSheet(item: item),
  );
  return changed == true;
}

/// Card da Carteira (Home) alinhado ao sistema visual dos widgets do Contaí.
class BankSuggestionsHomeCard extends StatelessWidget {
  final List<BankSuggestion> suggestions;
  final VoidCallback onChanged;

  const BankSuggestionsHomeCard({
    super.key,
    required this.suggestions,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.store;
    final hidden = s.data.hideValues;
    final (okBg, okFg) = softActionTone(c.positive, isDark: c.isDark);
    final preview = suggestions.take(3).toList();

    return AppCard(
      onTap: () async {
        await push(context, const BankSuggestionsScreen());
        onChanged();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Gastos detectados',
                  style: T.label.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Tag(
                '${suggestions.length}',
                bg: c.primarySoft,
                fg: c.primary,
              ),
              const SizedBox(width: 6),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: c.textTertiary,
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          for (var i = 0; i < preview.length; i++) ...[
            if (i > 0)
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(vertical: 8),
                color: c.border.withValues(alpha: 0.35),
              ),
            () {
              final item = preview[i];
              final catId = BankNotifications.suggestCategoryId(s, item.name);
              final cat = categoryById(catId);
              final logoQuery = item.needsName ? item.bankName : item.name;
              final valueLabel = item.installments > 1
                  ? '${item.installments}x ${fmtMoney(item.perInstallmentCents, hidden: hidden)}'
                  : fmtMoney(item.cents, hidden: hidden);

              return Pressable(
                semanticLabel: 'Revisar ${item.name}',
                onTap: () async {
                  final changed = await openBankSuggestionSheet(context, item);
                  if (changed) onChanged();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      BrandLogo(
                        name: logoQuery,
                        icon: cat.icon,
                        color: cat.color,
                        size: 38,
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    item.name,
                                    style: T.bodyStrong.copyWith(color: c.text),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (item.needsName) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    '· Dar nome',
                                    style: T.smallStrong.copyWith(
                                      color: c.primary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '${item.sourceSubtitle} · $valueLabel',
                              style: T.small.copyWith(color: c.textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      RoundIconButton(
                        LucideIcons.check,
                        size: 34,
                        bg: okBg,
                        fg: okFg,
                        label: 'Salvar ${item.name}',
                        onTap: () async {
                          if (item.needsName) {
                            final changed = await openBankSuggestionSheet(
                              context,
                              item,
                            );
                            if (changed) onChanged();
                            return;
                          }
                          final err = BankNotifications.saveSuggestion(s, item);
                          if (err == null) {
                            await BankNotifications.dismissPending(item.id);
                          }
                          onChanged();
                          if (!context.mounted) return;
                          toast(
                            context,
                            err ?? 'Salvo: ${item.name}',
                            icon: err == null
                                ? LucideIcons.check
                                : LucideIcons.triangleAlert,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            }(),
          ],
          if (suggestions.length > 3) ...[
            const SizedBox(height: Space.sm),
            Text(
              'Ver mais ${suggestions.length - 3} ${suggestions.length - 3 == 1 ? 'gasto detectado' : 'gastos detectados'}',
              style: T.smallStrong.copyWith(color: c.primary),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tela dedicada para revisar, editar, parcelar ou aprovar em lote os gastos detectados.
class BankSuggestionsScreen extends StatefulWidget {
  const BankSuggestionsScreen({super.key});

  @override
  State<BankSuggestionsScreen> createState() => _BankSuggestionsScreenState();
}

class _BankSuggestionsScreenState extends State<BankSuggestionsScreen> {
  List<BankSuggestion> _items = const [];
  bool _loading = true;
  bool _saving = false;
  String? _bankFilter;
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    _reload();
    _sub = BankNotifications.events.listen((e) {
      if (e == 'suggestions_changed') _reload();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final list = await BankNotifications.getPending();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _saveAll() async {
    if (_items.isEmpty || _saving) return;
    _saving = true;
    try {
      final s = context.storeRead;
      var saved = 0;
      for (final item in _items) {
        final err = BankNotifications.saveSuggestion(s, item);
        if (err == null) {
          saved++;
          await BankNotifications.dismissPending(item.id);
        }
      }
      await _reload();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      toast(
        context,
        saved == 1 ? '1 gasto salvo' : '$saved gastos salvos',
      );
    } finally {
      _saving = false;
    }
  }

  Future<void> _confirmClearAll() async {
    if (_items.isEmpty) return;
    final ok = await confirm(
      context,
      title: 'Limpar pendentes?',
      message:
          'Remove todas as ${_items.length} sugestões detectadas sem registrar nos seus gastos.',
      action: 'Limpar tudo',
    );
    if (!ok || !mounted) return;
    await BankNotifications.clearPending();
    await _reload();
    if (!mounted) return;
    toast(context, 'Sugestões limpas');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.store;
    final hidden = s.data.hideValues;
    final maxW = isWide(context) ? 760.0 : 640.0;
    final pad = sidePadding(context, maxWidth: maxW);
    final banks = <String>[
      for (final item in _items)
        if (item.bankName.trim().isNotEmpty) item.bankName.trim(),
    ].toSet().toList()..sort();
    final activeBank = banks.contains(_bankFilter) ? _bankFilter : null;
    final visible = activeBank == null
        ? _items
        : _items.where((e) => e.bankName.trim() == activeBank).toList();
    final totalCents = visible.fold<int>(0, (sum, e) => sum + e.cents);
    final (okBg, okFg) = softActionTone(c.positive, isDark: c.isDark);
    final (clearBg, clearFg) = softActionTone(c.negative, isDark: c.isDark);
    final chipBg = c.isDark ? c.cardAlt : c.surfaceLow;
    final timeFmt = DateFormat('dd/MM · HH:mm', 'pt_BR');

    return CupertinoPageScaffold(
      backgroundColor: c.bg,
      child: Stack(
        children: [
          const GlowBackground(height: 440, useHeader: false),
          CollapsingTitleScope(
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                PinnedCupertinoBar(
                  height: 60,
                  maxWidth: maxW,
                  builder: (ctx, progress) => Row(
                    children: [
                      const BackChevron(),
                      Expanded(
                        child: BarTitle('Gastos detectados', progress: progress),
                      ),
                      if (_items.isNotEmpty)
                        RoundIconButton(
                          LucideIcons.trash2,
                          size: 40,
                          glass: true,
                          fg: c.negative,
                          label: 'Limpar todas as sugestões',
                          onTap: _confirmClearAll,
                        )
                      else
                        const SizedBox(width: 44),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, Space.sm, pad, Space.xl),
                  sliver: SliverList.list(
                    children: [
                      LargeTitle('Gastos detectados', style: T.pageTitle),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: Space.xl),
                          child: Center(child: CupertinoActivityIndicator()),
                        )
                      else if (_items.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: Space.xl),
                          child: EmptyState(
                            icon: LucideIcons.bellRing,
                            title: 'Nenhum gasto pendente',
                            message:
                                'Compras no cartão, carteiras digitais (Google / Samsung Wallet) e Pix enviados aparecem aqui automaticamente.',
                          ),
                        )
                      else ...[
                        const SizedBox(height: Space.md),
                        // Primeira seção diretamente na tela (sem card)
                        Text(
                          '${visible.length} ${visible.length == 1 ? 'pendente' : 'pendentes'}',
                          style: T.label.copyWith(color: c.textSecondary),
                        ),
                        const SizedBox(height: 2),
                        MoneyText(
                          totalCents,
                          hidden: hidden,
                          style: T.hero.copyWith(fontSize: 40),
                        ),
                        if (totalCents > 0) ...[
                          const SizedBox(height: Space.md),
                          // Barra visual proporcional dos itens pendentes por categoria
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              height: 8,
                              child: Row(
                                children: [
                                  for (var i = 0; i < visible.length; i++)
                                    if (visible[i].cents > 0)
                                      Expanded(
                                        flex: visible[i].cents,
                                        child: Container(
                                          margin: EdgeInsets.only(
                                            left: i == 0 ? 0 : 2,
                                          ),
                                          color: c.tone(
                                            categoryById(
                                              BankNotifications.suggestCategoryId(
                                                s,
                                                visible[i].name,
                                              ),
                                            ).color,
                                          ),
                                        ),
                                      ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: Space.base),
                        PillButton(
                          'Salvar todos',
                          icon: LucideIcons.checkCheck,
                          height: 48,
                          background: okBg,
                          foreground: okFg,
                          onTap: _saveAll,
                        ),
                        if (banks.length > 1) ...[
                          const SizedBox(height: Space.md),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ChipButton(
                                  'Todos (${_items.length})',
                                  bg: chipBg,
                                  selected: activeBank == null,
                                  onTap: () => setState(() => _bankFilter = null),
                                ),
                                for (final bank in banks) ...[
                                  const SizedBox(width: Space.sm),
                                  ChipButton(
                                    bank,
                                    bg: chipBg,
                                    selected: activeBank == bank,
                                    onTap: () => setState(() => _bankFilter = bank),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: Space.sm),
                        SectionHeader(
                          activeBank == null ? 'Pendentes' : activeBank,
                        ),
                        ListGroup(
                          children: [
                            for (var i = 0; i < visible.length; i++)
                              () {
                                final item = visible[i];
                                final catId = BankNotifications
                                    .suggestCategoryId(s, item.name);
                                final cat = categoryById(catId);
                                final logoQuery = item.needsName
                                    ? item.bankName
                                    : item.name;
                                final sub = item.cardLast4.isNotEmpty
                                    ? '${item.bankName} ••${item.cardLast4}'
                                    : item.sourceSubtitle;
                                return Reveal(
                                  index: i,
                                  dy: 4,
                                  child: ListRow(
                                    leading: BrandLogo(
                                      name: logoQuery,
                                      icon: cat.icon,
                                      color: cat.color,
                                      size: 42,
                                    ),
                                    title: item.needsName
                                        ? '${item.name} · Dar nome'
                                        : item.name,
                                    subtitle: sub,
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            MoneyText(
                                              item.installments > 1
                                                  ? item.perInstallmentCents
                                                  : item.cents,
                                              hidden: hidden,
                                              style: T.bodyStrong,
                                            ),
                                            if (item.installments > 1)
                                              Text(
                                                '${item.installments}x',
                                                style: T.tiny.copyWith(
                                                  color: c.textSecondary,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(width: Space.sm),
                                        RoundIconButton(
                                          LucideIcons.check,
                                          size: 36,
                                          bg: okBg,
                                          fg: okFg,
                                          label: 'Salvar ${item.name}',
                                          onTap: () async {
                                            if (item.needsName) {
                                              final changed =
                                                  await openBankSuggestionSheet(
                                                    context,
                                                    item,
                                                  );
                                              if (changed) _reload();
                                              return;
                                            }
                                            final err = BankNotifications
                                                .saveSuggestion(s, item);
                                            if (err == null) {
                                              await BankNotifications
                                                  .dismissPending(item.id);
                                            }
                                            await _reload();
                                            if (!context.mounted) return;
                                            toast(
                                              context,
                                              err ?? 'Salvo: ${item.name}',
                                              icon: err == null
                                                  ? LucideIcons.check
                                                  : LucideIcons.triangleAlert,
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                    onTap: () async {
                                      final changed =
                                          await openBankSuggestionSheet(
                                            context,
                                            item,
                                          );
                                      if (changed) _reload();
                                    },
                                  ),
                                );
                              }(),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BankSuggestionDetailSheet extends StatefulWidget {
  final BankSuggestion item;
  const _BankSuggestionDetailSheet({required this.item});

  @override
  State<_BankSuggestionDetailSheet> createState() =>
      _BankSuggestionDetailSheetState();
}

class _BankSuggestionDetailSheetState
    extends State<_BankSuggestionDetailSheet> {
  late final AmountController _amount = AmountController(widget.item.cents);
  late final TextEditingController _name = TextEditingController(
    text: widget.item.needsName ? '' : widget.item.name,
  );
  late final FocusNode _nameFocus = FocusNode();
  bool _typingAmount = false;
  late bool _parcelado = widget.item.installments > 1;
  late int _installments = widget.item.installments > 1
      ? widget.item.installments
      : 2;
  late DateTime _date = widget.item.timestamp;
  String? _catId;
  bool _catTouched = false;
  String? _cardId;
  bool _cardInitialized = false;

  static const _quickInstallments = [2, 3, 4, 5, 6, 8, 10, 12];

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
    _name.addListener(_onNameChanged);
    if (widget.item.needsName) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _nameFocus.requestFocus();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_cardInitialized) {
      final s = context.storeRead;
      _cardId = BankNotifications.matchCard(s, widget.item)?.id;
      _catId ??= BankNotifications.suggestCategoryId(
        s,
        widget.item.needsName ? '' : widget.item.name,
      );
      _cardInitialized = true;
    }
  }

  void _onNameChanged() {
    if (!_catTouched && mounted) {
      final s = context.storeRead;
      _catId = BankNotifications.suggestCategoryId(s, _name.text);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  String get _effectiveName {
    final t = _name.text.trim();
    return t.isEmpty ? 'Compra' : t;
  }

  int get _effectiveInstallments => _parcelado ? _installments.clamp(2, 48) : 1;

  Future<void> _ignore() async {
    await BankNotifications.dismissPending(widget.item.id);
    if (!mounted) return;
    HapticFeedback.lightImpact();
    Navigator.pop(context, true);
    toast(context, 'Sugestão ignorada');
  }

  Future<void> _save() async {
    final s = context.storeRead;
    final err = BankNotifications.saveSuggestion(
      s,
      widget.item,
      customName: _effectiveName,
      customTotalCents: _amount.value,
      customInstallments: _effectiveInstallments,
      customCategoryId: _catId,
      customCardId: _cardId,
      cardOverridden: true,
      customDate: _date,
    );
    if (err != null) {
      toast(context, err, icon: LucideIcons.triangleAlert);
      return;
    }
    await BankNotifications.dismissPending(widget.item.id);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    Navigator.pop(context, true);
    toast(
      context,
      _effectiveInstallments > 1
          ? 'Salvo: $_effectiveName (${_effectiveInstallments}x)'
          : 'Salvo: $_effectiveName',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.store;
    final fieldBg = c.isDark ? c.cardAlt : c.surfaceLow;
    final chipBg = c.isDark
        ? c.surfaceHigh
        : Palette.neutral100.withValues(alpha: 0.7);
    final cat = categoryById(_catId ?? 'outros');
    final df = DateFormat("d 'de' MMMM 'de' y", 'pt_BR');
    final timeFmt = DateFormat("dd/MM/yyyy 'às' HH:mm", 'pt_BR');
    final effInst = _effectiveInstallments;
    final perCents = effInst > 1
        ? (_amount.value / effInst).round()
        : _amount.value;
    final endPreview = effInst > 1
        ? endDateForInstallments(_date, effInst, s.data.cycleStartDay)
        : null;
    final recentSuggestions = s.recentNames(limit: 4);
    final logoName = _name.text.trim().isEmpty
        ? widget.item.bankName
        : _name.text.trim();

    return SheetBody(
      bottom: Row(
        children: [
          PillButton(
            'Ignorar',
            kind: BtnKind.danger,
            icon: LucideIcons.trash2,
            expand: false,
            onTap: _ignore,
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: PillButton(
              'Salvar gasto',
              icon: LucideIcons.check,
              onTap: _amount.value > 0 ? _save : null,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BrandLogo(
                name: logoName,
                icon: cat.icon,
                color: cat.color,
                size: 44,
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Gasto detectado',
                      style: T.title.copyWith(color: c.text),
                    ),
                    Text(
                      '${widget.item.sourceSubtitle} · ${timeFmt.format(widget.item.timestamp)}',
                      style: T.small.copyWith(color: c.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              RoundIconButton(
                LucideIcons.x,
                size: 36,
                bg: fieldBg,
                label: 'Fechar',
                onTap: () => Navigator.pop(context, false),
              ),
            ],
          ),
          if (widget.item.rawText.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(left: Space.md),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: c.primary.withValues(alpha: 0.45),
                    width: 2.5,
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      LucideIcons.bell,
                      size: 14,
                      color: c.textTertiary,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(
                      widget.item.rawText,
                      style: T.small.copyWith(color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Space.base),

          // Valor total (com resumo automático da parcela logo abaixo quando parcelado)
          Pressable(
            onTap: () => setState(() => _typingAmount = !_typingAmount),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.base),
              decoration: ShapeDecoration(
                color: fieldBg,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    effInst > 1 ? 'Valor total da compra' : 'Valor do gasto',
                    style: T.small.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: AmountDisplay(
                          cents: _amount.value,
                          size: 36,
                          center: false,
                        ),
                      ),
                      Icon(
                        _typingAmount
                            ? LucideIcons.chevronUp
                            : LucideIcons.pencil,
                        size: 18,
                        color: c.textSecondary,
                      ),
                    ],
                  ),
                  if (effInst > 1 && endPreview != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${effInst}x de ${fmtMoney(perCents)} · encerra em ${DateFormat('MM/yyyy').format(endPreview)}',
                      style: T.smallStrong.copyWith(color: c.primary),
                    ),
                  ],
                  if (_typingAmount) ...[
                    const SizedBox(height: Space.md),
                    QuickAddChips(
                      controller: _amount,
                      center: false,
                      chipBg: chipBg,
                    ),
                  ],
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: easeOutExpo,
            child: _typingAmount
                ? Padding(
                    padding: const EdgeInsets.only(top: Space.md),
                    child: Keypad(
                      controller: _amount,
                      keyColor: fieldBg,
                      keyHeight: 52,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: Space.base),

          // Nome do gasto (com aviso amigável quando o banco não enviou o nome)
          FieldLabel(
            widget.item.needsName ? 'Nome do gasto (não veio no alerta)' : 'Nome',
          ),
          AppField(
            controller: _name,
            focusNode: _nameFocus,
            placeholder: 'Ex.: Padaria, Uber, Mercado (vazio = Compra)',
            bg: fieldBg,
            maxLength: 40,
          ),
          if (widget.item.needsName && _name.text.trim().isEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Se preferir não digitar agora, o lançamento será salvo apenas como "Compra".',
              style: T.small.copyWith(color: c.textSecondary),
            ),
            if (recentSuggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in recentSuggestions)
                    ChipButton(
                      r.key,
                      bg: fieldBg,
                      selected: false,
                      onTap: () {
                        _name.text = r.key;
                        _name.selection = TextSelection.collapsed(
                          offset: r.key.length,
                        );
                        setState(() {
                          _catId = r.value;
                          _catTouched = true;
                        });
                      },
                    ),
                ],
              ),
            ],
          ],

          const SizedBox(height: Space.base),
          const FieldLabel('Forma de pagamento'),
          Segmented<bool>(
            value: _parcelado,
            trackColor: fieldBg,
            options: const {
              false: 'À vista (1x)',
              true: 'Parcelado',
            },
            onChanged: (v) => setState(() => _parcelado = v),
          ),
          if (_parcelado) ...[
            const SizedBox(height: Space.md),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Parcelas: ${_installments}x de ${fmtMoney(perCents)}',
                    style: T.labelStrong.copyWith(color: c.text),
                  ),
                ),
                RoundIconButton(
                  LucideIcons.minus,
                  size: 34,
                  bg: fieldBg,
                  label: 'Menos parcelas',
                  onTap: _installments > 2
                      ? () => setState(() => _installments--)
                      : null,
                ),
                const SizedBox(width: 6),
                RoundIconButton(
                  LucideIcons.plus,
                  size: 34,
                  bg: fieldBg,
                  label: 'Mais parcelas',
                  onTap: _installments < 48
                      ? () => setState(() => _installments++)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in _quickInstallments)
                  ChipButton(
                    '${n}x',
                    bg: fieldBg,
                    selected: _installments == n,
                    onTap: () => setState(() => _installments = n),
                  ),
              ],
            ),
          ],

          const SizedBox(height: Space.base),
          const FieldLabel('Categoria'),
          SelectField(
            bg: fieldBg,
            leading: DuotoneIcon(cat.icon, size: 18, color: c.tone(cat.color)),
            value: cat.label,
            placeholder: 'Escolher categoria',
            onTap: () async {
              final picked = await pickCategory(context, cat.id);
              if (picked != null && mounted) {
                setState(() {
                  _catId = picked;
                  _catTouched = true;
                });
              }
            },
          ),

          if (s.data.cards.isNotEmpty) ...[
            const SizedBox(height: Space.base),
            const FieldLabel('Conta ou cartão'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChipButton(
                  'Nenhum',
                  bg: fieldBg,
                  selected: _cardId == null,
                  onTap: () => setState(() => _cardId = null),
                ),
                for (final k in s.data.cards)
                  ChipButton(
                    k.last4.isNotEmpty ? '${k.name} •${k.last4}' : k.name,
                    dot: Color(k.color),
                    bg: fieldBg,
                    selected: _cardId == k.id,
                    onTap: () => setState(() => _cardId = k.id),
                  ),
              ],
            ),
          ],

          const SizedBox(height: Space.base),
          const FieldLabel('Data da compra'),
          SelectField(
            bg: fieldBg,
            leading: Icon(
              LucideIcons.calendar,
              size: 18,
              color: c.textSecondary,
            ),
            value: sameDay(_date, DateTime.now()) ? 'Hoje' : df.format(_date),
            placeholder: 'Hoje',
            onTap: () => pickDate(
              context,
              _date,
              (d) => setState(() => _date = d),
            ),
          ),
        ],
      ),
    );
  }
}
