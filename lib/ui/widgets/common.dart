import 'dart:convert';
import 'dart:typed_data';
import 'glass.dart';
import 'optical_glass.dart';
export 'glass.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

/// ---------------------------------------------------------------- motion

class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = 0,
    this.offset = 14,
    this.duration = Motion.slow,
  });

  final Widget child;
  final int delay;
  final double offset;
  final Duration duration;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _curve = CurvedAnimation(parent: _controller, curve: Motion.gentle);

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Respect the platform "reduce motion" setting: entrance animations are a
    // nicety, never a reason for content to look missing.
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        final t = _curve.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, widget.offset * (1 - t)), child: child),
        );
      },
      child: widget.child,
    );
  }
}

class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.975,
    this.borderRadius = Radii.card,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final double borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final quiet = MediaQuery.disableAnimationsOf(context);
    if (widget.onTap == null && widget.onLongPress == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (!quiet) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _pressed && !quiet ? widget.scale : 1,
        duration: quiet ? Duration.zero : Duration(milliseconds: _pressed ? 80 : 175),
        curve: _pressed ? Curves.easeOut : const Cubic(.2,.85,.32,1.2),
        child: widget.child,
      ),
    );
  }
}

/// --------------------------------------------------------------- surfaces

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.x5),
    this.radius = Radii.card,
    this.color,
    this.elevated = false,
    this.onTap,
    this.border,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final bool elevated;
  final VoidCallback? onTap;
  final Border? border;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final content = Container(
      decoration: cardDecoration(c, radius: radius, elevated: elevated, color: color, border: border),
      padding: padding,
      child: child,
    );
    if (onTap == null) return content;
    return Pressable(onTap: onTap, borderRadius: radius, child: content);
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.x3, top: Gap.x2),
      child: Row(
        children: <Widget>[
          Text(text, style: context.text.labelSmall?.copyWith(color: c.inkTertiary, letterSpacing: 1.4)),
          const SizedBox(width: Gap.x3),
          Expanded(child: Container(height: 1, color: c.line)),
          if (trailing != null) ...<Widget>[const SizedBox(width: Gap.x3), trailing!],
        ],
      ),
    );
  }
}

/// ---------------------------------------------------------------- buttons

class PillButton extends StatelessWidget {
  const PillButton(
    this.label, {
    super.key,
    this.icon,
    this.onTap,
    this.variant = PillVariant.tonal,
    this.dense = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final PillVariant variant;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (Color bg, Color fg, Border? border) = switch (variant) {
      PillVariant.solid => (c.ink, c.canvas, null),
      PillVariant.accent => (c.accent, c.accentInk, null),
      PillVariant.tonal => (c.surface, c.ink, Border.all(color: c.line)),
      PillVariant.ghost => (Colors.transparent, c.inkSecondary, Border.all(color: c.line)),
    };
    return Pressable(
      onTap: onTap,
      borderRadius: Radii.chip,
      scale: 0.96,
      child: Container(
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.chip), border: border),
        padding: EdgeInsets.symmetric(horizontal: dense ? Gap.x3 : Gap.x4, vertical: dense ? 7 : 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: dense ? 14 : 16, color: fg),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: (dense ? context.text.labelMedium : context.text.labelLarge)
                  ?.copyWith(color: fg, letterSpacing: 0.2),
            ),
          ],
        ),
      ),
    );
  }
}

