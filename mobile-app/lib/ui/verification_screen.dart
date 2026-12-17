import '../l10n/app_localizations.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../auth/auth_repository.dart';
import 'components.dart';
import 'home_screen.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({
    super.key,
    required this.repository,
    required this.email,
  });
  final AuthRepository repository;
  final String email;
  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;
  int _seconds = 30;
  bool _busy = false;
  bool _resending = false;
  String? _error;
  String? _resendError;

  @override
  void initState() {
    super.initState();
    _startCountdown();
    _focus.addListener(_refresh);
    _code.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _startCountdown() {
    _timer?.cancel();
    _seconds = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _seconds = (30 - timer.tick).clamp(0, 30));
      if (_seconds == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.removeListener(_refresh);
    _focus.removeListener(_refresh);
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy || _resending) return;
    if (_code.text.length != 6) {
      setState(() => _error = 'Введи шестизначный код');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await widget.repository.verifyEmail(
        email: widget.email,
        code: _code.text,
      );
      if (!mounted) return;
      TextInput.finishAutofillContext(shouldSave: false);
      enterHome(context, widget.repository, user);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Не удалось проверить код. Попробуй ещё раз.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_seconds > 0 || _busy || _resending) return;
    setState(() {
      _resending = true;
      _resendError = null;
    });
    try {
      await widget.repository.resendCode(email: widget.email);
      if (!mounted) return;
      setState(() {
        _startCountdown();
        _code.clear();
        _error = null;
      });
    } on AuthException catch (e) {
      if (mounted) setState(() => _resendError = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _resendError = 'Не удалось отправить код. Попробуй ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Widget _codeField(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final index =
        (_code.selection.isValid
                ? _code.selection.extentOffset
                : _code.text.length)
            .clamp(0, 5);
    return SizedBox(
      height: 61,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cell = (constraints.maxWidth - 45) / 6;
          return SizedBox(
            height: 61,
            child: Stack(
              children: [
                ExcludeSemantics(
                  child: Stack(
                    children: [
                      Row(
                        children: List.generate(
                          6,
                          (i) => Padding(
                            padding: EdgeInsets.only(right: i == 5 ? 0 : 9),
                            child: Container(
                              width: cell,
                              height: 61,
                              decoration: BoxDecoration(
                                color: colors.secondaryContainer,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                i < _code.text.length ? _code.text[i] : '',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: colors.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      AnimatedPositioned(
                        duration: motionDuration(context, 160),
                        curve: Curves.easeOut,
                        left: index * (cell + 9),
                        top: 0,
                        width: cell,
                        height: 61,
                        child: AnimatedOpacity(
                          duration: motionDuration(context, 120),
                          opacity: _focus.hasFocus ? 1 : 0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: colors.primary,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // The real field stays on top for native selection, paste and autofill.
                // Only its glyphs are transparent; semantics expose the actual code.
                Positioned.fill(
                  child: TextField(
                    key: const ValueKey('code'),
                    controller: _code,
                    focusNode: _focus,
                    enabled: !_busy && !_resending,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    autocorrect: false,
                    enableSuggestions: false,
                    showCursor: false,
                    style: const TextStyle(
                      color: Colors.transparent,
                      fontSize: 24,
                    ),
                    cursorColor: Colors.transparent,
                    decoration: InputDecoration(
                      labelText: context.tr('Код из письма'),
                      floatingLabelBehavior: FloatingLabelBehavior.never,
                      labelStyle: TextStyle(color: Colors.transparent),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _verify(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && !_resending,
    child: ScreenBody(
      children: [
        FormHeading(
          title: context.tr('Проверь почту'),
          subtitle: context.tr('Код для подтверждения регистрации'),
          enabled: !_busy && !_resending,
        ),
        const SizedBox(height: 7),
        Text(widget.email, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 55),
        Text(
          context.tr('Код из письма'),
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        _codeField(context),
        ErrorMessage(_error),
        const SizedBox(height: 14),
        TextButton(
          key: const ValueKey('resend'),
          onPressed: _seconds == 0 && !_busy && !_resending ? _resend : null,
          child: _resending
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  _seconds > 0
                      ? context.strings.resendIn(_seconds)
                      : context.tr('Отправить код повторно'),
                ),
        ),
        ErrorMessage(_resendError),
        const SizedBox(height: 32),
        const Spacer(),
        ActionButton(
          key: const ValueKey('verify'),
          text: context.tr('Подтвердить и войти'),
          busy: _busy,
          onPressed: _resending ? null : _verify,
        ),
        const SizedBox(height: 67),
      ],
    ),
  );
}
