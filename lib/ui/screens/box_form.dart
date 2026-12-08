import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/color_engine.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../widgets/kit.dart';
import '../widgets/motion.dart';
import '../widgets/nav_keypad.dart';

/// Criar / editar caixinha em fluxo passo a passo (igual ao de gastos):
/// valor por ciclo → nome com sugestões → ícone e cor → meta (opcional).
class BoxForm extends StatefulWidget {
  final Caixinha? box;
  const BoxForm({super.key, this.box});
  @override
  State<BoxForm> createState() => _BoxFormState();
}

class _BoxFormState extends State<BoxForm> {
  late final _name = TextEditingController(text: widget.box?.name ?? '');
  final _nameFocus = FocusNode();
  late PlanMode _mode = widget.box?.currentPlan.mode ?? PlanMode.fixed;
  late final _fixed = AmountController(
    _mode == PlanMode.fixed ? widget.box?.currentPlan.amount ?? 0 : 0,
  );
  late double _percent =
      widget.box != null && widget.box!.currentPlan.mode == PlanMode.percent
      ? (widget.box!.currentPlan.amount / 100).clamp(1.0, 100.0)
      : 10.0;
  late final _goal = AmountController(widget.box?.goalCents ?? 0);
  late String _icon = widget.box?.icon ?? 'piggy';
  late int _color = widget.box?.color ?? boxColors.first.toARGB32();

  int _step = 0;
  bool _forward = true;

  static const _steps = 4;
  static const _titles = [
    'Quanto entra por ciclo?',
    'Qual o nome da caixinha?',
    'Escolha o visual',
    'Tem uma meta?',
  ];
  static const _suggestions = [
    'Reserva',
    'Viagem',
    'Notebook',
    'Carro',
    'Presentes',
    'Casa',
  ];

