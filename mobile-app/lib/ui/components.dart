import '../l10n/app_localizations.dart';

import 'package:material_ui/material_ui.dart';

Duration motionDuration(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

Route<void> bookingRoute(BuildContext context, Widget page) =>
    PageRouteBuilder<void>(
      transitionDuration: motionDuration(context, 230),
      reverseTransitionDuration: motionDuration(context, 230),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: AnimatedBuilder(
            animation: curved,
            builder: (_, child) => Transform.translate(
              offset: Offset(0, 14 * (1 - curved.value)),
              child: child,
            ),
            child: child,
          ),
        );
      },
    );

/// A minimum viewport height keeps actions low on tall devices, while the entire
/// form can scroll when the keyboard, large text, or a small screen needs room.
class ScreenBody extends StatelessWidget {
  const ScreenBody({
    super.key,
    required this.children,
    this.bottomPadding = 40,
    this.fillViewport = true,
    this.scrollController,
    this.scrollPhysics,
  });
  final List<Widget> children;
  final double bottomPadding;
  final bool fillViewport;
  final ScrollController? scrollController;
  final ScrollPhysics? scrollPhysics;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              controller: scrollController,
              physics: scrollPhysics,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(22, 16, 22, bottomPadding),
              child: !fillViewport
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    )
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 16 - bottomPadding)
                            .clamp(0, double.infinity),
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}

class ActionButton extends StatefulWidget {
  const ActionButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.busy = false,
    this.secondary = false,
  });
  final String text;
  final VoidCallback? onPressed;
  final bool busy;
  final bool secondary;
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Listener(
      onPointerDown: (_) {
        if (widget.onPressed != null && !widget.busy) {
          setState(() => pressed = true);
        }
      },
      onPointerUp: (_) => setState(() => pressed = false),
      onPointerCancel: (_) => setState(() => pressed = false),
      child: AnimatedScale(
        scale: pressed ? 0.98 : 1,
        duration: motionDuration(context, 100),
        child: SizedBox(
          height: 54,
          child: FilledButton(
            onPressed: widget.busy ? null : widget.onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: widget.secondary
                  ? colors.secondaryContainer
                  : colors.primary,
              foregroundColor: widget.secondary
                  ? colors.onSecondaryContainer
                  : colors.onPrimary,
              disabledBackgroundColor: widget.secondary
                  ? colors.secondaryContainer
                  : colors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: widget.busy
                ? Semantics(
                    label: context.tr('Загрузка'),
                    child: SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: widget.secondary
                            ? colors.onSecondaryContainer
                            : colors.onPrimary,
                      ),
                    ),
                  )
                : Text(widget.text),
          ),
        ),
      ),
    );
  }
}

class ErrorMessage extends StatelessWidget {
  const ErrorMessage(this.message, {super.key});
  final String? message;
  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(
            liveRegion: true,
            child: Text(
              context.tr(message!),
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 14,
              ),
            ),
          ),
        );
}

class FormHeading extends StatelessWidget {
  const FormHeading({
    super.key,
    required this.title,
    required this.subtitle,
    this.enabled = true,
  });
  final String title;
  final String subtitle;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          onPressed: enabled ? () => Navigator.of(context).pop() : null,
          style: TextButton.styleFrom(
            backgroundColor: theme.colorScheme.secondaryContainer,
            foregroundColor: theme.colorScheme.onSecondaryContainer,
            minimumSize: const Size(88, 44),
            padding: const EdgeInsets.symmetric(horizontal: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(context.tr('‹ Назад')),
        ),
        const SizedBox(height: 36),
        Text(
          'AITU / BOOKING',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSecondaryContainer,
          ),
        ),
        const SizedBox(height: 12),
        Text(title, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 15),
        Text(subtitle, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
