import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/route_titles.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_card.dart';
import '../../shell/presentation/storylingo_app_bar.dart';
import 'auth_provider.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _createAccount = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = ref.watch(authControllerProvider);
    final api = ref.watch(authApiProvider);
    final configProblem = !api.apiEnabled
        ? 'Renseignez API_BASE_URL au lancement pour vous connecter ou '
              'créer un compte.'
        : null;
    final busy = auth.isBusy;

    return Scaffold(
      appBar: const StorylingoAppBar(title: RouteTitles.account),
      body: Form(
        key: _formKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Text(
                  'Se connecter à Storylingo',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Connectez-vous pour retrouver votre progression, vos mots '
                  'et vos révisions sur tous vos appareils, ou créez un '
                  'compte avec votre email.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (configProblem != null) ...[
                        Text(
                          configProblem,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      TextFormField(
                        controller: _emailController,
                        enabled: !busy,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(labelText: 'Email'),
                        validator: _validateEmail,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('Se connecter'),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('Créer un compte'),
                          ),
                        ],
                        selected: {_createAccount},
                        showSelectedIcon: false,
                        onSelectionChanged: busy
                            ? null
                            : (selection) => setState(
                                () => _createAccount = selection.first,
                              ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _passwordController,
                        enabled: !busy,
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        decoration: const InputDecoration(
                          labelText: 'Mot de passe',
                        ),
                        validator: (value) {
                          if (value == null || value.length < 8) {
                            return '8 caractères minimum.';
                          }
                          return null;
                        },
                      ),
                      if (auth.error != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          auth.error!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      FilledButton(
                        onPressed: busy || configProblem != null
                            ? null
                            : _submit,
                        child: busy
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _createAccount
                                    ? 'Créer mon compte'
                                    : 'Se connecter',
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Vos jetons sont conservés dans le stockage sécurisé de '
                  'l’appareil. La déconnexion conserve vos données locales.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Adresse email invalide.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_formKey.currentState?.validate() != true) return;
    final controller = ref.read(authControllerProvider.notifier);
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (_createAccount) {
      final outcome = await controller.signUp(email: email, password: password);
      if (!mounted) return;
      if (outcome.session != null) {
        _closeWith('Compte créé. Synchronisation en cours.');
      } else if (outcome.message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(outcome.message!)));
      }
      return;
    }

    final signedIn = await controller.signIn(email: email, password: password);
    if (!mounted) return;
    if (signedIn) {
      _closeWith('Connexion réussie. Synchronisation en cours.');
    }
  }

  void _closeWith(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    Navigator.of(context).pop();
  }
}