enum PillVariant { solid, accent, tonal, ghost }

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 38,
    this.background,
    this.color,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? background;
  final Color? color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final primary = icon == Icons.add_rounded;
    final glyph = Icon(icon, size: size * (primary ? .59 : .5),
        color: color ?? (primary ? c.accentInk : c.ink));
    final core = SizedBox(
      width: size,
      height: size,
      child: Center(child: glyph),
    );
    final passive=GlassPanel(circle:true,shadow:false,child:core);
    final refract=icon==Icons.settings_outlined || icon==Icons.document_scanner_outlined || icon==Icons.sync_rounded;
    final button = Pressable(
      onTap: onTap,
      borderRadius: size,
      scale: 0.92,
      child: background == null
          ? primary
            ? DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle,
                gradient: LinearGradient(begin: Alignment.topLeft,end: Alignment.bottomRight,
                  colors: [Color.lerp(c.accent,Colors.white,.19)!, c.accent]),
                border: Border.all(color: c.accentInk.withValues(alpha:.4)),
                boxShadow: [BoxShadow(color:c.accent.withValues(alpha:.24),blurRadius:9,offset:const Offset(0,4))]),
                child:core)
            : refract?OpticalGlass(dark:context.isDark,radius:size/2,fallback:passive,child:core):passive
          : Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: background,
                shape: BoxShape.circle,
                border: Border.all(color: c.line),
              ),
              child: Center(child: glyph),
            ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// ------------------------------------------------------------------ bits

class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key, this.color, this.background, this.icon});

  final String label;
  final Color? color;
  final Color? background;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = color ?? c.inkSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background ?? fg.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Radii.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[Icon(icon, size: 11, color: fg), const SizedBox(width: 4)],
          Text(label, style: context.text.labelMedium?.copyWith(color: fg, fontSize: 11.5, height: 1.2)),
        ],
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.name,
    this.seed = 0,
    this.size = 40,
    this.isMe = false,
  });

  final String name;
  final int seed;
  final double size;
  final bool isMe;

  static const List<List<Color>> _gradients = <List<Color>>[
    <Color>[Color(0xFF8FA5C4), Color(0xFF5D7BA3)],
    <Color>[Color(0xFFC79A80), Color(0xFFA96E52)],
    <Color>[Color(0xFF9DB39C), Color(0xFF6E8B72)],
    <Color>[Color(0xFFB9A388), Color(0xFF8E7659)],
    <Color>[Color(0xFFB29BB8), Color(0xFF83688C)],
    <Color>[Color(0xFF8EB0B6), Color(0xFF5D868E)],
    <Color>[Color(0xFFC99A9A), Color(0xFF9E6C6C)],
  ];

  @override
  Widget build(BuildContext context) {
    final gradient = _gradients[(seed + (isMe ? 2 : 0)) % _gradients.length];
    final initial = name.isEmpty ? '时' : name.substring(0, 1);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Text(
        initial,
        style: context.text.titleMedium?.copyWith(
          color: Colors.white,
          fontSize: size * 0.38,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.auto_awesome_outlined,
    this.action,
  });

  final String title;
  final String? message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.x12, horizontal: Gap.x6),
      child: Column(
        children: <Widget>[
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: c.surfaceSunken, shape: BoxShape.circle),
            child: Icon(icon, size: 24, color: c.inkTertiary),
          ),
          const SizedBox(height: Gap.x4),
          Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...<Widget>[
            const SizedBox(height: Gap.x2),
            Text(
              message!,
              style: context.text.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          if (action != null) ...<Widget>[const SizedBox(height: Gap.x5), action!],
        ],
      ),
    );
  }
}

/// ------------------------------------------------------------------ image

class AppImage extends StatelessWidget {
  const AppImage(this.source, {super.key, this.fit = BoxFit.cover, this.radius = 14});

  final String source;
  final BoxFit fit;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final placeholder = Container(
      color: c.surfaceSunken,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: c.inkTertiary, size: 20),
    );
    Widget image;
    if (source.startsWith('data:image')) {
      try {
        final bytes = base64Decode(source.split(',').last);
        image = Image.memory(Uint8List.fromList(bytes), fit: fit, gaplessPlayback: true);
      } catch (_) {
        image = placeholder;
      }
    } else {
      image = placeholder;
    }
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: image);
  }
}

