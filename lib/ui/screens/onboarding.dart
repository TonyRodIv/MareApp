import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/color_engine.dart';
import '../../core/cycle.dart';
import '../../core/theme.dart';
import '../../data/drive_sync.dart';
import '../../data/store.dart';
import '../widgets/avatar_cropper.dart';
import '../widgets/kit.dart';
import '../widgets/motion.dart';
import '../widgets/nav_keypad.dart';
import 'add_expense.dart';
import 'backup.dart';

/// Onboarding expressivo e fluido:
/// Boas-vindas → Nome → Foto de perfil → Cor destaque → Salário → Virada do ciclo → Resumo.
class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int _step = 0;
  bool _forward = true;
  final _name = TextEditingController();
  final _salary = AmountController();
  String? _avatarPath;
  int _startDay = 5;
  late final _dayPicker = FixedExtentScrollController(
    initialItem: _startDay - 1,
  );
  final _nameFocus = FocusNode();

  static const _steps = 8;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _salary.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _salary.dispose();
    _dayPicker.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  bool get _canNext => switch (_step) {
    1 => _name.text.trim().isNotEmpty,
    _ => true,
  };

  bool get _canSkip => _step == 2 || _step == 4 || _step == 6;

  void _go(int delta) {
    final next = (_step + delta).clamp(0, _steps - 1);
    if (next == _step) return;
    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();
    setState(() {
      _forward = delta > 0;
      _step = next;
    });
    if (next == 1) {
      Future.delayed(
        const Duration(milliseconds: 220),
        () => (mounted && _step == 1) ? _nameFocus.requestFocus() : null,
      );
    }
  }

  void _finish() {
    HapticFeedback.mediumImpact();
    context.storeRead.finishOnboarding(
      name: _name.text,
      salary: _salary.value,
      startDay: _startDay,
      avatarPath: _avatarPath,
    );
  }

  void _finishAndAddExpense() {
    HapticFeedback.mediumImpact();
    final nav = Navigator.of(context);
    context.storeRead.finishOnboarding(
      name: _name.text,
      salary: _salary.value,
      startDay: _startDay,
      avatarPath: _avatarPath,
    );
    nav.push<void>(FluidModalRoute(builder: (_) => const AddExpenseFlow()));
  }

  Future<void> _pickPhoto(ImageSource src) async {
    try {
      final x = await ImagePicker().pickImage(
        source: src,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 90,
      );
      if (x == null || !mounted) return;
      final cropped = await cropAvatarPhoto(context, File(x.path));
      if (cropped == null || !mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _avatarPath = cropped);
    } catch (_) {
      if (mounted) {
        toast(
          context,
          'Não foi possível usar essa foto',
          icon: LucideIcons.triangleAlert,
        );
      }
    }
  }

  Future<void> _openPhotoOptions() async {
    final a = await actionSheet<String>(
      context,
      title: 'Foto de perfil',
      actions: [
        const SheetAction(
          'Escolher da galeria',
          'gallery',
          icon: LucideIcons.image,
        ),
        const SheetAction('Tirar foto', 'camera', icon: LucideIcons.camera),
        if (_avatarPath != null)
          const SheetAction(
            'Remover foto',
            'remove',
            destructive: true,
            icon: LucideIcons.trash2,
          ),
      ],
    );
    if (a == 'gallery') _pickPhoto(ImageSource.gallery);
    if (a == 'camera') _pickPhoto(ImageSource.camera);
    if (a == 'remove' && mounted) setState(() => _avatarPath = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bg = c.bg;
    final progress = _step == 0 ? 0.0 : (_step / (_steps - 2)).clamp(0.0, 1.0);
    final showGlow =
        _step == 0 ||
        _step == 2 ||
        _step == 3 ||
        _step == 6 ||
        _step == _steps - 1;

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(-1);
      },
      child: CupertinoPageScaffold(
        backgroundColor: bg,
      resizeToAvoidBottomInset: true,
      child: Stack(
        children: [
          AnimatedOpacity(
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            opacity: showGlow ? 1.0 : 0.0,
            child: const GlowBackground(height: 460),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Column(
                children: [
                  const SizedBox(height: Space.base),
                  if (_step > 0 && _step < _steps - 1) ...[
                    _LinearProgress(
                      progress: progress,
                      step: _step,
                      total: _steps - 2,
                    ),
                    const SizedBox(height: Space.sm),
                    SizedBox(
                      height: 44,
                      child: Row(
                        children: [
                          BackChevron(onTap: () => _go(-1)),
                          const Spacer(),
                          Text(
                            '$_step de ${_steps - 2}',
                            style: T.small.copyWith(color: c.textTertiary),
                          ),
                          if (_canSkip) ...[
                            const SizedBox(width: Space.sm),
                            CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.sm,
                              ),
                              onPressed: () => _go(1),
                              child: Text(
                                'Pular',
                                style: T.bodyStrong.copyWith(color: c.primary),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ] else
                    const SizedBox(height: Space.sm),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 360),
                      reverseDuration: const Duration(milliseconds: 160),
                      switchInCurve: easeOutExpo,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (currentChild, previousChildren) => Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          ...previousChildren,
                          if (currentChild != null) currentChild,
                        ],
                      ),
                      transitionBuilder: (child, anim) {
                        if (reduceMotion(context)) {
                          return FadeTransition(opacity: anim, child: child);
                        }
                        final incoming = child.key == ValueKey(_step);
                        final dir = (_forward ? 1 : -1) * (incoming ? 1 : -1);
                        return AnimatedBuilder(
                          animation: anim,
                          child: child,
                          builder: (_, ch) {
                            final t = anim.value;
                            return Opacity(
                              opacity: clampOpacity(
                                incoming ? t * 1.45 : t * 1.1,
                              ),
                              child: Transform.translate(
                                offset: Offset(36.0 * dir * (1 - t), 0),
                                child: Transform.scale(
                                  scale: incoming ? (0.98 + 0.02 * t) : 1.0,
                                  child: ch,
                                ),
                              ),
                            );
                          },
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey(_step),
                        child: _stepBody(context),
                      ),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    reverseDuration: const Duration(milliseconds: 120),
                    switchInCurve: easeOutExpo,
                    transitionBuilder: (child, anim) {
                      if (reduceMotion(context)) {
                        return FadeTransition(opacity: anim, child: child);
                      }
                      return FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.08),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey('bar-$_step-${_avatarPath != null}'),
                      child: _bottomBar(context),
                    ),
                  ),
                  const SizedBox(height: Space.base),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _bottomBar(BuildContext context) {
    if (_step == 0) {
      final c = context.c;
      return Column(
        children: [
          PillButton(
            'Começar',
            trailingIcon: LucideIcons.arrowRight,
            onTap: () => _go(1),
          ),
          const SizedBox(height: Space.sm),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.base,
              vertical: Space.md,
            ),
            minimumSize: Size.zero,
            onPressed: () => importBackupFlow(context),
            child: Text(
              'Já uso o Contaí: importar backup',
              style: T.label.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      );
    }
    if (_step == _steps - 1) {
      final c = context.c;
      return Column(
        children: [
          PillButton(
            'Adicionar primeiro gasto',
            icon: LucideIcons.plus,
            onTap: _finishAndAddExpense,
          ),
          const SizedBox(height: Space.sm),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.base,
              vertical: Space.md,
            ),
            minimumSize: Size.zero,
            onPressed: _finish,
            child: Text(
              'Entrar no app',
              style: T.label.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      );
    }
    if (_step == 2) {
      final hasPhoto = _avatarPath != null;
      return Column(
        children: [
          PillButton(
            hasPhoto ? 'Continuar' : 'Escolher foto',
            icon: hasPhoto ? null : LucideIcons.camera,
            trailingIcon: hasPhoto ? LucideIcons.arrowRight : null,
            onTap: hasPhoto ? () => _go(1) : _openPhotoOptions,
          ),
          if (!hasPhoto) ...[
            const SizedBox(height: Space.sm),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.base,
                vertical: Space.md,
              ),
              minimumSize: Size.zero,
              onPressed: () => _go(1),
              child: Text(
                'Agora não',
                style: T.label.copyWith(
                  color: context.c.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      );
    }
    if (_step == 6) {
      final c = context.c;
      final sync = context.sync;
      if (sync.isConnected) {
        return PillButton(
          'Continuar',
          trailingIcon: LucideIcons.arrowRight,
          onTap: () => _go(1),
        );
      }
      return Column(
        children: [
          PillButton(
            sync.isSyncing ? 'Conectando…' : 'Conectar Google Drive',
            icon: LucideIcons.cloud,
            onTap: sync.isSyncing ? null : _connectDrive,
          ),
          const SizedBox(height: Space.sm),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.base,
              vertical: Space.md,
            ),
            minimumSize: Size.zero,
            onPressed: () => _go(1),
            child: Text(
              'Agora não',
              style: T.label.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      );
    }
    return PillButton(
      'Continuar',
      trailingIcon: LucideIcons.arrowRight,
      onTap: _canNext ? () => _go(1) : null,
    );
  }

  Widget _stepBody(BuildContext context) {
    final c = context.c;
    switch (_step) {
      case 0:
        return LayoutBuilder(
          builder: (ctx, constraints) => SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(height: Space.sm),
                  const Reveal(
                    index: 0,
                    dy: 4,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        MareMark(size: 30),
                        SizedBox(width: Space.sm),
                        MareWordmark(size: 24),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.lg),
                  const _WelcomeShowcase(),
                  const SizedBox(height: Space.lg),
                  Reveal(
                    index: 2,
                    child: Column(
                      children: [
                        Text(
                          'Seu dinheiro no\nritmo do seu ciclo',
                          textAlign: TextAlign.center,
                          style: T.display.copyWith(color: c.text),
                        ),
                        const SizedBox(height: Space.sm),
                        Text(
                          'Saldo livre, gastos e metas em um só lugar.',
                          textAlign: TextAlign.center,
                          style: T.label.copyWith(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.base),
                ],
              ),
            ),
          ),
        );

      case 1:
        return _question(
          context,
          'Como podemos te chamar?',
          subtitle: 'Seu nome aparece na carteira e nos resumos do ciclo.',
          child: Column(
            children: [
              SpringBuilder(
                key: ValueKey(_name.text.trim().isEmpty),
                value: 1,
                from: 0.9,
                spring: Springs.snappy,
                builder: (_, t, _) => Transform.scale(
                  scale: t,
                  child: Avatar(name: _name.text, size: 68),
                ),
              ),
              const SizedBox(height: Space.lg),
              CupertinoTextField(
                controller: _name,
                focusNode: _nameFocus,
                textAlign: TextAlign.center,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _canNext ? _go(1) : null,
                maxLength: 30,
                placeholder: 'Seu nome',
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
              const SizedBox(height: Space.md),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _firstName().isNotEmpty ? 1.0 : 0.0,
                child: Text(
                  _firstName().isNotEmpty
                      ? 'Prazer, ${_firstName()}!'
                      : ' ',
                  style: T.labelStrong.copyWith(color: c.positive),
                ),
              ),
            ],
          ),
        );

      case 2:
        return _question(
          context,
          'Adicione uma foto, ${_firstName()}',
          subtitle: 'Aparece na carteira e no seu perfil',
          child: Column(
            children: [
              Pressable(
                semanticLabel: 'Escolher foto de perfil',
                onTap: _openPhotoOptions,
                child: SpringBuilder(
                  key: ValueKey(_avatarPath ?? 'empty'),
                  value: 1,
                  from: 0.84,
                  spring: Springs.bouncy,
                  builder: (_, t, _) => Transform.scale(
                    scale: t,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 148,
                          height: 148,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.primary.withValues(
                              alpha: c.isDark ? 0.14 : 0.10,
                            ),
                            border: Border.all(
                              color: c.primary.withValues(alpha: 0.35),
                              width: 2,
                            ),
                          ),
                        ),
                        Avatar(path: _avatarPath, name: _name.text, size: 124),
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: c.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: c.isDark ? c.bg : Palette.neutral0,
                                width: 3,
                              ),
                            ),
                            child: Icon(
                              _avatarPath == null
                                  ? LucideIcons.camera
                                  : LucideIcons.pencil,
                              size: 18,
                              color: c.onPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.lg),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  ChipButton(
                    'Galeria',
                    icon: LucideIcons.image,
                    onTap: () => _pickPhoto(ImageSource.gallery),
                  ),
                  ChipButton(
                    'Câmera',
                    icon: LucideIcons.camera,
                    onTap: () => _pickPhoto(ImageSource.camera),
                  ),
                  if (_avatarPath != null)
                    ChipButton(
                      'Remover',
                      icon: LucideIcons.trash2,
                      onTap: () => setState(() => _avatarPath = null),
                    ),
                ],
              ),
            ],
          ),
        );

      case 3:
        final s = context.store;
        final currentSeed =
            s.data.accentColor ?? accentThemes.first.primary.toARGB32();
        final gridScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
        return _question(
          context,
          'Qual tema combina com você?',
          subtitle: 'Define as cores de destaque e gráficos do app.',
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: accentThemes.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 86 * gridScale,
            ),
            itemBuilder: (_, i) {
              final themeSpec = accentThemes[i];
              final col = themeSpec.primary;
              final selected = currentSeed == col.toARGB32();
              final (selBg, selFg) = softActionTone(col, isDark: c.isDark);
              return Pressable(
                scale: 0.96,
                semanticLabel: 'Cor ${themeSpec.name}',
                onTap: () => s.setAccentColor(col.toARGB32()),
                child: AnimatedContainer(
                  duration: reduceMotion(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.sm,
                    vertical: Space.sm,
                  ),
                  decoration: ShapeDecoration(
                    color: selected ? selBg : c.card,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: col,
                        ),
                        child: selected
                            ? Center(
                                child: Icon(
                                  LucideIcons.check,
                                  size: 16,
                                  color: onColor(col),
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        themeSpec.name,
                        style: (selected ? T.smallStrong : T.small).copyWith(
                          color: selected ? selFg : c.text,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );

      case 4:
        return LayoutBuilder(
          builder: (ctx, constraints) => SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    children: [
                      const SizedBox(height: Space.md),
                      Reveal(
                        index: 0,
                        child: Text(
                          'Quanto entra por mês?',
                          textAlign: TextAlign.center,
                          style: T.pageTitle.copyWith(color: c.text),
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      Reveal(
                        index: 1,
                        child: Text(
                          'Salário líquido, já com descontos.',
                          textAlign: TextAlign.center,
                          style: T.label.copyWith(color: c.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.md),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            RoundIconButton(
                              LucideIcons.minus,
                              size: 44,
                              bg: c.cardAlt,
                              fg: c.text,
                              label: 'Diminuir 100 reais',
                              onTap: _salary.value >= 10000
                                  ? () => _salary.value -= 10000
                                  : null,
                            ),
                            const SizedBox(width: Space.base),
                            Flexible(
                              child: AmountDisplay(
                                cents: _salary.value,
                                size: 44,
                                color: c.primary,
                              ),
                            ),
                            const SizedBox(width: Space.base),
                            RoundIconButton(
                              LucideIcons.plus,
                              size: 44,
                              bg: c.cardAlt,
                              fg: c.text,
                              label: 'Aumentar 100 reais',
                              onTap: () => _salary.add(10000),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.base),
                        QuickAddChips(
                          controller: _salary,
                          amounts: const [100, 250, 500, 1000],
                        ),
                        if (_salary.value > 0) ...[
                          const SizedBox(height: Space.md),
                          Tag(
                            '~${((_salary.value / 30) / 100).toStringAsFixed(0)} reais/dia no ciclo',
                            bg: c.positiveSoft,
                            fg: c.positive,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Keypad(controller: _salary),
                      const SizedBox(height: Space.md),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );

      case 5:
        const quickDays = [1, 5, 10, 15, 20, 25];
        return _question(
          context,
          'Em que dia seu ciclo vira?',
          subtitle: 'Use o dia em que o salário cai.',
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  for (final d in quickDays)
                    ChipButton(
                      'Dia $d',
                      selected: _startDay == d,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _startDay = d);
                        if (_dayPicker.hasClients) {
                          _dayPicker.animateToItem(
                            d - 1,
                            duration: reduceMotion(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 240),
                            curve: easeOutExpo,
                          );
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: Space.base),
              SizedBox(
                height: 200,
                child: CupertinoPicker(
                  scrollController: _dayPicker,
                  itemExtent: 56,
                  selectionOverlay: IgnorePointer(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: Space.xl),
                      decoration: ShapeDecoration(
                        color: c.primary.withValues(
                          alpha: c.isDark ? 0.16 : 0.12,
                        ),
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(
                            Space.radiusField,
                          ),
                          side: BorderSide(
                            color: c.primary.withValues(alpha: 0.65),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  onSelectedItemChanged: (i) {
                    HapticFeedback.selectionClick();
                    setState(() => _startDay = i + 1);
                  },
                  children: [
                    for (var d = 1; d <= 31; d++)
                      Center(
                        child: Text(
                          'Dia $d',
                          style: (d == _startDay ? T.title : T.headline)
                              .copyWith(
                                color: d == _startDay
                                    ? c.primary
                                    : c.textSecondary,
                                fontWeight: d == _startDay
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Space.base),
              BlurSwitcher(
                alignment: Alignment.center,
                child: Text(
                  _cycleExample(),
                  key: ValueKey(_startDay),
                  textAlign: TextAlign.center,
                  style: T.label.copyWith(color: c.textSecondary),
                ),
              ),
            ],
          ),
        );

      case 6:
        return _driveSyncStep(context);

      default:
        return _summary(context);
    }
  }

  Future<void> _connectDrive() async {
    final sync = context.syncRead;
    final res = await sync.connect();
    if (!mounted) return;
    if (res.ok) {
      if (_avatarPath == null &&
          sync.accountPhotoUrl != null &&
          sync.accountPhotoUrl!.isNotEmpty) {
        setState(() => _avatarPath = sync.accountPhotoUrl);
      }
      toast(context, res.message, icon: LucideIcons.check);
      // Se já havia backup no Drive e foi restaurado, o onboarding já terminou.
      if (!context.storeRead.data.onboardingDone) {
        _go(1);
      }
    } else {
      toast(context, res.message, icon: LucideIcons.triangleAlert);
    }
  }

  Widget _driveSyncStep(BuildContext context) {
    final c = context.c;
    final sync = context.sync;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Spacer(),
        SpringBuilder(
          value: 1,
          from: 0.72,
          spring: Springs.bouncy,
          builder: (_, t, _) => Transform.scale(
            scale: t,
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: c.primarySoft,
                shape: BoxShape.circle,
                border: Border.all(
                  color: c.primary.withValues(alpha: 0.35),
                  width: 2,
                ),
              ),
              child: Icon(
                sync.isConnected ? LucideIcons.check : LucideIcons.cloud,
                color: c.primary,
                size: 36,
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        Reveal(
          index: 1,
          child: Text(
            sync.isConnected
                ? 'Google Drive conectado'
                : 'Sincronize com o Google Drive',
            textAlign: TextAlign.center,
            style: T.pageTitle.copyWith(color: c.text),
          ),
        ),
        const SizedBox(height: Space.sm),
        Reveal(
          index: 2,
          child: Text(
            sync.isConnected
                ? '${sync.accountEmail ?? 'Conta conectada'} · seus backups serão salvos automaticamente.'
                : 'Guarde uma cópia privada na sua conta Google para nunca perder seus lançamentos ao trocar de celular.',
            textAlign: TextAlign.center,
            style: T.label.copyWith(color: c.textSecondary),
          ),
        ),
        const SizedBox(height: Space.lg),
        Reveal(
          index: 3,
          child: Container(
            padding: const EdgeInsets.all(Space.base),
            decoration: ShapeDecoration(
              color: c.card,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(Space.radiusCard),
                side: BorderSide(color: c.border.withValues(alpha: 0.5)),
              ),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.shieldCheck, size: 20, color: c.primary),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(
                    'Apenas o Contaí acessa seu arquivo de backup numa pasta oculta do seu Drive.',
                    style: T.small.copyWith(color: c.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
      ],
    );
  }

  String _firstName() => _name.text.trim().split(' ').first;

  String _cycleExample() {
    final cy = Cycle.of(DateTime.now(), _startDay);
    final last = cy.end.subtract(const Duration(days: 1));
    return 'Ciclo atual: ${cy.start.day}/${cy.start.month} a ${last.day}/${last.month}';
  }

  Widget _summary(BuildContext context) {
    final c = context.c;
    final sync = context.sync;
    final cy = Cycle.of(DateTime.now(), _startDay);
    final last = cy.end.subtract(const Duration(days: 1));
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Spacer(),
        SpringBuilder(
          value: 1,
          from: 0.65,
          spring: Springs.bouncy,
          builder: (_, t, _) => Transform.scale(
            scale: t,
            child: _avatarPath != null
                ? Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Avatar(path: _avatarPath, name: _name.text, size: 84),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: c.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.check,
                          color: c.onPrimary,
                          size: 15,
                        ),
                      ),
                    ],
                  )
                : Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: c.positiveSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.check,
                      color: c.positive,
                      size: 34,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: Space.base),
        Reveal(
          index: 1,
          child: Text(
            'Tudo pronto, ${_firstName()}',
            textAlign: TextAlign.center,
            style: T.title.copyWith(color: c.text),
          ),
        ),
        const SizedBox(height: Space.base),
        Reveal(
          index: 2,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Space.base),
            decoration: ShapeDecoration(
              color: c.card,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(Space.radiusCard),
                side: BorderSide(color: c.border.withValues(alpha: 0.5)),
              ),
            ),
            child: Column(
              children: [
                if (_salary.value > 0) ...[
                  Text(
                    'Saldo livre de ${cy.label()}',
                    style: T.small.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 4),
                  SpringBuilder(
                    value: _salary.value.toDouble(),
                    from: 0,
                    spring: Springs.settle,
                    builder: (_, v, _) => MoneyText(
                      v.round(),
                      style: T.displayLg,
                      color: c.primary,
                    ),
                  ),
                  const SizedBox(height: Space.md),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Ciclo atual',
                      style: T.small.copyWith(color: c.textSecondary),
                    ),
                    Text(
                      '${cy.start.day}/${cy.start.month} a ${last.day}/${last.month} · Dia $_startDay',
                      style: T.smallStrong.copyWith(color: c.text),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Backup na nuvem',
                      style: T.small.copyWith(color: c.textSecondary),
                    ),
                    Text(
                      sync.isConnected ? 'Google Drive ativo' : 'Local no aparelho',
                      style: T.smallStrong.copyWith(
                        color: sync.isConnected ? c.positive : c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        Reveal(
          index: 3,
          child: Text(
            'Que tal já registrar seu primeiro gasto para acompanhar seu ciclo desde agora?',
            textAlign: TextAlign.center,
            style: T.small.copyWith(color: c.textSecondary),
          ),
        ),
        const SizedBox(height: Space.md),
      ],
    );
  }

  Widget _question(
    BuildContext context,
    String title, {
    String? subtitle,
    required Widget child,
  }) {
    final c = context.c;
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: Space.lg),
          Reveal(
            index: 0,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: T.pageTitle.copyWith(color: c.text),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: Space.sm),
            Reveal(
              index: 1,
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: T.label.copyWith(color: c.textSecondary),
              ),
            ),
          ],
          const SizedBox(height: Space.xl),
          Reveal(index: 2, child: child),
        ],
      ),
    );
  }
}

/// Composição visual limpa e leve da tela de boas-vindas (cores sólidas, sem degradês).
class _WelcomeShowcase extends StatelessWidget {
  const _WelcomeShowcase();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    const bars = [0.42, 0.72, 0.54, 0.88, 0.62, 0.48, 0.78];
    return SpringBuilder(
      value: 1,
      from: 0.92,
      spring: Springs.body,
      builder: (_, t, _) => Transform.scale(
        scale: t,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Space.gutter),
                decoration: ShapeDecoration(
                  color: c.card,
                  shadows: [
                    BoxShadow(
                      color: Palette.neutral950.withValues(
                        alpha: c.isDark ? 0.42 : 0.08,
                      ),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(Space.radiusCard),
                    side: BorderSide(color: c.border.withValues(alpha: 0.7)),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        MareMark(size: 26, onDark: c.isDark),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: Text(
                            'Saldo livre do ciclo',
                            style: T.small.copyWith(color: c.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Tag('Em dia', bg: c.positiveSoft, fg: c.positive),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    SpringBuilder(
                      value: 245000,
                      from: 180000,
                      spring: Springs.settle,
                      builder: (_, v, _) => Text(
                        'R\$ ${(v / 100).toStringAsFixed(2).replaceAll('.', ',')}',
                        style: T.display.copyWith(color: c.text),
                      ),
                    ),
                    const SizedBox(height: Space.base),
                    // Mini gráfico visual de barras da semana (cores sólidas)
                    SizedBox(
                      height: 40,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < bars.length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: FractionallySizedBox(
                                heightFactor: bars[i],
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  decoration: ShapeDecoration(
                                    color: i == 3
                                        ? c.positive
                                        : (i >= 4
                                              ? c.primarySoft
                                              : c.primary),
                                    shape: RoundedSuperellipseBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: _VisualChip(
                      icon: LucideIcons.piggyBank,
                      color: c.positive,
                      label: 'Caixinhas · R\$ 1.200',
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: _VisualChip(
                      icon: LucideIcons.bellRing,
                      color: c.primary,
                      label: 'Nubank · R\$ 42',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VisualChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  const _VisualChip({
    required this.icon,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (bg, fg) = softActionTone(color, isDark: c.isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: ShapeDecoration(
        color: c.card,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border.withValues(alpha: 0.55)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: ShapeDecoration(
              color: bg,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Icon(icon, size: 14, color: fg),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              label,
              style: T.tiny.copyWith(
                color: c.text,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Barra de progresso linear fina no topo com física de mola (cor sólida).
class _LinearProgress extends StatelessWidget {
  final double progress;
  final int step;
  final int total;
  const _LinearProgress({
    required this.progress,
    this.step = 1,
    this.total = 6,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      label: 'Progresso ${(progress * 100).round()}%',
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
        child: SpringBuilder(
          value: progress.clamp(0.0, 1.0),
          spring: Springs.snappy,
          builder: (_, v, _) => FractionallySizedBox(
            widthFactor: v.clamp(0.0, 1.0),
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
    );
  }
}
