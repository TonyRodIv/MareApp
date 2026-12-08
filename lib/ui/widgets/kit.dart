import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/money.dart';
import '../../core/perf.dart';
import '../../data/brands.dart';
import '../../data/store.dart';
import '../../core/color_engine.dart';
import '../../core/theme.dart';
import 'motion.dart' show BlurSwitcher, SpringBuilder, Springs, easeOutExpo, reduceMotion;

/// Informa às telas filhas dentro da `Shell` a largura ocupada pela barra lateral.
class RailInsetScope extends InheritedWidget {
  final double inset;
  const RailInsetScope({super.key, required this.inset, required super.child});

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RailInsetScope>()?.inset ?? 0.0;

  @override
  bool updateShouldNotify(RailInsetScope old) => old.inset != inset;
}

// ── Toque com feedback (escala + háptico) ───────────────────

class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;
  final String? semanticLabel;
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.haptic = true,
    this.semanticLabel,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final reduced = reduceMotion(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress,
        child: AnimatedScale(
          scale: (!reduced && _down) ? widget.scale : 1,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 80),
          curve: Curves.easeOut,
          child: AnimatedOpacity(
            opacity: enabled ? 1 : 0.45,
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 120),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ── Botões ──────────────────────────────────────────────────

enum BtnKind { primary, secondary, ghost, outline, danger }

/// Vermelho saturado com contraste ≥ 4.5 contra o texto claro (vermelho 50).
Color dangerFill() => ensureContrast(Palette.red.s600, [Palette.red.s50], 4.5);

/// Gera par (fundo desbotado suave, texto/ícone mais claro/nítido no centro)
/// adaptado ao tema claro e escuro em OKLCH — padrão dos botões principais da
/// Carteira e da Sincronização.
(Color, Color) softActionTone(Color seed, {required bool isDark}) {
  final o = toOklch(seed);
  if (isDark) {
    final bg = fromOklch(0.32, (o.c * 0.48).clamp(0.038, 0.082), o.h);
    final rawFg = fromOklch(0.93, (o.c * 0.16).clamp(0.012, 0.028), o.h);
    final fg = ensureContrast(rawFg, [bg], 7.0);
    return (bg, fg);
  }
  final bg = fromOklch(0.90, (o.c * 0.36).clamp(0.028, 0.064), o.h);
  final rawFg = fromOklch(0.32, (o.c * 0.52).clamp(0.045, 0.095), o.h);
  final fg = ensureContrast(rawFg, [bg], 7.0);
  return (bg, fg);
}

class PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool expand;
  final double height;
  final Color? background;
  final Color? foreground;
  const PillButton(
    this.label, {
    super.key,
    this.icon,
    this.trailingIcon,
    this.onTap,
    this.kind = BtnKind.primary,
    this.expand = true,
    this.height = 56,
    this.background,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (primaryBg, primaryFg) = softActionTone(
      c.palette.primary[500],
      isDark: c.isDark,
    );
    final (bg0, fg0, border) = switch (kind) {
      BtnKind.primary => (primaryBg, primaryFg, null),
      BtnKind.secondary => (c.secondary, c.onSecondary, null),
      BtnKind.ghost => (c.card, c.text, null),
      BtnKind.outline => (
        const Color(0x00000000),
        c.primary,
        Border.all(color: c.primary.withValues(alpha: 0.4), width: 1.5),
      ),
      // Suave: fundo avermelhado contido sem borda, com texto vermelho nítido.
      BtnKind.danger => (c.negativeSoft, c.negative, null),
    };
    final bg = background ?? bg0;
    final fg = foreground ?? fg0;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: 18,
            color: kind == BtnKind.secondary && foreground == null
                ? c.accentWarm
                : fg,
          ),
          const SizedBox(width: Space.sm),
        ],
        Flexible(
          child: Text(
            label,
            style: (height <= 48 ? T.labelStrong : T.bodyStrong).copyWith(
              color: fg,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailingIcon != null) ...[
          const SizedBox(width: Space.sm),
          Icon(trailingIcon, size: 18, color: fg),
        ],
      ],
    );
    return Pressable(
      onTap: onTap,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(
          horizontal: height <= 48 ? Space.md : Space.base,
        ),
        decoration: BoxDecoration(
          color: bg,
          border: border,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: content,
      ),
    );
  }
}

class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? bg;
  final Color? fg;
  final String? label;
  final bool glass;
  const RoundIconButton(
    this.icon, {
    super.key,
    this.onTap,
    this.size = 48,
    this.bg,
    this.fg,
    this.label,
    this.glass = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final reduced = reduceMotion(context);
    final iconChild = AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) => reduced
          ? FadeTransition(opacity: anim, child: child)
          : FadeTransition(
              opacity: anim,
              child: RotationTransition(
                turns: Tween(begin: -0.16, end: 0.0).animate(anim),
                child: ScaleTransition(scale: anim, child: child),
              ),
            ),
      child: Icon(
        icon,
        key: ValueKey(icon.codePoint),
        size: size * 0.46,
        color: fg ?? c.text,
      ),
    );
    final Widget body;
    if (glass) {
      final perf = context.perf;
      final scrollT = TopBarScrollProgress.maybeOf(context);
      final t = scrollT ?? 1.0;
      final sigma = 24.0 * perf.glassSigmaFactor * t;
      final fillAlpha = (c.isDark ? 0.56 : 0.62) * t;
      final baseColor =
          bg ?? (perf.allowBlur ? c.glassBg : (c.isDark ? c.card : Palette.neutral0));
      final borderAlpha = (c.isDark ? 0.12 : 0.08) * t;
      final circle = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: t <= 0.01
              ? const Color(0x00000000)
              : baseColor.withValues(alpha: fillAlpha),
          shape: BoxShape.circle,
          border: t <= 0.01
              ? null
              : Border.all(
                  color: (c.isDark ? Palette.neutral0 : Palette.neutral950)
                      .withValues(alpha: borderAlpha),
                ),
        ),
        child: iconChild,
      );
      body = perf.allowBlur && sigma >= 0.8
          ? ClipOval(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: circle,
              ),
            )
          : circle;
    } else {
      body = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg ?? c.card, shape: BoxShape.circle),
        child: iconChild,
      );
    }
    return Pressable(onTap: onTap, semanticLabel: label, child: body);
  }
}

/// Botão "voltar" do topo das telas: transparente no topo e ganha fundo
/// translúcido com blur ao rolar a página.
class BackChevron extends StatelessWidget {
  final VoidCallback? onTap;
  const BackChevron({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final t = TopBarScrollProgress.maybeOf(context) ?? 0.0;
    final perf = context.perf;
    final sigma = 22.0 * perf.glassSigmaFactor * t;
    final fillAlpha = (c.isDark ? 0.56 : 0.62) * t;
    final baseColor = perf.allowBlur ? c.glassBg : (c.isDark ? c.card : Palette.neutral0);
    final borderAlpha = (c.isDark ? 0.12 : 0.08) * t;

    final circle = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: t <= 0.01
            ? const Color(0x00000000)
            : baseColor.withValues(alpha: fillAlpha),
        shape: BoxShape.circle,
        border: t <= 0.01
            ? null
            : Border.all(
                color: (c.isDark ? Palette.neutral0 : Palette.neutral950)
                    .withValues(alpha: borderAlpha),
              ),
      ),
      child: Icon(LucideIcons.chevronLeft, color: c.text, size: 26),
    );

    final body = perf.allowBlur && sigma >= 0.8
        ? ClipOval(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: circle,
            ),
          )
        : circle;

    return Pressable(
      semanticLabel: 'Voltar',
      onTap: onTap ?? () => Navigator.of(context).maybePop(),
      child: body,
    );
  }
}

// ── Chips / tags ────────────────────────────────────────────

class ChipButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final IconData? icon;
  final Color? dot;
  final Color? bg;
  const ChipButton(
    this.label, {
    super.key,
    this.onTap,
    this.selected = false,
    this.icon,
    this.dot,
    this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final reduced = reduceMotion(context);
    return Semantics(
      selected: selected,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: reduced ? Duration.zero : const Duration(milliseconds: 180),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: ShapeDecoration(
          color: selected ? c.primary : (bg ?? c.card),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
            ],
            if (icon != null) ...[
              Icon(icon, size: 16, color: selected ? c.onPrimary : c.text),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: T.label.copyWith(
                fontWeight: FontWeight.w600,
                color: selected ? c.onPrimary : c.text,
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class Tag extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? bg;
  final Color? fg;
  const Tag(this.label, {super.key, this.icon, this.bg, this.fg});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final color = fg ?? c.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(
        color: bg ?? c.cardAlt,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: T.small.copyWith(color: color, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

// ── Cards ───────────────────────────────────────────────────

/// Card padrão do dashboard: título + seta ↗ que leva ao detalhe.
class AppCard extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final Widget child;
  final Widget? background;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? color;
  final bool expandChild;
  final bool bordered;
  const AppCard({
    super.key,
    this.title,
    this.titleWidget,
    required this.child,
    this.background,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.expandChild = false,
    this.bordered = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final hasHeader = title != null || titleWidget != null;
    final content = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: expandChild ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (hasHeader)
            Row(
              children: [
                Expanded(
                  child:
                      titleWidget ??
                      Text(
                        title!,
                        style: T.label.copyWith(
                          color: c.text,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                ),
                if (onTap != null)
                  Icon(
                    LucideIcons.arrowUpRight,
                    size: 18,
                    color: c.textSecondary,
                  ),
              ],
            ),
          if (hasHeader) const SizedBox(height: Space.md),
          if (expandChild) Expanded(child: child) else child,
        ],
      ),
    );
    final body = Container(
      width: double.infinity,
      decoration: ShapeDecoration(
        color: color ?? c.card,
        shadows: c.isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0A0A0D12),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(Space.radiusCard),
          side: bordered
              ? BorderSide(
                  color: c.border.withValues(alpha: c.isDark ? 0.5 : 0.65),
                )
              : BorderSide.none,
        ),
      ),
      child: background == null
          ? content
          : ClipRSuperellipse(
              borderRadius: BorderRadius.circular(Space.radiusCard),
              child: Stack(
                fit: expandChild ? StackFit.expand : StackFit.passthrough,
                children: [
                  Positioned.fill(child: IgnorePointer(child: background!)),
                  content,
                ],
              ),
            ),
    );
    return onTap == null
        ? body
        : Pressable(onTap: onTap, scale: 0.985, child: body);
  }
}

/// Valor monetário com "R$" no mesmo tamanho e alinhamento do número.
class MoneyText extends StatelessWidget {
  final Cents cents;
  final TextStyle style;
  final bool hidden;
  final Color? color;
  final bool signed;
  const MoneyText(
    this.cents, {
    super.key,
    required this.style,
    this.hidden = false,
    this.color,
    this.signed = false,
  });

  @override
  Widget build(BuildContext context) {
    final col = color ?? context.c.text;
    final neg = cents < 0;
    final sign = neg ? '−' : (signed && cents > 0 ? '+' : '');
    final formatted = '${sign}R\$ ${fmtNumber(cents.abs(), hidden: hidden)}';
    return Semantics(
      label: hidden ? 'Valor oculto' : fmtMoney(cents),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: BlurSwitcher(
          child: Text(
            formatted,
            key: ValueKey(hidden),
            style: style.copyWith(
              color: col,
              fontFeatures: const [ui.FontFeature.tabularFigures()],
            ),
            maxLines: 1,
          ),
        ),
      ),
    );
  }
}

// ── Segmented (Cupertino estilizado) ────────────────────────

class Segmented<V extends Object> extends StatelessWidget {
  final V value;
  final Map<V, String> options;
  final ValueChanged<V> onChanged;
  final Color? trackColor;
  final Color? thumbColor;
  const Segmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.trackColor,
    this.thumbColor,
  });

  /// Barra de abas em formato pílula (altura 40px igual aos chips de filtro,
  /// com 4px de respiro interno e indicador deslizante suave).
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final keys = options.keys.toList();
    final index = keys.indexOf(value).clamp(0, keys.length - 1);
    final track = trackColor ?? (c.isDark ? c.card : c.surfaceLow);
    final thumb = thumbColor ?? (c.isDark ? c.surfaceHigh : c.card);
    return Container(
      height: 40,
      width: double.infinity,
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: track,
        shape: const StadiumBorder(),
      ),
      child: LayoutBuilder(
        builder: (ctx, box) {
          final w = box.maxWidth / keys.length;
          return Stack(
            children: [
              SpringBuilder(
                value: index.toDouble(),
                spring: Springs.settle,
                builder: (_, v, _) => Positioned(
                  left: v * w,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: thumb,
                      shadows: c.isDark
                          ? null
                          : const [
                              BoxShadow(
                                color: Color(0x1A0A0D12),
                                blurRadius: 3,
                                offset: Offset(0, 1),
                              ),
                              BoxShadow(
                                color: Color(0x0F0A0D12),
                                blurRadius: 2,
                                offset: Offset(0, 1),
                              ),
                            ],
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final k in keys)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: k == value,
                        label: options[k],
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (k == value) return;
                            HapticFeedback.selectionClick();
                            onChanged(k);
                          },
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 180),
                              style: (k == value ? T.labelStrong : T.label)
                                  .copyWith(
                                    color: k == value ? c.text : c.textSecondary,
                                  ),
                              child: Text(
                                options[k]!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── Campos ──────────────────────────────────────────────────

class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: T.label.copyWith(color: context.c.text)),
  );
}

class AppField extends StatelessWidget {
  final TextEditingController? controller;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final bool autofocus;
  final TextInputAction? action;
  final Widget? prefix;
  final Widget? suffix;
  final int? maxLength;
  final FocusNode? focusNode;
  final List<TextInputFormatter>? formatters;
  final TextCapitalization capitalization;
  final bool pill;
  final Color? bg;
  final int? maxLines;
  final int? minLines;
  const AppField({
    super.key,
    this.controller,
    this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.autofocus = false,
    this.action,
    this.prefix,
    this.suffix,
    this.maxLength,
    this.focusNode,
    this.formatters,
    this.capitalization = TextCapitalization.sentences,
    this.pill = false,
    this.bg,
    this.maxLines = 1,
    this.minLines,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fill = bg ?? c.card;
    final field = CupertinoTextField(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      keyboardType: keyboardType,
      autofocus: autofocus,
      textInputAction: action,
      maxLength: maxLength,
      maxLines: maxLines,
      minLines: minLines,
      inputFormatters: formatters,
      textCapitalization: capitalization,
      keyboardAppearance: c.brightness,
      cursorColor: c.accent,
      style: (pill ? T.label : T.body).copyWith(color: c.text),
      placeholderStyle: (pill ? T.label : T.body).copyWith(
        color: c.textSecondary,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: pill ? Space.md : Space.base,
        vertical: pill ? 14 : Space.base,
      ),
      prefix: prefix == null
          ? null
          : Padding(
              padding: EdgeInsets.only(left: pill ? Space.base : Space.base),
              child: prefix,
            ),
      suffix: suffix == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(right: Space.md),
              child: suffix,
            ),
      decoration: pill
          ? const BoxDecoration(color: Color(0x00000000))
          : BoxDecoration(
              color: fill,
              border: bg != null
                  ? null
                  : Border.all(
                      color: c.border.withValues(alpha: c.isDark ? 0.55 : 0.75),
                    ),
              borderRadius: BorderRadius.circular(Space.radiusField),
            ),
    );
    if (!pill) return field;
    return Container(
      decoration: ShapeDecoration(
        color: fill,
        shape: const StadiumBorder(),
      ),
      child: field,
    );
  }
}

/// Linha clicável que parece um campo (abre picker/sheet).
class SelectField extends StatelessWidget {
  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final Widget? leading;
  final Color? bg;
  const SelectField({
    super.key,
    this.value,
    required this.placeholder,
    required this.onTap,
    this.leading,
    this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: ShapeDecoration(
          color: bg ?? c.card,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(Space.radiusField),
          ),
        ),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Text(
                value ?? placeholder,
                style: T.body.copyWith(
                  color: value == null ? c.textTertiary : c.text,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(LucideIcons.chevronDown, size: 18, color: c.textSecondary),
          ],
        ),
      ),
    );
  }
}

// ── Ícone de categoria / caixinha ───────────────────────────

/// Renderiza o ícone em estilo Keyline Duotone (`assets/icons/duotone/`)
/// quando disponível para categorias e gastos, com fallback automático para [Icon].
class DuotoneIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color color;
  const DuotoneIcon(
    this.icon, {
    super.key,
    required this.size,
    required this.color,
  });

  static final Map<int, String> _slugByCodePoint = {
    LucideIcons.utensils.codePoint: 'utensils',
    LucideIcons.car.codePoint: 'car',
    LucideIcons.house.codePoint: 'house',
    LucideIcons.receipt.codePoint: 'receipt',
    LucideIcons.heartPulse.codePoint: 'heart-pulse',
    LucideIcons.graduationCap.codePoint: 'graduation-cap',
    LucideIcons.ticket.codePoint: 'ticket',
    LucideIcons.gamepad2.codePoint: 'gamepad-2',
    LucideIcons.plane.codePoint: 'plane',
    LucideIcons.shoppingBag.codePoint: 'shopping-bag',
    LucideIcons.laptop.codePoint: 'laptop',
    LucideIcons.tv.codePoint: 'tv',
    LucideIcons.shirt.codePoint: 'shirt',
    LucideIcons.pawPrint.codePoint: 'paw-print',
    LucideIcons.ellipsis.codePoint: 'ellipsis',
    LucideIcons.pizza.codePoint: 'pizza',
    LucideIcons.coffee.codePoint: 'coffee',
    LucideIcons.croissant.codePoint: 'croissant',
    LucideIcons.cake.codePoint: 'cake',
    LucideIcons.beer.codePoint: 'beer',
    LucideIcons.wine.codePoint: 'wine',
    LucideIcons.martini.codePoint: 'martini',
    LucideIcons.beef.codePoint: 'beef',
    LucideIcons.shoppingCart.codePoint: 'shopping-cart',
    LucideIcons.apple.codePoint: 'apple',
    LucideIcons.fuel.codePoint: 'fuel',
    LucideIcons.parkingCircle.codePoint: 'parking-circle',
    LucideIcons.wrench.codePoint: 'wrench',
    LucideIcons.zap.codePoint: 'zap',
    LucideIcons.droplet.codePoint: 'droplet',
    LucideIcons.flame.codePoint: 'flame',
    LucideIcons.wifi.codePoint: 'wifi',
    LucideIcons.smartphone.codePoint: 'smartphone',
    LucideIcons.keyRound.codePoint: 'key-round',
    LucideIcons.armchair.codePoint: 'armchair',
    LucideIcons.monitor.codePoint: 'monitor',
    LucideIcons.keyboard.codePoint: 'keyboard',
    LucideIcons.mouse.codePoint: 'mouse',
    LucideIcons.headphones.codePoint: 'headphones',
    LucideIcons.camera.codePoint: 'camera',
    LucideIcons.watch.codePoint: 'watch',
    LucideIcons.footprints.codePoint: 'footprints',
    LucideIcons.sparkles.codePoint: 'sparkles',
    LucideIcons.gift.codePoint: 'gift',
    LucideIcons.flower2.codePoint: 'flower-2',
    LucideIcons.dumbbell.codePoint: 'dumbbell',
    LucideIcons.pill.codePoint: 'pill',
    LucideIcons.stethoscope.codePoint: 'stethoscope',
    LucideIcons.smile.codePoint: 'smile',
    LucideIcons.brain.codePoint: 'brain',
    LucideIcons.scissors.codePoint: 'scissors',
    LucideIcons.bookOpen.codePoint: 'book-open',
    LucideIcons.clapperboard.codePoint: 'clapperboard',
    LucideIcons.music.codePoint: 'music',
    LucideIcons.partyPopper.codePoint: 'party-popper',
    LucideIcons.heartHandshake.codePoint: 'heart-handshake',
    LucideIcons.bus.codePoint: 'bus',
    LucideIcons.trainFront.codePoint: 'train-front',
    LucideIcons.luggage.codePoint: 'luggage',
    LucideIcons.bedDouble.codePoint: 'bed-double',
    LucideIcons.bike.codePoint: 'bike',
    LucideIcons.building2.codePoint: 'building-2',
    LucideIcons.droplets.codePoint: 'droplets',
    LucideIcons.sandwich.codePoint: 'sandwich',
    LucideIcons.candy.codePoint: 'cake',
    LucideIcons.iceCreamCone.codePoint: 'cake',
    LucideIcons.iceCreamBowl.codePoint: 'cake',
    LucideIcons.dog.codePoint: 'paw-print',
    LucideIcons.cat.codePoint: 'paw-print',
    LucideIcons.piggyBank.codePoint: 'piggy-bank',
    LucideIcons.baby.codePoint: 'baby',
    LucideIcons.briefcase.codePoint: 'briefcase',
    LucideIcons.target.codePoint: 'target',
  };

  @override
  Widget build(BuildContext context) {
    final slug = _slugByCodePoint[icon.codePoint];
    // Nunca usar 100% opaco (especialmente preto); mantém duas camadas suaves.
    final alpha = color.computeLuminance() < 0.12 ? 0.78 : 0.86;
    if (slug == null) {
      return Icon(icon, size: size, color: color.withValues(alpha: alpha));
    }
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Opacity(
          opacity: alpha,
          child: SvgPicture.asset(
            'assets/icons/duotone/$slug.svg',
            width: size,
            height: size,
            fit: BoxFit.contain,
            alignment: Alignment.center,
            colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          ),
        ),
      ),
    );
  }
}