/// ------------------------------------------------------------------ sheet

Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  double maxWidth = 560,
  double heightFactor = 0.86,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(duration: Motion.base,reverseDuration:Motion.fast),
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x66111010),
    builder: (sheetContext) {
      final media = MediaQuery.of(sheetContext);
      final bottom = media.viewInsets.bottom;
      // 面板永远给页面留出上方一截：即使内容再长，也能看见自己是从哪一层点开的。
      final available = media.size.height - bottom - media.padding.top - 8;
      final cap = heightFactor.clamp(0.4, 0.94);
      final maxHeight = available < media.size.height * cap
          ? available
          : media.size.height * cap;
      return Padding(
        padding: EdgeInsets.fromLTRB(8,0,8,bottom+6),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: maxHeight.clamp(0.0,media.size.height),
            ),
            child: GlassPanel(
              radius: Radii.sheet,
              strong: true,
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(sheetContext).bottom + Gap.x4,
                  ),
                  child: builder(sheetContext),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 38,
        height: 4,
        margin: const EdgeInsets.only(top: 10, bottom: 6),
        decoration: BoxDecoration(
          color: context.colors.lineStrong,
          borderRadius: BorderRadius.circular(99),
        ),
      ),
    );
  }
}

class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.subtitle, this.trailing, this.leading});

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.x5, Gap.x2, Gap.x4, Gap.x4),
      child: Row(
        children: <Widget>[
          if (leading != null) ...<Widget>[leading!, const SizedBox(width: Gap.x3)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: context.text.headlineSmall),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: context.text.bodySmall),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}


class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.height = 52,
    this.busy = false,
    this.color,
    this.textColor,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final double height;
  final bool busy;
  final Color? color;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bg = color ?? c.accent;
    final fg = textColor ?? c.accentInk;
    return Pressable(
      onTap: busy ? null : onTap,
      borderRadius: 16,
      scale: 0.985,
      child: Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color:fg.withValues(alpha:.26)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: onTap == null
                ? <Color>[bg.withValues(alpha: 0.45), bg.withValues(alpha: 0.42)]
                : <Color>[
                    Color.alphaBlend(Colors.white.withValues(alpha: 0.16), bg),
                    bg,
                    Color.alphaBlend(Colors.black.withValues(alpha: 0.06), bg),
                  ],
            stops: const <double>[0, 0.55, 1],
          ),
          boxShadow: onTap == null
              ? null
              : <BoxShadow>[
                  BoxShadow(
                    color: bg.withValues(alpha: 0.28),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: busy
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    Icon(icon, size: 18, color: fg),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: context.text.titleMedium?.copyWith(color: fg, fontSize: 15.5),
                  ),
                ],
              ),
      ),
    );
  }
}

class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 18, color: c.inkTertiary),
          const SizedBox(width: Gap.x3),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: context.text.titleMedium?.copyWith(fontSize: 14.5)),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: 2),
                Text(subtitle!, style: context.text.labelMedium?.copyWith(color: c.inkTertiary, fontSize: 11.5)),
              ],
            ],
          ),
        ),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

/// ---------------------------------------------------------------- moods

class Mood {
  const Mood(this.id, this.emoji, this.label, this.color);
  final String id;
  final String emoji;
  final String label;
  final Color color;
}

const List<Mood> kMoods = <Mood>[
  Mood('happy', '😄', '开心', Color(0xFFC98A3E)),
  Mood('calm', '😌', '平静', Color(0xFF6E8B72)),
  Mood('thinking', '🤔', '思考', Color(0xFF5D7BA3)),
  Mood('proud', '🌟', '满足', Color(0xFFB08A3E)),
  Mood('tired', '😮‍💨', '疲惫', Color(0xFF8C7A8E)),
  Mood('warm', '🤍', '温暖', Color(0xFFC07F6A)),
  Mood('nostalgic', '🍂', '怀念', Color(0xFFA8794F)),
  Mood('excited', '✨', '期待', Color(0xFFA57BB5)),
  Mood('relieved', '🫧', '轻松', Color(0xFF5F9AA0)),
  Mood('sad', '🌧', '低落', Color(0xFF6E7F99)),
];

Mood? moodById(String id) {
  for (final m in kMoods) {
    if (m.id == id) return m;
  }
  return null;
}
