import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../auth/auth_repository.dart';
import 'components.dart';
import 'home_screen.dart';
import 'verification_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.repository,
    required this.register,
  });
  final AuthRepository repository;
  final bool register;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final email = normalizeEmail(_email.text);
    _email.text = email;
    try {
      if (widget.register) {
        await widget.repository.register(
          name: _name.text.trim(),
          email: email,
          password: _password.text,
        );
        if (!mounted) return;
        _password.clear();
        TextInput.finishAutofillContext(shouldSave: false);
        await Navigator.of(context).push(
          bookingRoute(
            context,
            VerificationScreen(repository: widget.repository, email: email),
          ),
        );
      } else {
        final user = await widget.repository.login(
          email: email,
          password: _password.text,
        );
        if (!mounted) return;
        _password.clear();
        TextInput.finishAutofillContext(shouldSave: false);
        enterHome(context, widget.repository, user);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось выполнить запрос. Попробуй ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget field({
    required String label,
    required String hint,
    required String id,
    required TextEditingController controller,
    String? Function(String?)? validator,
    bool password = false,
    bool email = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 17),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 9),
        TextFormField(
          key: ValueKey(id),
          controller: controller,
          enabled: !_busy,
          validator: validator,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          obscureText: password && _hidden,
          autocorrect: !password && !email,
          enableSuggestions: !password && !email,
          keyboardType: email
              ? TextInputType.emailAddress
              : password
              ? TextInputType.visiblePassword
              : TextInputType.name,
          textCapitalization: password || email
              ? TextCapitalization.none
              : TextCapitalization.words,
          textInputAction: password
              ? TextInputAction.done
              : TextInputAction.next,
          autofillHints: password
              ? [
                  widget.register
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ]
              : email
              ? [AutofillHints.email]
              : [AutofillHints.name],
          onFieldSubmitted: (_) {
            if (password) _submit();
          },
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          style: const TextStyle(fontSize: 15),
          decoration: InputDecoration(
            hintText: hint,
            suffixIcon: password
                ? IconButton(
                    tooltip: _hidden ? 'Показать пароль' : 'Скрыть пароль',
                    onPressed: () => setState(() => _hidden = !_hidden),
                    icon: Icon(
                      _hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                  )
                : null,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: ScreenBody(
      children: [
        FormHeading(
          title: widget.register ? 'Создать аккаунт' : 'С возвращением!',
          subtitle: widget.register
              ? 'Регистрация по почте университета.'
              : 'Войди с университетской почтой.',
          enabled: !_busy,
        ),
        const SizedBox(height: 42),
        AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Form(
            key: _form,
            child: Column(
              children: [
                if (widget.register)
                  field(
                    label: 'Имя и фамилия',
                    hint: 'Как к тебе обращаться',
                    id: 'name',
                    controller: _name,
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Введи имя и фамилию' : null,
                  ),
                field(
                  label: 'Университетская почта',
                  hint: 'name@astanait.edu.kz',
                  id: 'email',
                  controller: _email,
                  email: true,
                  validator: validateEmail,
                ),
                field(
                  label: 'Пароль',
                  hint: widget.register ? 'Придумай пароль' : 'Введи пароль',
                  id: 'password',
                  controller: _password,
                  password: true,
                  validator: validatePassword,
                ),
              ],
            ),
          ),
        ),
        ErrorMessage(_error),
        const SizedBox(height: 32),
        const Spacer(),
        ActionButton(
          key: const ValueKey('submit'),
          text: widget.register ? 'Продолжить' : 'Войти',
          busy: _busy,
          onPressed: _submit,
        ),
        const SizedBox(height: 13),
        ActionButton(
          text: widget.register
              ? 'Уже есть аккаунт? Войти'
              : 'Нет аккаунта? Создать',
          secondary: true,
          onPressed: _busy
              ? null
              : () => Navigator.of(context).pushReplacement(
                  bookingRoute(
                    context,
                    AuthScreen(
                      repository: widget.repository,
                      register: !widget.register,
                    ),
                  ),
                ),
        ),
      ],
    ),
  );
}