/// Ícone num círculo de cor saturada, com o glifo em branco ou preto (o que
/// contrastar mais). Com `solid: false` volta ao fundo suave tingido.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final bool solid;
  const IconBadge(
    this.icon,
    this.color, {
    super.key,
    this.size = 44,
    this.solid = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fill = solid
        ? color
        : color.withValues(alpha: c.isDark ? 0.18 : 0.14);
    final fg = solid
        ? onColor(color, light: Palette.neutral0, dark: const Color(0xFF0A0A0A))
        : c.tone(color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
      child: Center(child: DuotoneIcon(icon, size: size * 0.5, color: fg)),
    );
  }
}

/// Logo da marca (quando o nome do gasto cita uma conhecida) num círculo limpo;
/// senão, escolhe automaticamente um ícone inteligente do Lucide pelo nome ou
/// cai no ícone da categoria. Também usa o fallback quando estiver sem rede.
///
/// Para garantir que o círculo do container nunca tenha cor destoante do fundo
/// real do ícone (ex.: favicon com fundo branco dentro de círculo azul, ou
/// Prime Video azul-escuro dentro de azul-claro), amostra automaticamente os
/// pixels da borda da imagem carregada na primeira exibição e faz cache da cor
/// real de fundo por domínio (com exceção do Spotify, cujo glifo verde sobre
/// fundo transparente deve sempre ficar sobre fundo preto `#000000`).
class BrandLogo extends StatefulWidget {
  final String name;
  final IconData icon;
  final Color color;
  final double size;
  const BrandLogo({
    super.key,
    required this.name,
    required this.icon,
    required this.color,
    this.size = 40,
  });

  static final Map<String, Color> _detectedBgCache = {
    'spotify.com': const Color(0xFF000000),
    'vivo.com.br': const Color(0xFFFFFFFF),
    'claro.com.br': const Color(0xFFFFFFFF),
    'tim.com.br': const Color(0xFFFFFFFF),
    'oi.com.br': const Color(0xFFFFFFFF),
    'sky.com.br': const Color(0xFFFFFFFF),
    'algar.com.br': const Color(0xFFFFFFFF),
    'brisanet.com.br': const Color(0xFFFFFFFF),
    'desktop.com.br': const Color(0xFFFFFFFF),
    'unifique.com.br': const Color(0xFFFFFFFF),
    'starlink.com': const Color(0xFFFFFFFF),
  };

  @override
  State<BrandLogo> createState() => _BrandLogoState();
}