  @override
  void initState() {
    super.initState();
    for (final l in [_name, _fixed, _goal]) {
      l.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _fixed.dispose();
    _goal.dispose();
    super.dispose();
  }

  int get _amount =>
      _mode == PlanMode.fixed ? _fixed.value : (_percent * 100).round();

  bool get _canContinue => switch (_step) {
    0 => _amount > 0,
    1 => _name.text.trim().isNotEmpty,
    _ => true,
  };

  void _go(int d) {
    final next = _step + d;
    if (next < 0) {
      Navigator.pop(context);
      return;
    }
    if (next >= _steps) return _save();
    HapticFeedback.lightImpact();
    if (next != 1) FocusScope.of(context).unfocus();
    setState(() {
      _forward = d > 0;
      _step = next;
    });
    if (next == 1) {
      Future.delayed(
        const Duration(milliseconds: 160),
        () => mounted ? _nameFocus.requestFocus() : null,
      );
    }
  }

  void _save() {
    final s = context.storeRead;
    final goal = _goal.value > 0 ? _goal.value : null;
    final String? err;
    if (widget.box == null) {
      err = s.addBox(
        name: _name.text,
        icon: _icon,
        color: _color,
        mode: _mode,
        amount: _amount,
        goal: goal,
      );
    } else {
      err = s.updateBox(
        widget.box!.id,
        name: _name.text,
        icon: _icon,
        color: _color,
        mode: _mode,
        amount: _amount,
        goal: goal,
      );
    }
    if (err != null) {
      toast(context, err, icon: LucideIcons.triangleAlert);
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
    toast(
      context,
      widget.box == null ? 'Caixinha criada' : 'Caixinha atualizada',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.store;
    final f = s.f;
    final salary = f.salary;
    final perCycle = _mode == PlanMode.fixed
        ? _fixed.value
        : (salary * _percent / 100).round();
    final pad = sidePadding(context, maxWidth: 640);
    final progress = (_step + 1) / _steps;

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(-1);
      },
      child: CupertinoPageScaffold(
        backgroundColor: c.bg,
        child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, Space.base, pad, 0),
              child: Container(
                height: 4,
                width: double.infinity,
                decoration: ShapeDecoration(
                  color: c.border,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                alignment: Alignment.centerLeft,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: progress),
                  duration: const Duration(milliseconds: 200),
                  curve: easeOutExpo,
                  builder: (_, v, _) => FractionallySizedBox(
                    widthFactor: v,
                    child: Container(
                      decoration: ShapeDecoration(
                        color: c.primary,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad - Space.sm, Space.sm, pad, 0),
              child: Row(
                children: [
                  BackChevron(onTap: () => _go(-1)),
                  const Spacer(),
                  if (_step == 3)
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                      onPressed: () {
                        _goal.clear();
                        _save();
                      },
                      child: Text(
                        'Sem meta',
                        style: T.label.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else if (_step > 0)
                    BlurSwitcher(
                      alignment: Alignment.centerRight,
                      child: Text(
                        _mode == PlanMode.fixed
                            ? '${fmtMoney(perCycle)}/ciclo'
                            : '${_percent.round()}%/ciclo',
                        key: ValueKey('$_mode-$perCycle'),
                        style: T.label.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: BlurSwitcher(
                alignment: Alignment.center,
                child: Text(
                  _titles[_step],
                  key: ValueKey(_step),
                  textAlign: TextAlign.center,
                  style: T.title.copyWith(color: c.text),
                ),
              ),
            ),
            Expanded(
              child: ClipRect(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 480),
                  reverseDuration: const Duration(milliseconds: 200),
                  switchInCurve: easeOutExpo,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) {
                    final incoming = child.key == ValueKey(_step);
                    final dir = (_forward ? 1 : -1) * (incoming ? 1 : -1);
                    return AnimatedBuilder(
                      animation: anim,
                      child: child,
                      builder: (_, ch) {
                        final t = anim.value;
                        return Opacity(
                          opacity: clampOpacity(t * 1.4),
                          child: Transform.translate(
                            offset: Offset(64.0 * dir * (1 - t), 0),
                            child: Transform.scale(
                              scale: 0.96 + 0.04 * t,
                              child: ch,
                            ),
                          ),
                        );
                      },
                    );
                  },
                  child: KeyedSubtree(
                    key: ValueKey(_step),
                    child: _body(context, pad, salary, perCycle),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad, Space.sm, pad, Space.base),
              child: PillButton(
                _step == _steps - 1
                    ? (widget.box == null ? 'Criar caixinha' : 'Salvar')
                    : 'Continuar',
                trailingIcon: _step == _steps - 1
                    ? null
                    : LucideIcons.arrowRight,
                onTap: _canContinue ? () => _go(1) : null,
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _body(BuildContext context, double pad, int salary, int perCycle) {
    final c = context.c;
    final f = context.store.f;
    final free =
        f.freeBalance(f.current) +
        (widget.box == null ? 0 : f.contributionFor(widget.box!, f.current));
    final over = salary > 0 && perCycle > free;

    switch (_step) {
      case 0:
        return LayoutBuilder(
          builder: (ctx, constraints) => SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      children: [
                        const SizedBox(height: Space.base),
                        Segmented<PlanMode>(
                          value: _mode,
                          options: const {
                            PlanMode.fixed: 'Valor fixo',
                            PlanMode.percent: '% do salário',
                          },
                          onChanged: (m) => setState(() => _mode = m),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.md),
                      child: Column(
                        children: [
                          if (_mode == PlanMode.fixed) ...[
                            AmountDisplay(cents: _fixed.value, size: 56),
                            const SizedBox(height: Space.base),
                            QuickAddChips(controller: _fixed),
                          ] else ...[
                            Text(
                              '${_percent.toStringAsFixed(_percent % 1 == 0 ? 0 : 1)}%',
                              style: T.displayLg.copyWith(color: c.primary),
                            ),
                            const SizedBox(height: Space.xs),
                            Text(
                              salary > 0
                                  ? '= ${fmtMoney(perCycle)} do salário atual'
                                  : 'Informe o salário no perfil para calcular',
                              style: T.label.copyWith(color: c.textSecondary),
                            ),
                            const SizedBox(height: Space.lg),
                            CupertinoSlider(
                              value: _percent,
                              min: 1,
                              max: 100,
                              divisions: 99,
                              activeColor: c.primary,
                              thumbColor:
                                  c.isDark ? c.onPrimary : Palette.neutral0,
                              onChanged: (v) {
                                if (v.round() != _percent.round()) {
                                  HapticFeedback.selectionClick();
                                }
                                setState(() => _percent = v.roundToDouble());
                              },
                            ),
                          ],
                          if (over) ...[
                            const SizedBox(height: Space.md),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  LucideIcons.triangleAlert,
                                  size: 16,
                                  color: c.accentWarm,
                                ),
                                const SizedBox(width: Space.sm),
                                Flexible(
                                  child: Text(
                                    'Passa do saldo livre deste ciclo (${fmtMoney(free)}).',
                                    style: T.small.copyWith(color: c.accentWarm),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_mode == PlanMode.fixed)
                      Keypad(controller: _fixed)
                    else
                      const SizedBox(height: Space.sm),
                  ],
                ),
              ),
            ),
          ),
        );

      case 1:
        return LayoutBuilder(
          builder: (ctx, constraints) => SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconBadge(
                      boxIcons[_icon] ?? LucideIcons.piggyBank,
                      Color(_color),
                      size: 64,
                    ),
                    const SizedBox(height: Space.lg),
                    CupertinoTextField(
                      controller: _name,
                      focusNode: _nameFocus,
                      textAlign: TextAlign.center,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => _canContinue ? _go(1) : null,
                      maxLength: 30,
                      placeholder: 'Viagem, reserva…',
                      keyboardAppearance: c.brightness,
                      cursorColor: c.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.base,
                        vertical: Space.base,
                      ),
                      style: T.pageTitle.copyWith(color: c.text),
                      placeholderStyle: T.pageTitle.copyWith(
                        color: c.textTertiary,
                      ),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(Space.radiusField),
                      ),
                    ),
                    const SizedBox(height: Space.base),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        for (final s in _suggestions)
                          ChipButton(
                            s,
                            onTap: () {
                              _name.text = s;
                              _name.selection = TextSelection.collapsed(
                                offset: _name.text.length,
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

      case 2:
        final color = Color(_color);
        final light = c.softOn(color);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(pad, Space.lg, pad, Space.base),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: easeOutExpo,
                padding: const EdgeInsets.all(Space.base),
                decoration: ShapeDecoration(
                  color: color,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(Space.radiusCard),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Palette.neutral0.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: DuotoneIcon(
                          boxIcons[_icon] ?? LucideIcons.piggyBank,
                          color: light,
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name.text.trim().isEmpty
                                ? 'Nome da caixinha'
                                : _name.text.trim(),
                            style: T.bodyStrong.copyWith(
                              color: Palette.neutral0,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '+${fmtMoney(perCycle)} por ciclo',
                            style: T.small.copyWith(color: light),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.lg),
              const FieldLabel('Ícone'),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final e in boxIcons.entries)
                    Pressable(
                      semanticLabel: e.key,
                      onTap: () => setState(() => _icon = e.key),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: _icon == e.key ? color : c.card,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _icon == e.key ? color : c.border,
                          ),
                        ),
                        child: Center(
                          child: DuotoneIcon(
                            e.value,
                            size: 22,
                            color: _icon == e.key ? light : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Space.lg),
              const FieldLabel('Cor'),
              Wrap(
                spacing: Space.md,
                runSpacing: Space.md,
                children: [
                  for (final col in boxColors)
                    Pressable(
                      semanticLabel: 'Cor',
                      onTap: () => setState(() => _color = col.toARGB32()),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: col,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == col.toARGB32() ? c.text : c.border,
                            width: _color == col.toARGB32() ? 3 : 1,
                          ),
                        ),
                        child: _color == col.toARGB32()
                            ? Icon(
                                LucideIcons.check,
                                size: 18,
                                color: onColor(col),
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        );

      default:
        final cycles = perCycle > 0 && _goal.value > 0
            ? (_goal.value / perCycle).ceil()
            : null;
        return LayoutBuilder(
          builder: (ctx, constraints) => SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: Space.xs),
                      child: Text(
                        cycles != null
                            ? 'Você alcança essa meta em ~$cycles ${cycles == 1 ? 'ciclo' : 'ciclos'}.'
                            : 'Opcional. Deixe zerado se não quiser definir meta.',
                        textAlign: TextAlign.center,
                        style: T.label.copyWith(color: c.textSecondary),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.md),
                      child: Column(
                        children: [
                          AmountDisplay(cents: _goal.value, size: 56),
                          const SizedBox(height: Space.base),
                          QuickAddChips(controller: _goal),
                        ],
                      ),
                    ),
                    Keypad(controller: _goal),
                  ],
                ),
              ),
            ),
          ),
        );
    }
  }
}

/// Edição direta de uma caixinha num único bottom sheet (sem repetir o fluxo de 4 passos).
Future<void> openEditBox(BuildContext context, Caixinha box) =>
    showIosSheet<void>(context, builder: (_) => BoxEditSheet(box: box));

class BoxEditSheet extends StatefulWidget {
  final Caixinha box;
  const BoxEditSheet({super.key, required this.box});

  @override
  State<BoxEditSheet> createState() => _BoxEditSheetState();
}

class _BoxEditSheetState extends State<BoxEditSheet> {
  late final _name = TextEditingController(text: widget.box.name);
  late PlanMode _mode = widget.box.currentPlan.mode;
  late final _fixed = AmountController(
    _mode == PlanMode.fixed ? widget.box.currentPlan.amount : 0,
  );
  late double _percent = widget.box.currentPlan.mode == PlanMode.percent
      ? (widget.box.currentPlan.amount / 100).clamp(1.0, 100.0)
      : 10.0;
  late final _goal = AmountController(widget.box.goalCents ?? 0);
  late String _icon = widget.box.icon;
  late int _color = widget.box.color;
  int _activeKeypad = 0; // 0 = fechado, 1 = aporte, 2 = meta

  @override
  void initState() {
    super.initState();
    for (final l in [_name, _fixed, _goal]) {
      l.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _fixed.dispose();
    _goal.dispose();
    super.dispose();
  }

  int get _amount =>
      _mode == PlanMode.fixed ? _fixed.value : (_percent * 100).round();

  bool get _valid => _name.text.trim().isNotEmpty && _amount > 0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final f = context.store.f;
    final salary = f.salary;
    final perCycle = _mode == PlanMode.fixed
        ? _fixed.value
        : (salary * _percent / 100).round();
    final wellBg = c.isDark ? c.bg : c.surfaceLow;
    final chipBg = c.isDark ? c.cardAlt : c.surfaceLow;
    final color = Color(_color);
    final light = c.softOn(color);

    return SheetBody(
      bottom: PillButton(
        'Salvar alterações',
        onTap: _valid ? _save : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Editar caixinha',
                  style: T.title.copyWith(color: c.text),
                ),
              ),
              RoundIconButton(
                LucideIcons.x,
                size: 36,
                bg: chipBg,
                label: 'Fechar',
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: Space.base),

          // Prévia compacta ao vivo
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(Space.md),
            decoration: ShapeDecoration(
              color: color,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Palette.neutral0.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: DuotoneIcon(
                      boxIcons[_icon] ?? LucideIcons.piggyBank,
                      color: light,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _name.text.trim().isEmpty
                            ? 'Nome da caixinha'
                            : _name.text.trim(),
                        style: T.bodyStrong.copyWith(color: Palette.neutral0),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        _goal.value > 0
                            ? '+${fmtMoney(perCycle)}/ciclo · Meta ${fmtMoney(_goal.value)}'
                            : '+${fmtMoney(perCycle)} por ciclo',
                        style: T.small.copyWith(color: light),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.base),

          const FieldLabel('Nome'),
          AppField(
            controller: _name,
            placeholder: 'Viagem, reserva…',
            bg: wellBg,
            maxLength: 30,
          ),
          const SizedBox(height: Space.base),

          const FieldLabel('Aporte por ciclo'),
          Segmented<PlanMode>(
            value: _mode,
            trackColor: wellBg,
            options: const {
              PlanMode.fixed: 'Valor fixo',
              PlanMode.percent: '% do salário',
            },
            onChanged: (m) => setState(() {
              _mode = m;
              if (m == PlanMode.percent && _activeKeypad == 1) {
                _activeKeypad = 0;
              }
            }),
          ),
          const SizedBox(height: Space.sm),
          if (_mode == PlanMode.fixed) ...[
            Pressable(
              onTap: () => setState(
                () => _activeKeypad = _activeKeypad == 1 ? 0 : 1,
              ),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Space.md),
                decoration: ShapeDecoration(
                  color: wellBg,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AmountDisplay(
                            cents: _fixed.value,
                            size: 32,
                            center: false,
                          ),
                        ),
                        Icon(
                          _activeKeypad == 1
                              ? LucideIcons.chevronUp
                              : LucideIcons.pencil,
                          size: 18,
                          color: c.textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    QuickAddChips(
                      controller: _fixed,
                      center: false,
                      chipBg: chipBg,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: easeOutExpo,
              child: _activeKeypad == 1
                  ? Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Keypad(
                        controller: _fixed,
                        keyColor: chipBg,
                        keyHeight: 52,
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.md),
              decoration: ShapeDecoration(
                color: wellBg,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        '${_percent.round()}%',
                        style: T.title.copyWith(color: c.primary),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          salary > 0
                              ? '= ${fmtMoney(perCycle)} por ciclo'
                              : 'Informe o salário para calcular',
                          style: T.small.copyWith(color: c.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  CupertinoSlider(
                    value: _percent,
                    min: 1,
                    max: 100,
                    divisions: 99,
                    activeColor: c.primary,
                    thumbColor: c.isDark ? c.onPrimary : Palette.neutral0,
                    onChanged: (v) {
                      if (v.round() != _percent.round()) {
                        HapticFeedback.selectionClick();
                      }
                      setState(() => _percent = v.roundToDouble());
                    },
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Space.base),

          Row(
            children: [
              const Expanded(child: FieldLabel('Meta (opcional)')),
              if (_goal.value > 0)
                CupertinoButton(
                  padding: const EdgeInsets.only(bottom: 8),
                  minimumSize: Size.zero,
                  onPressed: () {
                    _goal.clear();
                    setState(() {});
                  },
                  child: Text(
                    'Remover meta',
                    style: T.smallStrong.copyWith(color: c.primary),
                  ),
                ),
            ],
          ),
          Pressable(
            onTap: () => setState(
              () => _activeKeypad = _activeKeypad == 2 ? 0 : 2,
            ),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.md),
              decoration: ShapeDecoration(
                color: wellBg,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _goal.value > 0
                        ? AmountDisplay(
                            cents: _goal.value,
                            size: 28,
                            center: false,
                          )
                        : Text(
                            'Sem meta definida',
                            style: T.body.copyWith(color: c.textTertiary),
                          ),
                  ),
                  Icon(
                    _activeKeypad == 2
                        ? LucideIcons.chevronUp
                        : LucideIcons.pencil,
                    size: 18,
                    color: c.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: easeOutExpo,
            child: _activeKeypad == 2
                ? Padding(
                    padding: const EdgeInsets.only(top: Space.sm),
                    child: Keypad(
                      controller: _goal,
                      keyColor: chipBg,
                      keyHeight: 52,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: Space.base),

          const FieldLabel('Ícone'),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final e in boxIcons.entries)
                Pressable(
                  semanticLabel: e.key,
                  onTap: () => setState(() => _icon = e.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _icon == e.key ? color : wellBg,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: DuotoneIcon(
                        e.value,
                        size: 20,
                        color: _icon == e.key ? light : c.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.base),

          const FieldLabel('Cor'),
          Wrap(
            spacing: Space.md,
            runSpacing: Space.md,
            children: [
              for (final col in boxColors)
                Pressable(
                  semanticLabel: 'Cor',
                  onTap: () => setState(() => _color = col.toARGB32()),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: col,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _color == col.toARGB32()
                            ? c.text
                            : const Color(0x00000000),
                        width: 2.5,
                      ),
                    ),
                    child: _color == col.toARGB32()
                        ? Icon(
                            LucideIcons.check,
                            size: 16,
                            color: onColor(col),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _save() {
    final err = context.storeRead.updateBox(
      widget.box.id,
      name: _name.text,
      icon: _icon,
      color: _color,
      mode: _mode,
      amount: _amount,
      goal: _goal.value > 0 ? _goal.value : null,
    );
    if (err != null) {
      toast(context, err, icon: LucideIcons.triangleAlert);
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
    toast(context, 'Caixinha atualizada');
  }
}