class _BrandLogoState extends State<BrandLogo> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  String? _domain;
  Color? _detectedBg;

  @override
  void initState() {
    super.initState();
    _syncSpec();
  }

  @override
  void didUpdateWidget(BrandLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name) _syncSpec();
  }

  @override
  void dispose() {
    _unsubscribe();
    super.dispose();
  }

  void _unsubscribe() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _syncSpec() {
    _unsubscribe();
    final spec = brandSpecFor(widget.name);
    _domain = spec?.domain;
    if (_domain == null) {
      _detectedBg = null;
      return;
    }
    final cached = BrandLogo._detectedBgCache[_domain!];
    if (cached != null) {
      _detectedBg = cached;
      return;
    }
    _detectedBg = null;
    final provider = NetworkImage(brandLogoUrl(_domain!));
    final stream = provider.resolve(ImageConfiguration.empty);
    _stream = stream;
    _listener = ImageStreamListener(
      (info, _) => _sampleEdgeColor(_domain!, info.image, spec!.bg),
      onError: (_, _) {},
    );
    stream.addListener(_listener!);
  }

  Future<void> _sampleEdgeColor(
    String domain,
    ui.Image img,
    Color fallbackBg,
  ) async {
    if (BrandLogo._detectedBgCache.containsKey(domain)) return;
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return;
      final w = img.width;
      final h = img.height;
      if (w < 4 || h < 4) return;

      // Amostra 12 pontos ao longo das bordas do favicon para descobrir a cor
      // real do fundo da imagem (ignorando pixels transparentes).
      final pts = <(int, int)>[
        (1, 1),
        (w ~/ 2, 1),
        (w - 2, 1),
        (1, h ~/ 2),
        (w - 2, h ~/ 2),
        (1, h - 2),
        (w ~/ 2, h - 2),
        (w - 2, h - 2),
        (w ~/ 4, 1),
        ((w * 3) ~/ 4, 1),
        (1, h ~/ 4),
        (w - 2, (h * 3) ~/ 4),
      ];
      var rSum = 0;
      var gSum = 0;
      var bSum = 0;
      var opaqueCount = 0;
      for (final (px, py) in pts) {
        final offset = (py * w + px) * 4;
        if (offset + 3 >= data.lengthInBytes) continue;
        final r = data.getUint8(offset);
        final g = data.getUint8(offset + 1);
        final b = data.getUint8(offset + 2);
        final a = data.getUint8(offset + 3);
        if (a >= 210) {
          rSum += r;
          gSum += g;
          bSum += b;
          opaqueCount++;
        }
      }
      final Color resolved;
      if (opaqueCount >= 4) {
        resolved = Color.fromARGB(
          255,
          (rSum / opaqueCount).round().clamp(0, 255),
          (gSum / opaqueCount).round().clamp(0, 255),
          (bSum / opaqueCount).round().clamp(0, 255),
        );
      } else {
        resolved = fallbackBg;
      }
      BrandLogo._detectedBgCache[domain] = resolved;
      if (mounted && _domain == domain) {
        setState(() => _detectedBg = resolved);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final resolvedIcon = smartIconFor(widget.name) ?? widget.icon;
    final fallback = IconBadge(resolvedIcon, widget.color, size: size);
    final spec = brandSpecFor(widget.name);
    if (spec == null) return fallback;
    final bg =
        _detectedBg ?? BrandLogo._detectedBgCache[spec.domain] ?? spec.bg;
    final pad = (size * spec.inset).clamp(0.0, size * 0.22);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          fallback,
          Image.network(
            brandLogoUrl(spec.domain),
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
            frameBuilder: (context, child, frame, synchronousCall) {
              if (frame == null && !synchronousCall) {
                return const SizedBox.shrink();
              }
              return ClipOval(
                child: ColoredBox(
                  color: bg,
                  child: Padding(
                    padding: EdgeInsets.all(pad),
                    child: SizedBox.expand(child: child),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ── Avatar ──────────────────────────────────────────────────

class Avatar extends StatelessWidget {
  final String? path;
  final String name;
  final double size;
  const Avatar({super.key, this.path, required this.name, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().isEmpty
        ? ''
        : name
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((p) => p.characters.first.toUpperCase())
              .join();
    final isNetwork =
        path != null &&
        (path!.startsWith('http://') || path!.startsWith('https://'));
    final hasPath = path != null && path!.isNotEmpty;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = (size * dpr).round().clamp(48, 384);
    final fallback = Center(
      child: initials.isEmpty
          ? Icon(
              LucideIcons.user,
              color: Palette.brandSky,
              size: size * 0.45,
            )
          : Text(
              initials,
              style: T.bodyStrong.copyWith(
                fontSize: size * 0.36,
                color: Palette.brandSky,
              ),
            ),
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Palette.brandDeep,
      ),
      child: isNetwork
          ? Image.network(
              path!,
              fit: BoxFit.cover,
              width: size,
              height: size,
              cacheWidth: cachePx,
              cacheHeight: cachePx,
              errorBuilder: (_, _, _) => fallback,
            )
          : hasPath
          ? Image.file(
              File(path!),
              fit: BoxFit.cover,
              width: size,
              height: size,
              cacheWidth: cachePx,
              cacheHeight: cachePx,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback,
    );
  }
}

// ── Marca Contaí ───────────────────────────────────────────

/// Símbolo da carteira (KV1 V1 · Índigo & Menta).
class MareMark extends StatelessWidget {
  final double size;
  final bool onDark;
  const MareMark({super.key, this.size = 32, this.onDark = true});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MarkPainter(onDark));
}

class _MarkPainter extends CustomPainter {
  final bool onDark;
  _MarkPainter(this.onDark);
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 256.0;
    canvas.save();
    canvas.scale(k, k);

    // Aba traseira índigo escuro
    final flap = Path()
      ..moveTo(60, 104)
      ..lineTo(60, 72)
      ..cubicTo(60, 66, 65, 61, 72, 60)
      ..lineTo(182, 48)
      ..cubicTo(194, 47, 202, 55, 202, 66)
      ..lineTo(202, 104)
      ..close();
    canvas.drawPath(flap, Paint()..color = const Color(0xFF3730A3));

    // Cartão menta
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(50, 64, 134, 46),
        const Radius.circular(14),
      ),
      Paint()..color = const Color(0xFF30D158),
    );

    // Corpo principal índigo
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(30, 88, 188, 122),
        const Radius.circular(34),
      ),
      Paint()..color = const Color(0xFF5E5CE6),
    );

    // Fecho + pino
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(146, 128, 80, 42),
        const Radius.circular(21),
      ),
      Paint()..color = const Color(0xFF818CF8),
    );
    canvas.drawCircle(
      const Offset(169, 149),
      9,
      Paint()..color = const Color(0xFF1E1B4B),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.onDark != onDark;
}

/// Wordmark "Contaí" com o "í" na cor secundária do tema.
class MareWordmark extends StatelessWidget {
  final double size;
  final Color? color;
  const MareWordmark({super.key, this.size = 22, this.color});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Contaí',
    excludeSemantics: true,
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Conta',
            style: T.headline.copyWith(
              fontSize: size,
              fontWeight: FontWeight.w700,
              color: color ?? context.c.text,
              letterSpacing: -0.3,
            ),
          ),
          TextSpan(
            text: 'í',
            style: T.headline.copyWith(
              fontSize: size,
              fontWeight: FontWeight.w700,
              color: context.c.accentWarm,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Fundo com brilho gradual (sem corte abrupto) ────────────

class GlowBackground extends StatelessWidget {
  final double height;
  final Color? tint;
  final bool useHeader;
  const GlowBackground({
    super.key,
    this.height = 420,
    this.tint,
    this.useHeader = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final storeData = StoreScope.maybeOf(context)?.data;
    final headerPath = (useHeader && (storeData?.expProfileHeader ?? false))
        ? storeData?.headerPath
        : null;
    if (headerPath != null && headerPath.isNotEmpty) {
      final isUrl = headerPath.startsWith('http://') ||
          headerPath.startsWith('https://') ||
          headerPath.startsWith('blob:') ||
          headerPath.startsWith('data:');
      final img = isUrl
          ? Image.network(
              headerPath,
              fit: BoxFit.cover,
              width: double.infinity,
              height: height,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            )
          : Image.file(
              File(headerPath),
              fit: BoxFit.cover,
              width: double.infinity,
              height: height,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            );
      return IgnorePointer(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              img,
              // Fade escuro no topo para contraste da barra/títulos
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF000000).withValues(alpha: 0.68),
                      const Color(0xFF000000).withValues(alpha: 0.34),
                      const Color(0xFF000000).withValues(alpha: 0.14),
                    ],
                    stops: const [0.0, 0.42, 1.0],
                  ),
                ),
              ),
              // Blur progressivo forte visível sobre a metade inferior da imagem
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: height * 0.66,
                child: ProgressiveBlur(
                  direction: AxisDirection.up,
                  maxSigma: 36,
                  tint: c.bg,
                  tintOpacity: 0.42,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: height * 0.28,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        c.bg.withValues(alpha: 0.0),
                        c.bg.withValues(alpha: 0.65),
                        c.bg,
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Gradiente atmosférico suave na cor do tema: interpola apenas em direção
    // a c.bg com curva ease-out (sem misturar cor complementar oposta em sRGB,
    // o que dessaturaria o meio do gradiente para cinza) e atinge 100% c.bg
    // antes do fim da caixa para nunca deixar corte ou faixa acinzentada.
    final spec = accentThemeFor(tint ?? c.seed);
    final base = tint ?? spec.primary;
    final peakAlpha = c.isDark ? 0.25 : 0.20;
    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.alphaBlend(base.withValues(alpha: peakAlpha), c.bg),
                Color.alphaBlend(
                  base.withValues(alpha: peakAlpha * 0.58),
                  c.bg,
                ),
                Color.alphaBlend(
                  base.withValues(alpha: peakAlpha * 0.24),
                  c.bg,
                ),
                Color.alphaBlend(
                  base.withValues(alpha: peakAlpha * 0.06),
                  c.bg,
                ),
                c.bg,
              ],
              stops: const [0.0, 0.26, 0.54, 0.78, 1.0],
            ),
          ),
        ),
      ),
    );
  }
}

/// Envolve uma tela rolável fazendo com que o [GlowBackground] (cor ou header)
/// role junto com o conteúdo em vez de ficar fixo ao fundo.
class GlowScrollStack extends StatefulWidget {
  final double height;
  final Color? tint;
  final bool useHeader;
  final Widget child;
  const GlowScrollStack({
    super.key,
    this.height = 440,
    this.tint,
    this.useHeader = true,
    required this.child,
  });

  @override
  State<GlowScrollStack> createState() => _GlowScrollStackState();
}

class _GlowScrollStackState extends State<GlowScrollStack> {
  final _offset = ValueNotifier<double>(0.0);

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
          _offset.value = n.metrics.pixels;
        }
        return false;
      },
      child: Stack(
        children: [
          ValueListenableBuilder<double>(
            valueListenable: _offset,
            builder: (_, px, child) => Transform.translate(
              offset: Offset(0, -px.clamp(-120.0, widget.height + 60)),
              child: child,
            ),
            child: GlowBackground(
              height: widget.height,
              tint: widget.tint,
              useHeader: widget.useHeader,
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

// ── Progressive Blur real via GLSL Fragment Shader (Impeller) ─

/// Blur progressivo contínuo por pixel usando [ui.ImageFilter.shader] (1 única passagem na GPU).
/// O raio do desfoque cresce suavemente de 0px até [maxSigma] seguindo curva quadrática,
/// sem degraus nem empilhamento de BackdropFilters. Em ambientes sem suporte a shader filter
/// (ex.: testes unitários ou fallback Skia), degrada de forma segura para gradiente suave.
class ProgressiveBlur extends StatefulWidget {
  final AxisDirection direction; // down = topo->baixo, up = baixo->topo
  final double maxSigma;
  final double tintOpacity;
  final Color? tint;
  const ProgressiveBlur({
    super.key,
    required this.direction,
    this.maxSigma = 20,
    this.tintOpacity = 0.62,
    this.tint,
  });

  static ui.FragmentProgram? _program;
  static bool _loadAttempted = false;

  static Future<void> preload() async {
    if (_loadAttempted) return;
    _loadAttempted = true;
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    try {
      _program = await ui.FragmentProgram.fromAsset(
        'shaders/progressive_blur.frag',
      );
    } catch (_) {
      _program = null;
    }
  }

  @override
  State<ProgressiveBlur> createState() => _ProgressiveBlurState();
}

class _ProgressiveBlurState extends State<ProgressiveBlur> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _initShader();
  }

  Future<void> _initShader() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    if (ProgressiveBlur._program == null && !ProgressiveBlur._loadAttempted) {
      await ProgressiveBlur.preload();
    }
    final prog = ProgressiveBlur._program;
    if (prog != null && mounted) {
      setState(() => _shader = prog.fragmentShader());
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final perf = context.perf;
    final baseColor = widget.tint ?? c.bg;
    final fromTop = widget.direction == AxisDirection.down;
    final begin = fromTop ? Alignment.topCenter : Alignment.bottomCenter;
    final end = fromTop ? Alignment.bottomCenter : Alignment.topCenter;
    final useBlur = perf.allowBlur && widget.maxSigma > 0.15;
    final effectiveTint = useBlur
        ? widget.tintOpacity
        : (widget.tintOpacity * 1.18).clamp(0.0, 0.96);

    final scrim = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: begin,
          end: end,
          colors: [
            baseColor.withValues(alpha: effectiveTint),
            baseColor.withValues(alpha: effectiveTint * 0.62),
            baseColor.withValues(alpha: effectiveTint * 0.20),
            baseColor.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.36, 0.72, 1.0],
        ),
      ),
    );

    if (!useBlur) {
      // Modo economia de bateria / aparelho low-RAM: zero passes de blur na GPU,
      // mantendo leitura limpa com gradiente suave na cor do fundo.
      return IgnorePointer(child: scrim);
    }

    final shader = _shader;
    if (shader == null || !ui.ImageFilter.isShaderFilterSupported) {
      // Fallback leve (web / Skia sem shader): no máximo 8 faixas para não
      // sobrecarregar GPUs mais antigas.
      const strips = 8;
      return IgnorePointer(
        child: RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final h = box.maxHeight;
                  final stripH = h / strips;
                  return Stack(
                    children: [
                      for (var i = 0; i < strips; i++)
                        () {
                          final centre = (i + 0.5) / strips;
                          final t = fromTop ? 1 - centre : centre;
                          final sigma =
                              widget.maxSigma *
                              0.8 *
                              perf.glassSigmaFactor *
                              t *
                              t *
                              t;
                          if (sigma < 0.6) return const SizedBox.shrink();
                          return Positioned(
                            left: 0,
                            right: 0,
                            top: i * stripH,
                            height: stripH + 0.5,
                            child: ClipRect(
                              child: BackdropFilter(
                                filter: ui.ImageFilter.blur(
                                  sigmaX: sigma,
                                  sigmaY: sigma,
                                  tileMode: TileMode.clamp,
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          );
                        }(),
                    ],
                  );
                },
              ),
              scrim,
            ],
          ),
        ),
      );
    }

    // Uniformes após u_size (injetado pelo Impeller nos índices 0 e 1):
    // 2 = u_max_radius, 3 = u_direction, 4 = u_band_px, 5 = u_samples.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final samples = perf.progressiveBlurSamples.toDouble();
    return IgnorePointer(
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, box) {
            final bandPx = (box.maxHeight.isFinite ? box.maxHeight : 160.0) * dpr;
            final radiusPx = (widget.maxSigma * dpr * 1.30).clamp(0.0, 68.0);
            shader.setFloat(2, radiusPx);
            shader.setFloat(3, fromTop ? 0.0 : 1.0);
            shader.setFloat(4, bandPx);
            shader.setFloat(5, samples);
            return ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.shader(shader),
                child: scrim,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Propaga o progresso de rolagem da [PinnedCupertinoBar] para os botões do topo.
class TopBarScrollProgress extends InheritedWidget {
  final double progress;
  const TopBarScrollProgress({
    super.key,
    required this.progress,
    required super.child,
  });

  static double? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TopBarScrollProgress>()?.progress;

  @override
  bool updateShouldNotify(TopBarScrollProgress old) => old.progress != progress;
}

/// Top bar fixa estilo Cupertino com progressive blur ao rolar.
class PinnedCupertinoBar extends StatelessWidget {
  final double height;
  final double? maxWidth;
  final Widget Function(BuildContext context, double progress) builder;
  const PinnedCupertinoBar({
    super.key,
    this.height = 64,
    this.maxWidth,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return SliverPersistentHeader(
      pinned: true,
      delegate: _PinnedBarDelegate(
        top: top,
        height: height,
        maxWidth: maxWidth,
        builder: builder,
      ),
    );
  }
}

class _PinnedBarDelegate extends SliverPersistentHeaderDelegate {
  final double top;
  final double height;
  final double? maxWidth;
  final Widget Function(BuildContext context, double progress) builder;
  _PinnedBarDelegate({
    required this.top,
    required this.height,
    this.maxWidth,
    required this.builder,
  });

  @override
  double get minExtent => top + height;

  @override
  double get maxExtent => top + height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final c = context.c;
    final pos = Scrollable.maybeOf(context)?.position;
    final fallbackProgress = overlapsContent
        ? 1.0
        : (shrinkOffset / 24).clamp(0.0, 1.0);
    final pad = maxWidth == null
        ? sidePadding(context)
        : sidePadding(context, maxWidth: maxWidth!);

    Widget buildBlur(double t) {
      if (t <= 0.005) return const SizedBox.shrink();
      final eased = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));
      return Positioned(
        left: 0,
        right: 0,
        top: 0,
        bottom: -92,
        child: ProgressiveBlur(
          direction: AxisDirection.down,
          maxSigma: 18 * eased,
          tint: c.bg,
          tintOpacity: (c.isDark ? 0.86 : 0.88) * eased,
        ),
      );
    }

    if (pos != null) {
      return AnimatedBuilder(
        animation: pos,
        builder: (ctx, _) {
          final pixels = pos.hasPixels ? pos.pixels : 0.0;
          final t = (pixels / 36.0).clamp(0.0, 1.0);
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              buildBlur(t),
              Padding(
                padding: EdgeInsets.fromLTRB(pad, top + Space.sm, pad, Space.sm),
                child: TopBarScrollProgress(
                  progress: t,
                  child: builder(ctx, t),
                ),
              ),
            ],
          );
        },
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(end: fallbackProgress),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (ctx, t, _) => Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          buildBlur(t),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, top + Space.sm, pad, Space.sm),
            child: TopBarScrollProgress(
              progress: t,
              child: builder(ctx, t),
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(_PinnedBarDelegate old) => true;
}

/// Coordena o título grande do corpo com o título compacto da `PinnedCupertinoBar`:
/// conforme a tela rola, o título grande desaparece antes de encostar na barra
/// superior e o título da top bar surge no lugar, sem sobreposição.
class CollapsingTitleScope extends StatefulWidget {
  final Widget child;
  const CollapsingTitleScope({super.key, required this.child});

  static ValueListenable<double>? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_CollapsingTitleInherited>()
      ?.offset;

  @override
  State<CollapsingTitleScope> createState() => _CollapsingTitleScopeState();
}

class _CollapsingTitleScopeState extends State<CollapsingTitleScope> {
  final _offset = ValueNotifier<double>(0);

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _CollapsingTitleInherited(
      offset: _offset,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
            final px = n.metrics.pixels;
            if ((px - _offset.value).abs() > 0.25) {
              _offset.value = px;
            }
          }
          return false;
        },
        child: widget.child,
      ),
    );
  }
}

class _CollapsingTitleInherited extends InheritedWidget {
  final ValueListenable<double> offset;
  const _CollapsingTitleInherited({
    required this.offset,
    required super.child,
  });
  @override
  bool updateShouldNotify(_CollapsingTitleInherited old) =>
      old.offset != offset;
}

/// Título compacto na `PinnedCupertinoBar` que só aparece quando o `LargeTitle`
/// já sumiu da tela.
class BarTitle extends StatelessWidget {
  final String text;
  final double? progress;
  const BarTitle(this.text, {super.key, this.progress});

  static const double threshold = 20.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final listenable = CollapsingTitleScope.of(context);
    Widget content(bool visible) => AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      opacity: visible ? 1.0 : 0.0,
      child: Text(
        text,
        style: T.bodyStrong.copyWith(color: c.text),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    if (listenable == null) {
      return content((progress ?? 0) > 0.35);
    }
    return ValueListenableBuilder<double>(
      valueListenable: listenable,
      builder: (_, offset, _) => content(offset >= threshold),
    );
  }
}

/// Título grande no topo do corpo que desaparece suavemente ao rolar antes
/// de cruzar com a `PinnedCupertinoBar`.
class LargeTitle extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const LargeTitle(this.text, {super.key, this.style});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final resolved = (style ?? T.pageTitle).copyWith(color: c.text);
    final listenable = CollapsingTitleScope.of(context);
    if (listenable == null) {
      return Text(text, style: resolved);
    }
    return ValueListenableBuilder<double>(
      valueListenable: listenable,
      builder: (_, offset, child) {
        final fade = (1.0 - ((offset - 2.0) / (BarTitle.threshold - 2.0)))
            .clamp(0.0, 1.0);
        return Opacity(opacity: fade, child: child);
      },
      child: Text(text, style: resolved),
    );
  }
}

// ── Estado vazio ────────────────────────────────────────────

/// Estado vazio padronizado, com ícone em destaque tonal, texto limpo e botão
/// de ação principal.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? action;
  final VoidCallback? onAction;
  final Color? bg;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.onAction,
    this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (badgeBg, badgeFg) = softActionTone(
      c.palette.primary[500],
      isDark: c.isDark,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: Space.xl,
      ),
      decoration: ShapeDecoration(
        color: bg ?? c.card,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(Space.radiusCard),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: badgeBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: badgeFg, size: 24),
          ),
          const SizedBox(height: Space.base),
          Text(
            title,
            style: T.headline.copyWith(color: c.text),
            textAlign: TextAlign.center,
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text(
                message!,
                style: T.small.copyWith(color: c.textSecondary, height: 1.4),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: Space.lg),
            PillButton(
              action!,
              icon: LucideIcons.plus,
              onTap: onAction,
              expand: false,
              height: 46,
            ),
          ],
        ],
      ),
    );
  }
}

// ── Diálogos e sheets (Cupertino moderno) ───────────────────

Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  required String action,
  bool destructive = true,
}) async {
  final r = await _showEdgeSheet<bool>(
    context,
    maxWidth: 520,
    builder: (ctx) {
      final c = ctx.c;
      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 4, Space.gutter, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: T.headline.copyWith(
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: Space.sm),
              Text(
                message,
                style: T.label.copyWith(
                  color: c.textSecondary,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
            const SizedBox(height: Space.lg),
            Row(
              children: [
                Expanded(
                  child: PillButton(
                    'Cancelar',
                    kind: BtnKind.ghost,
                    background: c.isDark ? c.cardAlt : c.surfaceLow,
                    foreground: c.text,
                    height: 52,
                    onTap: () => Navigator.pop(ctx, false),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: PillButton(
                    action,
                    kind: destructive ? BtnKind.danger : BtnKind.primary,
                    height: 52,
                    onTap: () => Navigator.pop(ctx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  return r ?? false;
}

class SheetAction<V> {
  final String label;
  final V value;
  final bool destructive;
  final IconData? icon;
  const SheetAction(
    this.label,
    this.value, {
    this.destructive = false,
    this.icon,
  });
}

/// Modal compacto: colado na base em celulares e card flutuante centralizado em tablets.
Future<V?> _showEdgeSheet<V>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 640,
  Color? color,
}) {
  return Navigator.of(
    context,
    rootNavigator: true,
  ).push<V>(
    _EdgeSheetRoute<V>(
      builder: (ctx) {
        final c = ctx.c;
        final mq = MediaQuery.of(ctx);
        final wide = mq.size.width >= Breakpoints.tablet;
        final surface = color ?? c.card;

        if (wide) {
          return Center(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                Space.xl,
                Space.xl + mq.padding.top,
                Space.xl,
                Space.xl + mq.viewInsets.bottom + mq.padding.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.min(maxWidth, 580),
                  maxHeight: mq.size.height * 0.86,
                ),
                child: Container(
                  decoration: ShapeDecoration(
                    color: surface,
                    shadows: [
                      BoxShadow(
                        color: Palette.neutral950.withValues(
                          alpha: c.isDark ? 0.56 : 0.18,
                        ),
                        blurRadius: 36,
                        offset: const Offset(0, 16),
                      ),
                    ],
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(28),
                      side: BorderSide(
                        color: c.border.withValues(alpha: 0.35),
                        width: 0.75,
                      ),
                    ),
                  ),
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: Space.base),
                        Flexible(child: builder(ctx)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: mq.size.height * 0.92,
            ),
            child: ClipRSuperellipse(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: ColoredBox(
                color: surface,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: mq.viewInsets.bottom + mq.padding.bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragEnd: (d) {
                          if ((d.primaryVelocity ?? 0) > 360) {
                            Navigator.of(ctx).maybePop();
                          }
                        },
                        child: SizedBox(
                          height: 28,
                          width: double.infinity,
                          child: Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: ShapeDecoration(
                                color: c.borderStrong,
                                shape: RoundedSuperellipseBorder(
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Flexible(child: builder(ctx)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _EdgeSheetRoute<V> extends PopupRoute<V> {
  final WidgetBuilder builder;
  _EdgeSheetRoute({required this.builder});

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Fechar';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 380);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: builder(context),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curve = CurvedAnimation(
      parent: animation,
      curve: easeOutExpo,
      reverseCurve: Curves.easeInCubic,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).maybePop(),
            child: AnimatedBuilder(
              animation: curve,
              builder: (_, _) {
                final t = curve.value.clamp(0.0, 1.0);
                final scrim = ColoredBox(
                  color: const Color(0xFF000000).withValues(alpha: 0.48 * t),
                );
                // Na web ou no modo economia/low-RAM, o véu escuro evita blur
                // em tela cheia e mantém 60fps constantes.
                final perf = context.perfRead;
                if (kIsWeb || !perf.allowBlur) return scrim;
                final sigma = 6.0 * perf.glassSigmaFactor * t;
                if (sigma < 0.3) return scrim;
                return BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: sigma,
                    sigmaY: sigma,
                    tileMode: TileMode.clamp,
                  ),
                  child: scrim,
                );
              },
            ),
          ),
        ),
        RepaintBoundary(
          child: MediaQuery.sizeOf(context).width >= Breakpoints.tablet
              ? FadeTransition(
                  opacity: curve,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1.0).animate(curve),
                    child: child,
                  ),
                )
              : SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 1),
                    end: Offset.zero,
                  ).animate(curve),
                  child: child,
                ),
        ),
      ],
    );
  }
}

/// Action sheet compacto colado nas bordas laterais e na base.
Future<V?> actionSheet<V>(
  BuildContext context, {
  String? title,
  String? message,
  required List<SheetAction<V>> actions,
}) {
  return _showEdgeSheet<V>(
    context,
    maxWidth: 520,
    builder: (ctx) {
      final c = ctx.c;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 4, Space.gutter, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null || message != null) ...[
              if (title != null)
                Text(
                  title,
                  style: T.headline.copyWith(
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              if (message != null) ...[
                const SizedBox(height: Space.xs),
                Text(
                  message,
                  style: T.label.copyWith(
                    color: c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
              const SizedBox(height: Space.md),
            ],
            for (final a in actions)
              _FloatingSheetRow(
                action: a,
                onTap: () => Navigator.pop(ctx, a.value),
              ),
            const SizedBox(height: Space.base),
            Pressable(
              onTap: () => Navigator.pop(ctx),
              child: Container(
                height: 52,
                width: double.infinity,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: c.isDark ? c.cardAlt : c.text,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                ),
                child: Text(
                  'Fechar',
                  style: T.bodyStrong.copyWith(
                    color: c.isDark ? c.text : Palette.neutral0,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _FloatingSheetRow<V> extends StatelessWidget {
  final SheetAction<V> action;
  final VoidCallback onTap;
  const _FloatingSheetRow({required this.action, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = action.destructive ? c.negative : c.text;
    final iconColor = action.destructive ? c.negative : c.text;
    return Pressable(
      scale: 0.98,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        child: Row(
          children: [
            if (action.icon != null) ...[
              Icon(action.icon, size: 20, color: iconColor),
              const SizedBox(width: Space.base),
            ],
            Expanded(
              child: Text(
                action.label,
                style: T.body.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal compacto colado nas bordas laterais e na base para seletores curtos.
Future<V?> showSheet<V>(
  BuildContext context, {
  required Widget Function(BuildContext) builder,
  bool edgeToEdge = true,
  Color? color,
}) {
  return _showEdgeSheet<V>(
    context,
    maxWidth: edgeToEdge ? 640 : 520,
    color: color,
    builder: builder,
  );
}

void toast(
  BuildContext context,
  String message, {
  IconData icon = LucideIcons.check,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  final c = context.c;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _Toast(
      message: message,
      icon: icon,
      colors: c,
      onDone: () => entry.remove(),
    ),
  );
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  final String message;
  final IconData icon;
  final AppColors colors;
  final VoidCallback onDone;
  const _Toast({
    required this.message,
    required this.icon,
    required this.colors,
    required this.onDone,
  });
  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void initState() {
    super.initState();
    _a.forward();
    Future.delayed(const Duration(milliseconds: 2200), () async {
      if (!mounted) return;
      await _a.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    return Positioned(
      left: 20,
      right: 20,
      top: MediaQuery.of(context).padding.top + 8,
      child: FadeTransition(
        opacity: _a,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, -0.4),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: _a, curve: Curves.easeOutCubic)),
          child: Semantics(
            liveRegion: true,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: ShapeDecoration(
                  color: c.isDark ? c.surfaceHigh : c.text,
                  shadows: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    ),
                  ],
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.icon,
                      size: 18,
                      color: ensureContrast(
                        c.accent,
                        [c.isDark ? c.surfaceHigh : c.text],
                        4.5,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.message,
                        style: T.label.copyWith(
                          color: Palette.neutral0,
                          decoration: TextDecoration.none,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cabeçalho de seção dentro de listas (sem CAIXA ALTA).
class SectionHeader extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionHeader(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Space.base,
      Space.lg,
      Space.base,
      Space.sm,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: T.bodyMedium.copyWith(color: context.c.textSecondary),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: Space.sm),
          trailing!,
        ],
      ],
    ),
  );
}

double clamp01(double v) => math.max(0, math.min(1, v));

// ── Responsivo ──────────────────────────────────────────────

class Breakpoints {
  static const tablet = 600.0;
  static const desktop = 900.0;
}

/// Padding horizontal que centraliza o conteúdo em telas largas,
/// descontando a largura da barra lateral quando exibida em tablets.
double sidePadding(BuildContext context, {double maxWidth = 760}) {
  final w = MediaQuery.sizeOf(context).width;
  final railW = RailInsetScope.of(context);
  final contentW = math.max(0.0, w - railW);
  return math.max(Space.gutter, (contentW - maxWidth) / 2);
}

bool isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= Breakpoints.tablet;

// ── Lista agrupada (Figma 460:2951) ─────────────────────────

/// Um cartão único com linhas de 40px, ícone circular, nome à esquerda e valor
/// ou seta à direita. Sem divisórias: o respiro de 20px separa as linhas.
class ListGroup extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final List<Widget> children;
  final double gap;
  final Color? bg;
  const ListGroup({
    super.key,
    this.title,
    this.trailing,
    required this.children,
    this.gap = 20,
    this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) SectionHeader(title!, trailing: trailing),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: ShapeDecoration(
            color: bg ?? c.card,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(28),
            ),
          ),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: gap),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Versão lazy (`SliverList.builder`) de [ListGroup] para listas longas
/// (como Extrato e Busca): constrói apenas as linhas visíveis na tela mantendo
/// o mesmo cartão arredondado de 28px e espaçamento entre itens.
class SliverListGroup extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double gap;
  final Color? bg;
  const SliverListGroup({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.gap = 20,
    this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fill = bg ?? c.card;
    return SliverList.builder(
      itemCount: itemCount,
      itemBuilder: (ctx, i) {
        final isFirst = i == 0;
        final isLast = i == itemCount - 1;
        final radius = BorderRadius.vertical(
          top: isFirst ? const Radius.circular(28) : Radius.zero,
          bottom: isLast ? const Radius.circular(28) : Radius.zero,
        );
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: fill,
            shape: RoundedSuperellipseBorder(borderRadius: radius),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              isFirst ? 16 : 0,
              16,
              isLast ? 16 : gap,
            ),
            child: itemBuilder(ctx, i),
          ),
        );
      },
    );
  }
}

class ListRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? value;
  final Color? titleColor;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool arrow;
  final bool strong;
  const ListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.value,
    this.titleColor,
    this.valueColor,
    this.trailing,
    this.onTap,
    this.arrow = false,
    this.strong = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final iconless = leading == null;
    final row = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: onTap != null ? 44 : 40,
        minWidth: double.infinity,
      ),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: (strong
                          ? T.bodyStrong
                          : (iconless ? T.bodyMedium : T.body))
                      .copyWith(color: titleColor ?? c.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: T.small.copyWith(color: c.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 148),
              child: Text(
                value!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: (strong ? T.bodyStrong : T.bodyMedium).copyWith(
                  color: valueColor ?? c.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          if (arrow) ...[
            const SizedBox(width: 10),
            Icon(LucideIcons.arrowUpRight, size: 21, color: c.textSecondary),
          ],
        ],
      ),
    );
    return onTap == null
        ? row
        : Pressable(scale: 0.985, onTap: onTap, child: row);
  }
}

/// Ação rápida: círculo com o ícone dentro e o nome embaixo. A principal vem
/// preenchida (cor de destaque); as demais em cinza neutro; destrutiva em vermelho suave.
class CircleAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final bool danger;
  final double size;
  const CircleAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.danger = false,
    this.size = 64,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fill = danger
        ? c.negativeSoft
        : (primary ? c.primary : c.cardAlt);
    final fg = danger
        ? c.negative
        : (primary ? c.onPrimary : c.text);
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      scale: 0.94,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
            child: Icon(icon, size: size * 0.40, color: fg),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: T.small.copyWith(
              color: danger ? c.negative : c.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ── Sheet estilo iOS: a página de trás recua, encolhe e escurece ─────

/// Progresso (0–1) do sheet aberto; a página de trás reage a ele.
final sheetProgress = ValueNotifier<double>(0);
final List<_IosSheetRoute<dynamic>> _iosSheetStack = [];

void _syncIosSheetProgress() {
  var maxP = 0.0;
  for (final r in _iosSheetStack) {
    final v = (r.animation?.value ?? 0.0) * (1.0 - r._dragFraction);
    if (v > maxP) maxP = v;
  }
  sheetProgress.value = Curves.easeOutCubic.transform(maxP.clamp(0.0, 1.0));
}

/// Envolve a página que fica por trás dos sheets. No iOS a página vira um
/// cartão menor e escuro atrás do sheet; aqui ela encolhe até 93% (ancorada no
/// topo), ganha cantos arredondados e é coberta por um véu preto.
///
/// Otimização (Web/CanvasKit e Mobile):
/// - Mantém a árvore de widgets sempre com a mesma estrutura (nunca desmonta
///   nem remonta [child] quando `p` sai de 0).
/// - Envolve [child] num [RepaintBoundary] fixo para transformar uma textura
///   já rasterizada na GPU.
/// - Usa raio de recorte fixo (20px) ativado apenas quando `p > 0.001`,
///   evitando recompilar o path do clip em todos os frames.
class SheetScaler extends StatelessWidget {
  final Widget child;
  const SheetScaler({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final cachedChild = RepaintBoundary(child: child);
    final top = MediaQuery.paddingOf(context).top;
    return ValueListenableBuilder<double>(
      valueListenable: sheetProgress,
      child: cachedChild,
      builder: (ctx, p, ch) {
        final active = p > 0.001;
        final scale = active ? 1.0 - 0.065 * p : 1.0;
        final dy = active ? (top * 0.72 + 10) * p : 0.0;
        final matrix = Matrix4.identity()
          ..setTranslationRaw(0.0, dy, 0.0)
          ..scaleByDouble(scale, scale, 1.0, 1.0);
        return ColoredBox(
          color: active ? const Color(0xFF000000) : const Color(0x00000000),
          child: Transform(
            transform: matrix,
            alignment: Alignment.topCenter,
            child: ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(20)),
              clipBehavior: active ? Clip.antiAlias : Clip.none,
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  ch!,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: active
                          ? ColoredBox(
                              color: const Color(
                                0xFF000000,
                              ).withValues(alpha: 0.52 * p),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Sheet quase em tela cheia (começa logo abaixo da barra de status). Os botões
/// de ação ficam fixos no rodapé quando o conteúdo usa [SheetBody].
Future<R?> showIosSheet<R>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return Navigator.of(
    context,
    rootNavigator: true,
  ).push<R>(_IosSheetRoute<R>(builder));
}

class _IosSheetRoute<R> extends PopupRoute<R> {
  _IosSheetRoute(this.builder);
  final WidgetBuilder builder;
  double _dragFraction = 0.0;

  void _setDragFraction(double f) {
    final clamped = f.clamp(0.0, 1.0);
    if (clamped == _dragFraction) return;
    _dragFraction = clamped;
    _syncIosSheetProgress();
  }

  void _completeDismissFromDrag() {
    // Zera o controller antes do pop para não tocar outra transição por cima
    // do sheet que já terminou de descer com o dedo.
    controller?.value = 0.0;
    navigator?.pop();
  }

  @override
  Color? get barrierColor => const Color(0x01000000);
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'Fechar';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 440);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);

  @override
  void install() {
    super.install();
    _iosSheetStack.add(this);
    animation!.addListener(_syncIosSheetProgress);
  }

  @override
  void dispose() {
    animation?.removeListener(_syncIosSheetProgress);
    _iosSheetStack.remove(this);
    _syncIosSheetProgress();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final mq = MediaQuery.of(context);
    final top = mq.padding.top + 14;
    final sheetHeight = math.max(240.0, mq.size.height - top);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _IosSheetFrame(
            height: sheetHeight,
            viewInsetBottom: mq.viewInsets.bottom,
            onDragFraction: _setDragFraction,
            onDismissed: _completeDismissFromDrag,
            child: builder(context),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curve = CurvedAnimation(
      parent: animation,
      curve: easeOutExpo,
      reverseCurve: Curves.easeInCubic,
    );
    final secCurve = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return RepaintBoundary(
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(curve),
        child: AnimatedBuilder(
          animation: secCurve,
          child: child,
          builder: (_, sheetChild) {
            final s = secCurve.value.clamp(0.0, 1.0);
            if (s < 0.001) return sheetChild!;
            final mq = MediaQuery.of(context);
            final top = mq.padding.top + 14;
            final sheetHeight = math.max(240.0, mq.size.height - top);
            final c = context.c;
            final dimAlpha = (c.isDark ? 0.56 : 0.36) * s;
            final scale = 1.0 - 0.055 * s;
            final dy = -12.0 * s;
            final matrix = Matrix4.identity()
              ..setTranslationRaw(0.0, dy, 0.0)
              ..scaleByDouble(scale, scale, 1.0, 1.0);
            return Transform(
              transform: matrix,
              alignment: Alignment.topCenter,
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  sheetChild!,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: ClipRSuperellipse(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                            child: SizedBox(
                              width: double.infinity,
                              height: sheetHeight,
                              child: ColoredBox(
                                color: const Color(
                                  0xFF000000,
                                ).withValues(alpha: dimAlpha),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _IosSheetDragScope extends InheritedWidget {
  final void Function(double deltaY) onDragUpdate;
  final void Function(double velocityY) onDragEnd;
  final bool Function() isDragging;
  const _IosSheetDragScope({
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.isDragging,
    required super.child,
  });

  static _IosSheetDragScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_IosSheetDragScope>();

  @override
  bool updateShouldNotify(_IosSheetDragScope old) => false;
}

class _IosSheetFrame extends StatefulWidget {
  final double height;
  final double viewInsetBottom;
  final ValueChanged<double> onDragFraction;
  final VoidCallback onDismissed;
  final Widget child;
  const _IosSheetFrame({
    required this.height,
    required this.viewInsetBottom,
    required this.onDragFraction,
    required this.onDismissed,
    required this.child,
  });

  @override
  State<_IosSheetFrame> createState() => _IosSheetFrameState();
}

class _IosSheetFrameState extends State<_IosSheetFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _snap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  double _offset = 0;
  double _snapFrom = 0;
  double _snapTo = 0;
  bool _dragging = false;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _snap.addListener(() {
      final t = Curves.easeOutCubic.transform(_snap.value);
      final next = _snapFrom + (_snapTo - _snapFrom) * t;
      setState(() => _offset = next);
      widget.onDragFraction(next / widget.height);
    });
  }

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  void _updateDrag(double dy) {
    if (_dismissing) return;
    if (_snap.isAnimating) _snap.stop();
    _dragging = true;
    final next = (_offset + dy).clamp(0.0, widget.height);
    if (next == _offset) return;
    setState(() => _offset = next);
    widget.onDragFraction(next / widget.height);
  }

  void _endDrag(double velocityY) {
    if (_dismissing || !_dragging) return;
    _dragging = false;
    final shouldClose = _offset > widget.height * 0.24 || velocityY > 520;
    _snapFrom = _offset;
    if (shouldClose) {
      _dismissing = true;
      _snapTo = widget.height;
      final remaining = ((widget.height - _offset) / widget.height).clamp(
        0.15,
        1.0,
      );
      _snap.duration = Duration(milliseconds: (220 * remaining).round());
      _snap.forward(from: 0).then((_) {
        if (mounted) widget.onDismissed();
      });
    } else {
      _snapTo = 0;
      _snap.duration = const Duration(milliseconds: 260);
      _snap.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Transform.translate(
      offset: Offset(0, _offset),
      child: SizedBox(
        width: double.infinity,
        height: widget.height,
        child: ClipRSuperellipse(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: ColoredBox(
            color: c.card,
            child: Padding(
              padding: EdgeInsets.only(bottom: widget.viewInsetBottom),
              child: _IosSheetDragScope(
                onDragUpdate: _updateDrag,
                onDragEnd: _endDrag,
                isDragging: () => _dragging,
                child: Column(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: (d) => _updateDrag(d.delta.dy),
                      onVerticalDragEnd: (d) =>
                          _endDrag(d.primaryVelocity ?? 0),
                      onVerticalDragCancel: () => _endDrag(0),
                      child: SizedBox(
                        height: 28,
                        width: double.infinity,
                        child: Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: ShapeDecoration(
                              color: c.borderStrong,
                              shape: RoundedSuperellipseBorder(
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: widget.child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Corpo de sheet: cabeçalho fixo com fade ao rolar + conteúdo rolável + rodapé fixo.
/// Quando o scroll está no topo (ou não há o que rolar), arrastar para baixo
/// puxa o próprio sheet interativamente para fechar (estilo iOS nativo).
class SheetBody extends StatefulWidget {
  final Widget child;
  final Widget? header;
  final Widget? bottom;
  const SheetBody({super.key, required this.child, this.header, this.bottom});

  @override
  State<SheetBody> createState() => _SheetBodyState();
}

class _SheetBodyState extends State<SheetBody> {
  final _scroll = ScrollController();
  bool _capturing = false;
  double _lastVelocity = 0;
  Duration? _lastMoveTime;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Extrai automaticamente a primeira `Row` (título + botão fechar) quando
  /// [widget.child] é uma [Column], mantendo o cabeçalho fixo no topo do sheet.
  (Widget?, Widget) _splitHeader(Widget raw) {
    if (widget.header != null) return (widget.header, raw);
    if (raw is Column && raw.children.isNotEmpty && raw.children.first is Row) {
      final headerRow = raw.children.first;
      final rest = List<Widget>.from(raw.children.skip(1));
      if (rest.isNotEmpty &&
          rest.first is SizedBox &&
          (rest.first as SizedBox).child == null &&
          ((rest.first as SizedBox).height ?? 0) <= 20) {
        rest.removeAt(0);
      }
      return (
        headerRow,
        Column(
          key: raw.key,
          mainAxisAlignment: raw.mainAxisAlignment,
          mainAxisSize: raw.mainAxisSize,
          crossAxisAlignment: raw.crossAxisAlignment,
          textDirection: raw.textDirection,
          verticalDirection: raw.verticalDirection,
          textBaseline: raw.textBaseline,
          children: rest,
        ),
      );
    }
    return (null, raw);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final drag = _IosSheetDragScope.of(context);
    final (pinnedHeader, bodyChild) = _splitHeader(widget.child);

    return LayoutBuilder(
      builder: (context, constraints) {
        final tight = constraints.hasTightHeight;
        final hasBottom = widget.bottom != null;
        final scrollArea = Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            _capturing = false;
            _lastVelocity = 0;
            _lastMoveTime = null;
          },
          onPointerMove: (e) {
            if (drag == null) return;
            final dy = e.delta.dy;
            final atTop = !_scroll.hasClients || _scroll.offset <= 0.5;
            if (!_capturing) {
              if (atTop && dy > 0 && dy.abs() > e.delta.dx.abs()) {
                _capturing = true;
              } else {
                return;
              }
            }
            if (_scroll.hasClients && _scroll.offset != 0) {
              _scroll.jumpTo(0);
            }
            final dtMs = _lastMoveTime == null
                ? 16
                : math.max(1, (e.timeStamp - _lastMoveTime!).inMilliseconds);
            _lastVelocity = dy / (dtMs / 1000.0);
            _lastMoveTime = e.timeStamp;
            drag.onDragUpdate(dy);
          },
          onPointerUp: (_) {
            if (_capturing && drag != null) {
              _capturing = false;
              drag.onDragEnd(_lastVelocity);
            }
          },
          onPointerCancel: (_) {
            if (_capturing && drag != null) {
              _capturing = false;
              drag.onDragEnd(0);
            }
          },
          child: Stack(
            children: [
              SingleChildScrollView(
                controller: _scroll,
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  Space.gutter,
                  pinnedHeader != null ? 58 : 8,
                  Space.gutter,
                  hasBottom ? 96 : 24,
                ),
                child: bodyChild,
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: pinnedHeader != null ? 76 : 48,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _scroll,
                    builder: (_, _) {
                      final px = _scroll.hasClients ? _scroll.offset : 0.0;
                      final t = (px / 24.0).clamp(0.0, 1.0);
                      if (t <= 0.005) return const SizedBox.shrink();
                      final eased = Curves.easeOutCubic.transform(t);
                      final baseTint = c.isDark ? 0.88 : 0.90;
                      return ProgressiveBlur(
                        direction: AxisDirection.down,
                        maxSigma: 18 * eased,
                        tint: c.card,
                        tintOpacity: baseTint * eased,
                      );
                    },
                  ),
                ),
              ),
              if (pinnedHeader != null)
                Positioned(
                  left: Space.gutter,
                  right: Space.gutter,
                  top: 4,
                  child: pinnedHeader,
                ),
              if (hasBottom) ...[
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 96,
                  child: IgnorePointer(
                    child: ProgressiveBlur(
                      direction: AxisDirection.up,
                      maxSigma: 18,
                      tint: c.card,
                      tintOpacity: c.isDark ? 0.90 : 0.92,
                    ),
                  ),
                ),
                Positioned(
                  left: Space.gutter,
                  right: Space.gutter,
                  bottom: 16,
                  child: SafeArea(top: false, child: widget.bottom!),
                ),
              ] else
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 52,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _scroll,
                      builder: (_, _) {
                        if (!_scroll.hasClients ||
                            !_scroll.position.hasContentDimensions) {
                          return const SizedBox.shrink();
                        }
                        final rem =
                            _scroll.position.maxScrollExtent - _scroll.offset;
                        final t = (rem / 24.0).clamp(0.0, 1.0);
                        if (t <= 0.005) return const SizedBox.shrink();
                        final eased = Curves.easeOutCubic.transform(t);
                        final baseTint = c.isDark ? 0.88 : 0.90;
                        return ProgressiveBlur(
                          direction: AxisDirection.up,
                          maxSigma: 18 * eased,
                          tint: c.card,
                          tintOpacity: baseTint * eased,
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        );

        return Column(
          mainAxisSize: tight ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (tight)
              Expanded(child: scrollArea)
            else
              Flexible(fit: FlexFit.loose, child: scrollArea),
          ],
        );
      },
    );
  }
}

/// Anel circular de progresso reutilizado em Caixinhas e no detalhe de Categoria.
class ProgressRing extends StatelessWidget {
  final double size;
  final double stroke;
  final double fraction;
  final Color color;
  final Color track;
  final Widget child;
  const ProgressRing({
    super.key,
    required this.size,
    required this.stroke,
    required this.fraction,
    required this.color,
    required this.track,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          fraction: fraction.clamp(0.0, 1.0),
          color: color,
          track: track,
          stroke: stroke,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color color;
  final Color track;
  final double stroke;
  _RingPainter({
    required this.fraction,
    required this.color,
    required this.track,
    required this.stroke,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - stroke) / 2;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, trackPaint);

    if (fraction > 0) {
      final progPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        progPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}
